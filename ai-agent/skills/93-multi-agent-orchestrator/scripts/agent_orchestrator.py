#!/usr/bin/env python3
"""Machine-readable discovery and serialized integration for agent task branches."""

from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
import tempfile
from dataclasses import dataclass
from pathlib import Path
from typing import Any

from integration_lock import integration_lock

FULL_SHA = re.compile(r"^[0-9a-f]{40}$")
MIN_CONFIG_SCHEMA_VERSION = 2


class OrchestratorError(Exception):
    def __init__(self, code: str, message: str, details: Any = None):
        super().__init__(message)
        self.code = code
        self.message = message
        self.details = details


@dataclass(frozen=True)
class Config:
    path: Path
    base_branch: str
    task_prefix: str | None
    protected: tuple[str, ...]
    require_stopped: bool
    allow_worktree_remove: bool
    runtime_stopped_states: tuple[str, ...]
    setup: list[str]
    verify: list[str]
    runtime_status: list[str]
    runtime_stop: list[str]
    preflight: list[str] | None = None
    focused_checks: dict[str, list[str]] | None = None
    cleanup_task: list[str] | None = None
    cleanup_empty_parent: bool = False


@dataclass(frozen=True)
class Task:
    branch: str
    sha: str
    integrated_sha: str | None = None
    worktree_path: str | None = None


def git(root: Path, *args: str, check: bool = True) -> str:
    result = subprocess.run(
        ["git", *args],
        cwd=root,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        check=False,
    )
    if check and result.returncode != 0:
        raise OrchestratorError(
            "git-command-failed",
            f"git {' '.join(args)} failed",
            {"returncode": result.returncode, "stderr": result.stderr.strip()},
        )
    return result.stdout.strip()


def git_ok(root: Path, *args: str) -> bool:
    return subprocess.run(
        ["git", *args], cwd=root, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL
    ).returncode == 0


def run_stream(root: Path, command: list[str]) -> subprocess.CompletedProcess[bytes]:
    """Run a repository command while keeping detailed output out of JSON stdout."""

    try:
        stream = sys.stderr.fileno()
        stdout: Any = stream
        stderr: Any = subprocess.STDOUT
        captured = False
    except (AttributeError, OSError):
        stdout = subprocess.PIPE
        stderr = subprocess.STDOUT
        captured = True

    result = subprocess.run(command, cwd=root, check=False, stdout=stdout, stderr=stderr)
    if captured and result.stdout:
        sys.stderr.write(result.stdout.decode(errors="replace"))
    return result


def run_capture(root: Path, command: list[str]) -> tuple[int, str]:
    result = subprocess.run(
        command,
        cwd=root,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        check=False,
    )
    return result.returncode, result.stdout


def replace_command_placeholders(command: list[str], values: dict[str, Path | str]) -> list[str]:
    rendered: list[str] = []
    for item in command:
        rendered.append(str(values.get(item, item)) if item.startswith("{") and item.endswith("}") else item)
    return rendered


def artifact_file(prefix: str, suffix: str, payload: dict[str, Any] | None = None) -> Path:
    directory = Path(tempfile.gettempdir()) / "agent-integration"
    directory.mkdir(mode=0o700, parents=True, exist_ok=True)
    descriptor, name = tempfile.mkstemp(prefix=f"{prefix}-", suffix=suffix, dir=directory)
    os.close(descriptor)
    path = Path(name)
    path.chmod(0o600)
    if payload is not None:
        path.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    return path


def load_config(root: Path) -> Config:
    path = root / ".agent-integration.json"
    try:
        raw = json.loads(path.read_text(encoding="utf-8"))
    except FileNotFoundError as error:
        raise OrchestratorError("config-missing", "Repository has no .agent-integration.json") from error
    except (OSError, json.JSONDecodeError) as error:
        raise OrchestratorError("config-invalid", f"Cannot read repository config: {path}", str(error)) from error

    commands = raw.get("commands", {})
    if not isinstance(commands, dict):
        raise OrchestratorError("config-invalid", "Config commands must be an object")

    def command(name: str) -> list[str]:
        value = commands.get(name)
        if not isinstance(value, list) or not value or not all(isinstance(item, str) for item in value):
            raise OrchestratorError("config-invalid", f"Config commands.{name} must be a nonempty string array")
        return value

    stopped = raw.get("runtimeStoppedStates", ["stopped", "not-started"])
    if not isinstance(stopped, list) or not stopped or not all(isinstance(item, str) for item in stopped):
        raise OrchestratorError("config-invalid", "runtimeStoppedStates must be a nonempty string array")
    protected = raw.get("protectedBranches", [])
    if not isinstance(protected, list) or not all(isinstance(b, str) and b for b in protected):
        raise OrchestratorError("config-invalid", "protectedBranches must be a string array")
    require_stopped = raw.get("requireStoppedTaskRuntime", False)
    if not isinstance(require_stopped, bool):
        raise OrchestratorError("config-invalid", "requireStoppedTaskRuntime must be boolean")
    prefix = raw.get("taskBranchPrefix")
    if prefix is not None and (not isinstance(prefix, str) or not prefix):
        raise OrchestratorError("config-invalid", "taskBranchPrefix must be a nonempty string")
    base = raw.get("baseBranch", "main")
    if not isinstance(base, str) or not base:
        raise OrchestratorError("config-invalid", "baseBranch must be a nonempty string")
    allow = raw.get("allowWorktreeRemove", False)
    if not isinstance(allow, bool):
        raise OrchestratorError("config-invalid", "allowWorktreeRemove must be boolean")
    schema_version = raw.get("schemaVersion")
    if type(schema_version) is not int or schema_version < MIN_CONFIG_SCHEMA_VERSION:
        raise OrchestratorError(
            "config-invalid",
            f"Config schemaVersion must be at least {MIN_CONFIG_SCHEMA_VERSION}",
        )
    verify = command("verify")
    preflight = command("preflight") if "preflight" in commands else None
    cleanup_task = command("cleanupTask") if "cleanupTask" in commands else None

    focused_raw = raw.get("focusedChecks")
    focused_checks: dict[str, list[str]] | None = None
    if focused_raw is not None:
        if not isinstance(focused_raw, dict):
            raise OrchestratorError("config-invalid", "Config focusedChecks must be an object")
        focused_checks = {}
        for profile, value in focused_raw.items():
            if not isinstance(profile, str) or not profile or not isinstance(value, list) or not value or not all(
                isinstance(item, str) for item in value
            ):
                raise OrchestratorError("config-invalid", "Each focusedChecks entry must map a name to a command array")
            focused_checks[profile] = list(value)

    cleanup_options = raw.get("cleanupOptions", {})
    if not isinstance(cleanup_options, dict):
        raise OrchestratorError("config-invalid", "Config cleanupOptions must be an object")
    cleanup_empty_parent = cleanup_options.get("removeEmptyWorktreeParent", False)
    if type(cleanup_empty_parent) is not bool:
        raise OrchestratorError("config-invalid", "cleanupOptions.removeEmptyWorktreeParent must be boolean")

    return Config(
        path=path,
        base_branch=base,
        task_prefix=prefix,
        protected=tuple(protected),
        require_stopped=require_stopped,
        allow_worktree_remove=allow,
        runtime_stopped_states=tuple(stopped),
        setup=command("setup"),
        verify=verify,
        runtime_status=command("runtimeStatus"),
        runtime_stop=command("runtimeStop"),
        preflight=preflight,
        focused_checks=focused_checks,
        cleanup_task=cleanup_task,
        cleanup_empty_parent=cleanup_empty_parent,
    )


def parse_task_values(values: list[str], argument: str) -> list[Task]:
    tasks: list[Task] = []
    seen: set[str] = set()
    for value in values:
        parts = value.split("=")
        if len(parts) == 2:
            branch, sha = parts
            integrated_sha = None
        elif len(parts) == 3 and argument == "--cleanup":
            branch, sha, integrated_sha = parts
        else:
            raise OrchestratorError(
                "invalid-task",
                f"{argument} entries must use branch=<40-character-full-sha>"
                + ("[=<40-character-integrated-sha>]" if argument == "--cleanup" else ""),
            )
        if not branch or not FULL_SHA.fullmatch(sha) or (integrated_sha is not None and not FULL_SHA.fullmatch(integrated_sha)):
            raise OrchestratorError(
                "invalid-task",
                f"{argument} entries must use branch=<40-character-full-sha>"
                + ("[=<40-character-integrated-sha>]" if argument == "--cleanup" else ""),
            )
        if branch in seen:
            raise OrchestratorError("invalid-task", f"Branch repeated in {argument}: {branch}")
        seen.add(branch)
        tasks.append(Task(branch=branch, sha=sha, integrated_sha=integrated_sha))
    return tasks


def parse_worktree_paths(values: list[str]) -> dict[str, str]:
    paths: dict[str, str] = {}
    for value in values:
        branch, separator, path = value.partition("=")
        if not separator or not branch or not Path(path).is_absolute():
            raise OrchestratorError("invalid-task", "--worktree-path entries must use branch=<absolute-path>")
        if branch in paths:
            raise OrchestratorError("invalid-task", f"Branch repeated in --worktree-path: {branch}")
        paths[branch] = path
    return paths


def verify_full_commit(root: Path, sha: str, label: str) -> None:
    if not FULL_SHA.fullmatch(sha):
        raise OrchestratorError("invalid-sha", f"{label} is not a full commit SHA")
    if not git_ok(root, "cat-file", "-e", f"{sha}^{{commit}}"):
        raise OrchestratorError("unknown-sha", f"{label} does not exist in this repository")


def path_absent(path: str | Path | None) -> bool:
    if path is None:
        return True
    try:
        Path(path).lstat()
    except FileNotFoundError:
        return True
    except OSError:
        return False
    return False


def has_content_diff(root: Path, base_head: str, sha: str) -> bool:
    return not git_ok(root, "diff", "--quiet", f"{base_head}...{sha}")


def runtime_state(root: Path, config: Config) -> dict[str, Any]:
    result = subprocess.run(
        config.runtime_status,
        cwd=root,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        check=False,
    )
    output = result.stdout
    if result.returncode != 0:
        return {
            "state": "unknown",
            "phase": "unknown",
            "processes": None,
            "output": output.strip()[-32000:],
            "returncode": result.returncode,
        }
    start, end = output.find("{"), output.rfind("}")
    if start < 0 or end <= start:
        return {
            "state": "unknown",
            "phase": "unknown",
            "processes": None,
            "output": output.strip()[-32000:],
            "returncode": result.returncode,
        }
    try:
        status = json.loads(output[start : end + 1])
    except json.JSONDecodeError:
        return {
            "state": "unknown",
            "phase": "unknown",
            "processes": None,
            "output": output.strip()[-32000:],
            "returncode": result.returncode,
        }
    processes = status.get("processes")
    return {
        "state": status.get("state", "unknown"),
        "phase": status.get("phase", "unknown"),
        "processes": processes if isinstance(processes, dict) else None,
        "output": output.strip()[-32000:],
        "returncode": result.returncode,
    }


def validate_verification_receipt(path: Path, expected_head: str) -> dict[str, Any]:
    try:
        receipt = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        raise OrchestratorError("verification-invalid", "Verification receipt is missing or malformed", str(error)) from error
    if receipt.get("targetHead") != expected_head:
        raise OrchestratorError(
            "verification-invalid",
            "Verification receipt targets a different commit",
            {"expected": expected_head, "actual": receipt.get("targetHead")},
        )
    if receipt.get("status") != "passed":
        raise OrchestratorError(
            "verification-invalid",
            "Verification receipt is not passed",
            {"status": receipt.get("status"), "stages": receipt.get("stages")},
        )
    stages = receipt.get("stages")
    if not isinstance(stages, list) or not stages:
        raise OrchestratorError("verification-invalid", "Verification receipt has no stages", receipt)
    invalid = [
        stage
        for stage in stages
        if not isinstance(stage, dict) or stage.get("status") not in {"passed", "skipped"} or not isinstance(stage.get("id"), str)
    ]
    if invalid:
        raise OrchestratorError("verification-invalid", "Verification receipt contains invalid stages", invalid)
    return receipt


def validate_cleanup_receipt(
    path: Path,
    task: Task,
    integrated_sha: str | None,
) -> dict[str, Any]:
    try:
        receipt = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        raise OrchestratorError("cleanup-invalid", "Cleanup receipt is missing or malformed", str(error)) from error
    if receipt.get("status") not in {"cleaned", "not-present"}:
        raise OrchestratorError("cleanup-invalid", "Cleanup receipt was not successful", receipt)
    if receipt.get("branch") != task.branch or receipt.get("sourceSha") != task.sha:
        raise OrchestratorError("cleanup-invalid", "Cleanup receipt belongs to another task", receipt)
    if integrated_sha and receipt.get("integratedSha") != integrated_sha:
        raise OrchestratorError("cleanup-invalid", "Cleanup receipt has the wrong integrated commit", receipt)
    resources = receipt.get("resources")
    if not isinstance(resources, list) or any(
        not isinstance(item, dict) or item.get("status") != "removed"
        or not isinstance(item.get("path"), str) or not Path(item["path"]).is_absolute()
        for item in resources
    ):
        raise OrchestratorError("cleanup-invalid", "Cleanup receipt has invalid or incomplete resources", receipt)
    remaining = [
        resource.get("path")
        for resource in resources
        if not path_absent(resource["path"])
    ]
    if remaining:
        raise OrchestratorError(
            "cleanup-incomplete",
            "Cleanup receipt resources still exist",
            {"paths": remaining, "receipt": receipt},
        )
    return receipt


def preflight_batch(root: Path, config: Config, base_head: str, tasks: list[Task], mode: str) -> dict[str, Any] | None:
    if not config.preflight:
        return None
    plan = artifact_file(
        "preflight-plan",
        ".json",
        {
            "planSchemaVersion": 1,
            "repoRoot": str(root),
            "baseBranch": config.base_branch,
            "baseHead": base_head,
            "mergeMode": mode,
            "tasks": [
                {
                    "branch": task.branch,
                    "sha": task.sha,
                    "worktreePath": task.worktree_path,
                }
                for task in tasks
            ],
        },
    )
    command = replace_command_placeholders(config.preflight, {"{plan_file}": plan})
    returncode, output = run_capture(root, command)
    result = {
        "status": "passed" if returncode == 0 else "failed",
        "plan": str(plan),
        "command": command,
        "returncode": returncode,
        "output": output[-32000:],
    }
    if returncode != 0:
        raise OrchestratorError("preflight-failed", "Repository integration preflight failed", result)
    return result


def focused_check(root: Path, expected_head: str, profile: str) -> dict[str, Any]:
    config = load_config(root)
    verify_full_commit(root, expected_head, "expected head")
    if git(root, "rev-parse", "HEAD") != expected_head:
        raise OrchestratorError("head-moved", f"HEAD is not {expected_head}")
    if git(root, "status", "--porcelain=v1", "--untracked-files=all").strip():
        raise OrchestratorError("target-dirty", "Focused checks require a clean target worktree")
    if not config.focused_checks or profile not in config.focused_checks:
        return {"status": "not-configured", "profile": profile, "head": expected_head}
    command = config.focused_checks[profile]
    returncode, output = run_capture(root, command)
    result = {
        "status": "passed" if returncode == 0 else "failed",
        "profile": profile,
        "head": expected_head,
        "command": command,
        "returncode": returncode,
        "output": output[-32000:],
    }
    if returncode != 0:
        raise OrchestratorError("focused-check-failed", f"Focused check {profile} failed", result)
    return result


def remove_empty_parent(path: Path) -> str | None:
    parent = path.parent
    try:
        if parent == path.parent.parent or parent.is_symlink() or any(parent.iterdir()):
            return None
        parent.rmdir()
        return str(parent)
    except FileNotFoundError:
        return None


def ensure_runtime_stopped(root: Path, config: Config, *, may_stop: bool) -> dict[str, Any]:
    state = runtime_state(root, config)
    if state["state"] in config.runtime_stopped_states:
        return state
    if not may_stop:
        raise OrchestratorError("runtime-running", f"Runtime is {state['state']}", state)
    result = run_stream(root, config.runtime_stop)
    if result.returncode != 0:
        raise OrchestratorError("runtime-stop-failed", "Configured runtime stop command failed")
    state = runtime_state(root, config)
    if state["state"] not in config.runtime_stopped_states:
        raise OrchestratorError("runtime-stop-failed", "Runtime did not reach a stopped state", state)
    return state


def worktree_status(root: Path, path: Path) -> str:
    if not path.is_dir() or not (path / ".git").exists():
        return "missing"
    common = ("rev-parse", "--path-format=absolute", "--git-common-dir")
    if Path(git(path, *common)).resolve() != Path(git(root, *common)).resolve():
        return "missing"
    status = git(path, "status", "--porcelain=v1", "--untracked-files=all", "--ignore-submodules=none")
    return "dirty" if status else "clean"


def parse_worktrees(root: Path) -> dict[str, Path]:
    raw = git(root, "worktree", "list", "--porcelain", "-z")
    worktrees: dict[str, Path] = {}
    current: dict[str, str] = {}
    def finish() -> None:
        branch_ref = current.get("branch")
        if branch_ref and branch_ref.startswith("refs/heads/"):
            worktrees[branch_ref.removeprefix("refs/heads/")] = Path(current["worktree"])

    for line in raw.split("\0"):
        if line:
            key, _, value = line.partition(" ")
            current[key] = value
            continue
        if "worktree" in current:
            finish()
        current = {}
    return worktrees


def local_tip(root: Path, branch: str) -> str:
    return git(root, "show-ref", "--verify", "--hash", f"refs/heads/{branch}", check=False)


def protected_branch(config: Config, branch: str) -> bool:
    return branch in (config.base_branch, *config.protected)


def squash_sources(root: Path, base: str) -> set[str]:
    trailers = git(root, "log", "--first-parent", "--grep=^Task-Head: ",
                   "--format=%(trailers:key=Task-Head,valueonly)", base)
    return {line for line in trailers.splitlines() if FULL_SHA.fullmatch(line)}


def discover(root: Path) -> dict[str, Any]:
    config = load_config(root)
    base_head = git(root, "rev-parse", f"refs/heads/{config.base_branch}")
    squashed = squash_sources(root, base_head)
    branches = git(root, "for-each-ref", "refs/heads/", "--format=%(refname:lstrip=2)%09%(objectname)")
    worktrees = parse_worktrees(root)
    candidates: list[dict[str, Any]] = []
    for row in filter(None, branches.splitlines()):
        branch, sha = row.split("\t", 1)
        if protected_branch(config, branch) or (config.task_prefix and not branch.startswith(config.task_prefix)):
            continue
        if not git_ok(root, "merge-base", base_head, sha):
            continue
        path = worktrees.get(branch)
        worktree = worktree_status(root, path) if path else "missing"
        runtime = (
            runtime_state(path, config)
            if path and worktree == "clean"
            else {"state": "unknown", "phase": "unknown", "processes": None, "output": "", "returncode": None}
        )
        contained = git_ok(root, "merge-base", "--is-ancestor", sha, base_head)
        subjects = git(root, "log", "--format=%s", f"{base_head}..{sha}").splitlines()
        ahead_count = int(git(root, "rev-list", "--count", f"{base_head}..{sha}") or 0)
        ahead = ahead_count > 0
        behind_count = int(git(root, "rev-list", "--count", f"{sha}..{base_head}") or 0)
        diffstat = git(root, "diff", "--stat", f"{base_head}...{sha}")
        changed = has_content_diff(root, base_head, sha)
        if worktree == "dirty":
            status = "dirty"
        elif contained:
            status = "contained"
        elif sha in squashed:
            status = "squashed"
        elif not changed:
            status = "no-diff"
        elif worktree == "missing":
            status = "missing"
        else:
            status = "candidate"
        candidates.append(
            {
                "branch": branch,
                "sha": sha,
                "worktreePath": str(path) if path else None,
                "task": subjects[-1] if subjects else "",
                "commits": subjects,
                "aheadCount": ahead_count,
                "behindCount": behind_count,
                "diffstat": diffstat,
                "hasContentDiff": changed,
                "worktree": {"state": worktree, "path": str(path) if path else None},
                "runtime": runtime,
                "aheadOfBase": ahead,
                "containedInBase": contained,
                "status": status,
            }
        )
    aliases: dict[str, list[str]] = {}
    for entry in candidates:
        aliases.setdefault(entry["sha"], []).append(entry["branch"])
    return {
        "aliases": {sha: names for sha, names in aliases.items() if len(names) > 1},
        "status": "discovered",
        "baseBranch": config.base_branch,
        "baseHead": base_head,
        "candidates": candidates,
        "overlaps": candidate_overlaps(root, candidates, base_head),
    }


def candidate_overlaps(root: Path, candidates: list[dict[str, Any]], base_head: str) -> list[dict[str, Any]]:
    paths: dict[str, set[str]] = {}
    for candidate in candidates:
        if candidate.get("status") != "candidate":
            continue
        sha = candidate["sha"]
        paths[candidate["branch"]] = set(git(root, "diff", "--name-only", f"{base_head}...{sha}").splitlines())
    overlaps: list[dict[str, Any]] = []
    branches = list(paths)
    for index, left in enumerate(branches):
        for right in branches[index + 1 :]:
            shared = sorted(paths[left] & paths[right])
            if shared:
                overlaps.append(
                    {
                        "branches": [left, right],
                        "sharedPathCount": len(shared),
                        "samplePaths": shared[:20],
                    }
                )
    return overlaps


def check_target(root: Path, target: str, expected: str) -> None:
    branch = git(root, "symbolic-ref", "--short", "HEAD", check=False)
    if branch != target:
        raise OrchestratorError("wrong-target", f"Base checkout must be on {target}", branch or "detached HEAD")
    status = git(root, "status", "--porcelain=v1", "--untracked-files=all").strip()
    if status:
        raise OrchestratorError("base-dirty", "Base checkout has unaccounted changes", status)
    head = git(root, "rev-parse", "HEAD")
    if head != expected:
        raise OrchestratorError("base-moved", f"Expected {target} at {expected}, found {head}")


def require_expected_base(root: Path, config: Config, expected: str) -> tuple[str, str, dict[str, Any]]:
    verify_full_commit(root, expected, "expected base head")
    check_target(root, config.base_branch, expected)
    return config.base_branch, expected, ensure_runtime_stopped(root, config, may_stop=True)


def check_checkout(root: Path, task: Task, config: Config, path: Path | None) -> None:
    if task.worktree_path and (not path or path.resolve() != Path(task.worktree_path).resolve()):
        raise OrchestratorError("task-relocated", f"Checkout changed for {task.branch}")
    if not path or not path.is_dir():
        raise OrchestratorError("task-missing", f"Restore the checkout for {task.branch} before merging")
    if (git(path, "symbolic-ref", "-q", "HEAD", check=False) != f"refs/heads/{task.branch}"
            or git(path, "rev-parse", "HEAD") != task.sha):
        raise OrchestratorError("task-moved", f"Checkout no longer matches {task.branch}")
    if worktree_status(root, path) != "clean":
        raise OrchestratorError("task-dirty", f"Task worktree is dirty: {path}")
    if config.require_stopped:
        ensure_runtime_stopped(path, config, may_stop=False)


def preflight_tasks(root: Path, tasks: list[Task], base_head: str, config: Config) -> list[dict[str, Any]]:
    worktrees = parse_worktrees(root)
    squashed = squash_sources(root, base_head)
    if len({task.sha for task in tasks}) != len(tasks):
        raise OrchestratorError("duplicate-task", "Select one branch per source commit")
    evidence: list[dict[str, Any]] = []
    for task in tasks:
        if protected_branch(config, task.branch):
            raise OrchestratorError("protected-branch", task.branch)
        verify_full_commit(root, task.sha, f"{task.branch} sha")
        if task.sha in squashed:
            raise OrchestratorError("already-squashed", task.branch)
        if not git_ok(root, "merge-base", base_head, task.sha):
            raise OrchestratorError("unrelated-history", task.branch)
        tip = local_tip(root, task.branch)
        if tip != task.sha:
            raise OrchestratorError("task-moved", f"Branch {task.branch} is no longer at {task.sha}", tip)
        if git_ok(root, "merge-base", "--is-ancestor", task.sha, base_head):
            evidence.append({"branch": task.branch, "sha": task.sha, "result": "already-contained"})
            continue
        if not has_content_diff(root, base_head, task.sha):
            raise OrchestratorError("no-task-diff", f"Task has no content diff from base: {task.branch}")
        check_checkout(root, task, config, worktrees.get(task.branch))
        evidence.append({"branch": task.branch, "sha": task.sha, "result": "approved"})
    return evidence


def verification_log(root: Path) -> Path:
    directory = Path(tempfile.gettempdir()) / "agent-integration" / re.sub(r"[^A-Za-z0-9._-]", "-", str(root))
    directory.mkdir(mode=0o700, parents=True, exist_ok=True)
    descriptor, name = tempfile.mkstemp(prefix="verify-", suffix=".log", dir=directory)
    os.close(descriptor)
    path = Path(name)
    path.chmod(0o600)
    path.write_text("", encoding="utf-8")
    return path


def execute_environment(root: Path, config: Config, *, verify: bool) -> dict[str, Any]:
    setup = run_stream(root, config.setup)
    if setup.returncode != 0:
        raise OrchestratorError("setup-failed", "Repository setup command failed")
    if not verify:
        return {"setup": {"command": config.setup, "result": "passed"}, "verification": {"result": "not-requested"}}
    log = verification_log(root)
    receipt = artifact_file("verify-receipt", ".json", {})
    command = replace_command_placeholders(
        config.verify,
        {"{verification_log}": log, "{verification_receipt}": receipt},
    )
    result = run_stream(root, command)
    verification = {
        "command": command,
        "result": "passed" if result.returncode == 0 else "failed",
        "log": str(log),
        "receipt": str(receipt),
    }
    if result.returncode != 0:
        raise OrchestratorError("verification-failed", "Integration verification failed", verification)
    if "{verification_receipt}" in config.verify:
        verification["receiptStatus"] = validate_verification_receipt(receipt, git(root, "rev-parse", "HEAD"))
    else:
        receipt.unlink(missing_ok=True)
    if git(root, "status", "--porcelain=v1", "--untracked-files=all").strip():
        raise OrchestratorError("verification-dirty", "Verification left tracked/untracked changes in base")
    return {
        "setup": {"command": config.setup, "result": "passed"},
        "verification": verification,
    }


def task_subject(root: Path, task: Task) -> str:
    merge_base = git(root, "merge-base", "HEAD", task.sha)
    subjects = git(root, "log", "--reverse", "--format=%s", f"{merge_base}..{task.sha}").splitlines()
    return subjects[0] if subjects else f"integrate {task.branch}"


def abort_task_merge(root: Path, mode: str) -> None:
    merge_head = root / ".git" / "MERGE_HEAD"
    common = Path(git(root, "rev-parse", "--path-format=absolute", "--git-common-dir"))
    if (common / "MERGE_HEAD").exists() or merge_head.exists():
        git(root, "merge", "--abort")
        return
    if mode == "squash":
        # merge --squash can conflict without MERGE_HEAD. The base was clean
        # before the task, so this rolls back only the current task's staged
        # conflict while preserving commits from earlier tasks in the batch.
        git(root, "reset", "--hard", "HEAD")


def ensure_commit_identity(root: Path) -> None:
    if not git_ok(root, "config", "user.email"):
        raise OrchestratorError(
            "git-identity-missing",
            "Integration commits require a configured Git identity (git config user.name / user.email)",
        )


def merge_task(root: Path, task: Task, mode: str) -> dict[str, Any]:
    ensure_commit_identity(root)
    tip = local_tip(root, task.branch)
    if tip != task.sha:
        raise OrchestratorError("task-moved", f"Branch moved before merge: {task.branch}", {"expected": task.sha, "found": tip})
    command = ["git", "merge", "--no-edit"]
    if mode == "merge":
        command.append("--no-ff")
    else:
        command.append("--squash")
    command.append(task.sha)
    result = subprocess.run(
        command,
        cwd=root,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        check=False,
    )
    if result.returncode == 0:
        if mode == "merge":
            integrated_sha = git(root, "rev-parse", "HEAD")
            return {
                "branch": task.branch,
                "sha": task.sha,
                "integratedSha": integrated_sha,
                "mode": mode,
                "result": "merged",
            }
        if git_ok(root, "diff", "--quiet", "--cached", "HEAD"):
            return {"branch": task.branch, "sha": task.sha, "mode": mode, "result": "no-op"}
        git(root, "commit", "-m", task_subject(root, task), "-m", f"Task-Branch: {task.branch}\nTask-Head: {task.sha}")
        integrated_sha = git(root, "rev-parse", "HEAD")
        return {
            "branch": task.branch,
            "sha": task.sha,
            "integratedSha": integrated_sha,
            "mode": mode,
            "result": "squashed",
        }
    merge_head = root / ".git" / "MERGE_HEAD"
    common = Path(git(root, "rev-parse", "--path-format=absolute", "--git-common-dir"))
    conflict = "CONFLICT" in result.stdout or (common / "MERGE_HEAD").exists() or merge_head.exists()
    abort_task_merge(root, mode)
    error_code = "merge-conflict" if conflict else "merge-failed"
    raise OrchestratorError(
        error_code,
        f"Git failed while integrating {task.branch} with {mode} merge",
        result.stdout.strip()[-32000:],
    )


def cleanup_task(root: Path, config: Config, task: Task, final_base: str, *, mode: str = "merge", scope: str = "all") -> dict[str, Any]:
    def skip(reason: str) -> dict[str, Any]:
        return {"branch": task.branch, "sha": task.sha, "result": "skipped", "reason": reason}

    if protected_branch(config, task.branch):
        return skip("protected-branch")
    if scope == "resources" and (not config.cleanup_task or not task.worktree_path):
        return skip("resource-approval-incomplete")
    if scope == "all" and not config.allow_worktree_remove:
        return skip("explicit-scope-required")
    integrated_sha = task.integrated_sha
    tip = local_tip(root, task.branch)
    if tip != task.sha:
        return {"branch": task.branch, "sha": task.sha, "result": "skipped", "reason": "tip-moved", "tip": tip or None}
    contained = git_ok(root, "merge-base", "--is-ancestor", task.sha, final_base)
    if not contained:
        if mode != "squash" or not integrated_sha:
            return {
                "branch": task.branch,
                "sha": task.sha,
                "integratedSha": integrated_sha,
                "mode": mode,
                "result": "skipped",
                "reason": "not-contained" if not integrated_sha else "integrated-commit-missing",
            }
        verify_full_commit(root, integrated_sha, f"{task.branch} integrated sha")
        if not git_ok(root, "merge-base", "--is-ancestor", integrated_sha, final_base):
            return {
                "branch": task.branch,
                "sha": task.sha,
                "integratedSha": integrated_sha,
                "mode": mode,
                "result": "skipped",
                "reason": "integrated-commit-not-contained",
            }
        trailers = git(root, "show", "-s", "--format=%(trailers:only)", integrated_sha).splitlines()
        if f"Task-Branch: {task.branch}" not in trailers or f"Task-Head: {task.sha}" not in trailers:
            return skip("squash-mapping-mismatch")
    worktrees = parse_worktrees(root)
    path = worktrees.get(task.branch)
    if scope == "branch":
        if path is not None:
            return skip("host-archive-required")
    elif task.worktree_path:
        approved = Path(task.worktree_path)
        if path and path.resolve() != approved.resolve():
            return skip("worktree-moved")
        if not path and not path_absent(approved):
            return skip("unregistered-path-occupied")
        path = approved
    if path and path.is_dir() and (
        git(path, "symbolic-ref", "-q", "HEAD", check=False) != f"refs/heads/{task.branch}"
        or git(path, "rev-parse", "HEAD") != task.sha
    ):
        return skip("worktree-moved")
    resource_result = None
    if config.cleanup_task and scope != "branch":
        if not path:
            return skip("resource-unknown")
        if path.is_dir() and worktree_status(root, path) != "clean":
            return {
                "branch": task.branch,
                "sha": task.sha,
                "integratedSha": integrated_sha,
                "mode": mode,
                "result": "skipped",
                "reason": "dirty-worktree",
                "path": str(path),
            }
        manifest = artifact_file(
            "cleanup-manifest",
            ".json",
            {
                "schemaVersion": 1,
                "branch": task.branch,
                "sourceSha": task.sha,
                "integratedSha": integrated_sha,
                "worktreePath": str(path),
                "worktreeRegistered": task.branch in worktrees,
            },
        )
        receipt = artifact_file("cleanup-receipt", ".json", {})
        command = replace_command_placeholders(
            config.cleanup_task,
            {"{cleanup_manifest}": manifest, "{cleanup_receipt}": receipt},
        )
        returncode, output = run_capture(root, command)
        cleanup_data: dict[str, Any] = {
            "command": command,
            "manifest": str(manifest),
            "receipt": str(receipt),
            "returncode": returncode,
            "output": output[-32000:],
        }
        if returncode != 0:
            return {
                "branch": task.branch,
                "sha": task.sha,
                "integratedSha": integrated_sha,
                "mode": mode,
                "result": "skipped",
                "reason": "resource-cleanup-failed",
                "path": str(path),
                "cleanup": cleanup_data,
            }
        try:
            cleanup_data["receiptStatus"] = validate_cleanup_receipt(receipt, task, integrated_sha)
        except OrchestratorError as error:
            cleanup_data["error"] = {"code": error.code, "message": error.message, "details": error.details}
            return {
                "branch": task.branch,
                "sha": task.sha,
                "integratedSha": integrated_sha,
                "mode": mode,
                "result": "skipped",
                "reason": "resource-cleanup-invalid",
                "path": str(path),
                "cleanup": cleanup_data,
            }
        resource_result = cleanup_data["receiptStatus"]
        if scope == "resources":
            return {
                "branch": task.branch, "sha": task.sha, "result": "resources-cleaned",
                "path": str(path), "resourceCleanup": resource_result, "worktreeRemoved": False,
            }
        if path.is_dir():
            removal = subprocess.run(
                ["git", "worktree", "remove", str(path)],
                cwd=root,
                text=True,
                capture_output=True,
                check=False,
            )
            if removal.returncode != 0:
                return {
                    "branch": task.branch,
                    "sha": task.sha,
                    "integratedSha": integrated_sha,
                    "mode": mode,
                    "result": "skipped",
                    "reason": "worktree-remove-failed",
                    "path": str(path),
                    "cleanup": cleanup_data,
                    "stderr": removal.stderr.strip(),
                }
    elif path:
        if not config.allow_worktree_remove:
            return {"branch": task.branch, "sha": task.sha, "result": "skipped", "reason": "worktree-removal-disabled", "path": str(path)}
        status = worktree_status(root, path)
        if status != "clean":
            return {"branch": task.branch, "sha": task.sha, "result": "skipped", "reason": "dirty-worktree", "path": str(path)}
        ensure_runtime_stopped(path, config, may_stop=True)
        result = subprocess.run(["git", "worktree", "remove", str(path)], cwd=root, text=True, capture_output=True, check=False)
        if result.returncode != 0:
            return {"branch": task.branch, "sha": task.sha, "result": "skipped", "reason": "worktree-remove-failed", "stderr": result.stderr.strip()}
    removed_parent = remove_empty_parent(path) if path and config.cleanup_empty_parent else None
    if path and not path_absent(path):
        return {
            "branch": task.branch,
            "sha": task.sha,
            "integratedSha": integrated_sha,
            "mode": mode,
            "result": "failed",
            "reason": "worktree-path-remained",
            "path": str(path),
            "resourceCleanup": resource_result,
        }
    if local_tip(root, task.branch) != task.sha or local_tip(root, config.base_branch) != final_base:
        return skip("tip-moved")
    delete_command = ["git", "branch", "-d" if contained else "-D", "--", task.branch]
    result = subprocess.run(delete_command, cwd=root, text=True, capture_output=True, check=False)
    if result.returncode != 0:
        return {"branch": task.branch, "sha": task.sha, "result": "failed", "reason": "branch-delete-failed", "stderr": result.stderr.strip()}
    return {
        "branch": task.branch,
        "sha": task.sha,
        "integratedSha": integrated_sha,
        "mode": mode,
        "result": "deleted",
        "worktreeRemoved": path is not None,
        "emptyParentRemoved": removed_parent,
        "resourceCleanup": resource_result,
    }


def emit(payload: dict[str, Any], result_file: Path | None) -> None:
    text = json.dumps(payload, ensure_ascii=False, indent=2)
    if result_file:
        result_file.write_text(text + "\n", encoding="utf-8")
    print(text)


def run_locked(command_name: str, root: Path, action) -> dict[str, Any]:
    try:
        with integration_lock(root):
            return action()
    except BlockingIOError:
        return {"status": "lock-busy", "command": command_name}


def integrate(
    root: Path,
    expected_base: str,
    merges: list[Task],
    cleanups: list[Task],
    mode: str,
    integration_branch: str | None = None,
) -> dict[str, Any]:
    merge_keys = {(item.branch, item.sha) for item in merges}
    for task in cleanups:
        if (task.branch, task.sha) not in merge_keys:
            raise OrchestratorError("invalid-cleanup", f"Cleanup branch was not part of merge batch: {task.branch}")
        if task.integrated_sha:
            raise OrchestratorError(
                "invalid-cleanup",
                f"Cleanup for {task.branch} must not carry an integrated SHA; it is produced by this integration run",
            )

    def action() -> dict[str, Any]:
        config = load_config(root)
        if cleanups and not config.allow_worktree_remove:
            raise OrchestratorError("invalid-cleanup", "Use separate scoped cleanup for host-managed worktrees")
        _, starting_base, runtime = require_expected_base(root, config, expected_base)
        evidence = preflight_tasks(root, merges, starting_base, config)
        repository_preflight = preflight_batch(root, config, starting_base, merges, mode)
        final_base = starting_base
        check_target(root, config.base_branch, starting_base)
        if integration_branch:
            existing = git(root, "rev-parse", "--verify", integration_branch, check=False)
            if existing or protected_branch(config, integration_branch):
                raise OrchestratorError(
                    "integration-branch-invalid",
                    "Integration requires a new unprotected temporary branch",
                    {"branch": integration_branch, "expected": starting_base, "actual": existing},
                )
            git(root, "branch", integration_branch, starting_base)
            git(root, "switch", integration_branch)
        merges_result: list[dict[str, Any]] = []
        environment: dict[str, Any] = {}
        try:
            for task in merges:
                if evidence_for(merges_result, evidence, task) == "already-contained":
                    merges_result.append({"branch": task.branch, "sha": task.sha, "result": "skipped", "reason": "already-contained"})
                    continue
                check_checkout(root, task, config, parse_worktrees(root).get(task.branch))
                check_target(root, integration_branch or config.base_branch, final_base)
                merged = merge_task(root, task, mode)
                merges_result.append(merged)
                final_base = merged.get("integratedSha", final_base)
            # A batch may intentionally update repository integration commands.
            # Verify with the merged contract, not the pre-merge configuration.
            merged_config = load_config(root)
            check_target(root, integration_branch or config.base_branch, final_base)
            environment = execute_environment(root, merged_config, verify=True)
            final_head = git(root, "rev-parse", "HEAD")
            if final_head != final_base:
                raise OrchestratorError("base-moved", "Base changed during verification", {"expected": final_base, "found": final_head})
        except OrchestratorError as error:
            payload = {
                "status": error.code,
                "message": error.message,
                "details": error.details,
                "baseBranch": config.base_branch,
                "startingBaseHead": starting_base,
                "finalBaseHead": git(root, "rev-parse", "HEAD"),
                "merges": merges_result,
                "environment": environment,
                "cleanup": [],
                "runtime": runtime_state(root, config),
                "integrationBranch": integration_branch,
            }
            if error.code == "verification-failed":
                payload["status"] = "verification-failed"
                payload["environment"] = error.details
            raise StoreResult(payload) from error

        integrated_by_branch = {str(item.get("branch")): item.get("integratedSha") for item in merges_result}
        if integration_branch:
            current_base = git(root, "rev-parse", config.base_branch)
            if current_base != starting_base:
                return {
                    "status": "publish-conflict",
                    "message": "Base moved while integration branch was verified",
                    "baseBranch": config.base_branch,
                    "startingBaseHead": starting_base,
                    "finalBaseHead": current_base,
                    "integrationBranchHead": git(root, "rev-parse", integration_branch),
                    "integrationBranch": integration_branch,
                    "preflight": repository_preflight or {"status": "not-configured"},
                    "merges": merges_result,
                    "environment": environment,
                    "cleanup": [],
                    "runtime": runtime_state(root, config),
                }
            git(root, "switch", config.base_branch)
            git(root, "merge", "--ff-only", integration_branch)
            final_base = git(root, "rev-parse", "HEAD")
        cleanup_results = [
            cleanup_task(
                root,
                merged_config,
                Task(
                    task.branch,
                    task.sha,
                    integrated_by_branch.get(task.branch),
                    task.worktree_path,
                ),
                final_base,
                mode=mode,
            )
            for task in cleanups
        ]
        failed_cleanup = any(item["result"] not in {"deleted"} for item in cleanup_results)
        if integration_branch and not failed_cleanup:
            git(root, "branch", "-D", integration_branch)
        return {
            "status": "cleanup-failed" if failed_cleanup else "verified-and-cleaned" if cleanups else "verified",
            "baseBranch": config.base_branch,
            "startingBaseHead": starting_base,
            "finalBaseHead": final_base,
            "preflight": repository_preflight or {"status": "not-configured"},
            "merges": merges_result,
            "environment": environment,
            "cleanup": cleanup_results,
            "runtime": runtime_state(root, config),
            "integrationBranch": integration_branch,
        }

    try:
        return run_locked("integrate", root, action)
    except StoreResult as stored:
        return stored.payload


class StoreResult(Exception):
    def __init__(self, payload: dict[str, Any]):
        super().__init__(payload.get("message", "stored result"))
        self.payload = payload


def evidence_for(merges: list[dict[str, Any]], evidence: list[dict[str, Any]], task: Task) -> str:
    for item in evidence:
        if item.get("branch") == task.branch:
            return str(item.get("result", ""))
    return ""


def verify(root: Path, expected_base: str) -> dict[str, Any]:
    config = load_config(root)

    def action():
        _, starting_base, runtime = require_expected_base(root, config, expected_base)
        try:
            environment = execute_environment(root, config, verify=True)
            final_base = git(root, "rev-parse", "HEAD")
            if final_base != starting_base:
                raise OrchestratorError("base-moved", "Base changed during verification")
        except OrchestratorError as error:
            if error.code == "verification-failed":
                return {
                    "status": "verification-failed",
                    "message": error.message,
                    "baseBranch": config.base_branch,
                    "startingBaseHead": starting_base,
                    "finalBaseHead": git(root, "rev-parse", "HEAD"),
                    "environment": error.details,
                    "runtime": runtime_state(root, config),
                }
            raise
        return {
            "status": "verified",
            "baseBranch": config.base_branch,
            "startingBaseHead": starting_base,
            "finalBaseHead": final_base,
            "environment": environment,
            "runtime": runtime,
        }

    return run_locked("verify", root, action)


def cleanup(root: Path, expected_base: str, tasks: list[Task], scope: str) -> dict[str, Any]:
    config = load_config(root)

    def action():
        _, starting_base, runtime = require_expected_base(root, config, expected_base)
        results = [
            cleanup_task(root, config, task, starting_base, mode="squash" if task.integrated_sha else "merge", scope=scope)
            for task in tasks
        ]
        failed = any(item["result"] not in {"deleted", "resources-cleaned"} for item in results)
        return {
            "status": "cleanup-failed" if failed else "cleaned",
            "baseBranch": config.base_branch,
            "startingBaseHead": starting_base,
            "finalBaseHead": git(root, "rev-parse", "HEAD"),
            "cleanup": results,
            "runtime": runtime,
        }

    return run_locked("cleanup", root, action)


def parser() -> argparse.ArgumentParser:
    result = argparse.ArgumentParser(description=__doc__)
    sub = result.add_subparsers(dest="command", required=True)
    discover_parser = sub.add_parser("discover")
    discover_parser.add_argument("--repo", required=True)
    discover_parser.add_argument("--json", action="store_true")
    sub.add_parser("preflight")
    preflight_parser = sub.choices["preflight"]
    preflight_parser.add_argument("--repo", required=True)
    preflight_parser.add_argument("--expected-base-head", required=True)
    preflight_parser.add_argument("--merge", action="append", default=[], required=True)
    preflight_parser.add_argument("--worktree-path", action="append", default=[])
    preflight_parser.add_argument("--merge-mode", choices=("squash", "merge"), default="squash")
    preflight_parser.add_argument("--result-file")
    sub.add_parser("focused-check")
    focused_parser = sub.choices["focused-check"]
    focused_parser.add_argument("--repo", required=True)
    focused_parser.add_argument("--expected-head", required=True)
    focused_parser.add_argument("--profile", required=True)
    focused_parser.add_argument("--result-file")
    for name in ("integrate", "verify", "cleanup"):
        command = sub.add_parser(name)
        command.add_argument("--repo", required=True)
        command.add_argument("--expected-base-head", required=True)
        command.add_argument("--result-file")
        if name == "integrate":
            command.add_argument("--merge", action="append", default=[], required=True)
            command.add_argument("--worktree-path", action="append", default=[])
            command.add_argument("--cleanup", action="append", default=[])
            command.add_argument(
                "--merge-mode",
                choices=("squash", "merge"),
                default="squash",
                help="squash compresses each task into one base commit; merge preserves task commits",
            )
            command.add_argument("--integration-branch")
        elif name == "cleanup":
            command.add_argument("--scope", choices=("resources", "branch", "all"), default="all")
            command.add_argument("--cleanup", action="append", default=[], required=True)
            command.add_argument("--worktree-path", action="append", default=[])
    return result


def main() -> int:
    args = parser().parse_args()
    root = Path(args.repo).resolve(strict=True)
    result_file = Path(args.result_file).resolve() if getattr(args, "result_file", None) else None
    try:
        if args.command == "discover":
            payload = discover(root)
        elif args.command == "preflight":
            config = load_config(root)
            base = args.expected_base_head
            merges = parse_task_values(args.merge, "--merge")
            paths = parse_worktree_paths(args.worktree_path)
            merges = [Task(task.branch, task.sha, worktree_path=paths.get(task.branch)) for task in merges]
            check_target(root, config.base_branch, base)
            preflight_tasks(root, merges, base, config)
            payload = preflight_batch(root, config, base, merges, args.merge_mode) or {
                "status": "not-configured",
                "baseHead": base,
            }
        elif args.command == "focused-check":
            payload = focused_check(root, args.expected_head, args.profile)
        elif args.command == "integrate":
            merges = parse_task_values(args.merge, "--merge")
            paths = parse_worktree_paths(args.worktree_path)
            merges = [Task(task.branch, task.sha, worktree_path=paths.get(task.branch)) for task in merges]
            cleanups = parse_task_values(args.cleanup, "--cleanup")
            cleanups = [Task(task.branch, task.sha, task.integrated_sha, paths.get(task.branch)) for task in cleanups]
            payload = integrate(
                root,
                args.expected_base_head,
                merges,
                cleanups,
                args.merge_mode,
                args.integration_branch,
            )
        elif args.command == "verify":
            payload = verify(root, args.expected_base_head)
        else:
            tasks = parse_task_values(args.cleanup, "--cleanup")
            paths = parse_worktree_paths(args.worktree_path)
            tasks = [Task(task.branch, task.sha, task.integrated_sha, paths.get(task.branch)) for task in tasks]
            payload = cleanup(root, args.expected_base_head, tasks, args.scope)
        emit(payload, result_file)
        success = {
            "discovered",
            "verified",
            "verified-and-cleaned",
            "cleaned",
            "passed",
            "not-configured",
        }
        return 0 if payload.get("status") in success else 1
    except OrchestratorError as error:
        emit(
            {
                "status": error.code,
                "message": error.message,
                "details": error.details,
            },
            result_file,
        )
        return 1
    except Exception as error:  # Keep the JSON CLI contract for unexpected failures.
        emit(
            {
                "status": "internal-error",
                "message": str(error) or type(error).__name__,
                "details": type(error).__name__,
            },
            result_file,
        )
        return 1


if __name__ == "__main__":
    sys.exit(main())
