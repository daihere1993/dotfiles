"""Shared kernel-lock primitive for multi-agent integration tools."""

from __future__ import annotations

import errno
import os
import subprocess
from contextlib import contextmanager
from pathlib import Path
from typing import Iterator

if os.name == "nt":
    import msvcrt
else:
    import fcntl


@contextmanager
def integration_lock(repo: Path) -> Iterator[int]:
    """Hold one nonblocking lock for the repository's canonical Git dir."""

    common = subprocess.check_output(
        ["git", "rev-parse", "--path-format=absolute", "--git-common-dir"],
        cwd=repo,
        text=True,
    ).strip()
    lock_path = Path(common).resolve(strict=True) / "agent-integration.lock"
    if lock_path.is_symlink():
        raise OSError(errno.ELOOP, "Refusing symlink lock", str(lock_path))
    flags = os.O_CREAT | os.O_RDWR | getattr(os, "O_NOFOLLOW", 0)
    descriptor = os.open(lock_path, flags, 0o600)
    try:
        if os.name == "nt":
            msvcrt.locking(descriptor, msvcrt.LK_NBLCK, 1)
        else:
            fcntl.flock(descriptor, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError as exc:
        os.close(descriptor)
        if exc.errno not in (errno.EACCES, errno.EAGAIN):
            raise
        raise BlockingIOError(lock_path) from None
    try:
        # The lock is held by this open file description until the context exits.
        # Manual shell exec needs the descriptor inherited by its child.
        if os.name != "nt":
            os.set_inheritable(descriptor, True)
        yield descriptor
    finally:
        try:
            if os.name == "nt":
                msvcrt.locking(descriptor, msvcrt.LK_UNLCK, 1)
            else:
                fcntl.flock(descriptor, fcntl.LOCK_UN)
        finally:
            os.close(descriptor)
