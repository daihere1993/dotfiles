"""Run with python tests/apps_test.py; no user installation required."""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SCRIPTS = ROOT / "ai-agent/skills/93g-multi-agent-orchestrator/scripts"


class Applications(unittest.TestCase):
    @unittest.skipUnless(sys.platform == "win32", "Windows preview")
    def test_preview_environment(self):
        with tempfile.TemporaryDirectory(prefix="preview test ") as temp:
            probe = r"""
function wezterm.exe {
    $vars = @{}
    foreach ($key in 'HOME','USERPROFILE','LOCALAPPDATA','APPDATA','DOTFILES_ISOLATED',
             'DOTFILES_GIT_BASH','DOTFILES_WORKDIR','XDG_CONFIG_HOME','CODEX_HOME') {
        $vars[$key] = [Environment]::GetEnvironmentVariable($key)
    }
    [IO.File]::WriteAllText("$env:TEMP/launch.json", ($vars | ConvertTo-Json))
    $global:LASTEXITCODE = 0
}
& ./platforms/windows/main.ps1 rebuild --repo . --launch
"""
            subprocess.run(["powershell.exe", "-NoProfile", "-ExecutionPolicy", "RemoteSigned",
                            "-Command", probe], cwd=ROOT, check=True, stdout=subprocess.PIPE,
                           env=dict(os.environ, TEMP=temp, TMP=temp), timeout=30)
            values = json.loads((Path(temp) / "launch.json").read_text(encoding="utf-8"))
            home = Path(values["HOME"])
            # Windows may return the 8.3 form of the user's temporary directory
            # from its environment. Compare both paths after resolving aliases.
            self.assertEqual(home.parent.resolve(), Path(temp).resolve())
            self.assertEqual(values["DOTFILES_ISOLATED"], "1")
            for key in ("USERPROFILE", "LOCALAPPDATA", "APPDATA", "DOTFILES_WORKDIR",
                        "XDG_CONFIG_HOME", "CODEX_HOME"):
                self.assertTrue(Path(values[key]).is_relative_to(home), key)
            env = {**os.environ, **values}
            if shutil.which("nvim"):
                result = subprocess.run(["nvim", "--headless", "-u", "NONE", "-i", "NONE",
                                         "-c", "lua io.write(vim.fn.stdpath('config'))", "-c", "qa"],
                                        env=env, capture_output=True, timeout=15, check=True)
                self.assertEqual(Path(result.stdout.decode()), home / "AppData/Local/nvim")
            if shutil.which("wezterm"):
                wrapper = home / "check.lua"
                wrapper.write_text("""
local config = dofile(os.getenv('HOME') .. '/.wezterm.lua')
local args = config.default_prog
assert(args[2] == '--noprofile' and args[3] == '--rcfile')
assert(args[4] == os.getenv('HOME'):gsub(string.char(92), '/') .. '/.bashrc')
require('wezterm').log_info('preview-args-verified')
return config
""", encoding="utf-8")
                result = subprocess.run(["wezterm", "--config-file", wrapper, "show-keys"],
                                        env=env, capture_output=True, timeout=20, check=True)
                self.assertIn(b"preview-args-verified", result.stderr, result.stderr)
            result = subprocess.run([values["DOTFILES_GIT_BASH"], "--noprofile", "--rcfile",
                                     (home / ".bashrc").as_posix(), "-ic",
                                     'type -t rebuild && rebuild --check'], env=env,
                                    cwd=home, capture_output=True, timeout=20)
            self.assertEqual(result.returncode, 1, result.stderr)
            self.assertIn(b"Leave preview", result.stderr)

    @unittest.skipUnless(sys.platform == "win32", "Windows Git Bash")
    def test_herdr_startup(self):
        bash = Path(shutil.which("git")).resolve().parents[1] / "bin/bash.exe"
        if not bash.exists():
            bash = bash.parents[2] / "bin/bash.exe"
        probe = r"""
unset HERDR_PANE_ID HERDR_WORKSPACE_ID DOTFILES_SHELL_READY DOTFILES_ISOLATED
export DOTFILES_ROOT=$PWD DOTFILES_SPACE_ROUTING=0 HOME=/nonexistent
if [[ $1 == missing ]]; then
  PATH=/usr/bin
else
  herdr.exe() { echo "client:${DOTFILES_START_HERDR-unset}"; return "$client_status"; }
fi
source platforms/windows/bash.sh
echo "prompt:${DOTFILES_START_HERDR-unset}"
"""
        for mode in ("success", "failure", "missing", "tab"):
            with self.subTest(mode=mode):
                env = dict(os.environ, DOTFILES_START_HERDR="0" if mode == "tab" else "1",
                           client_status="1" if mode == "failure" else "0")
                result = subprocess.run([bash, "--noprofile", "--norc", "-ic", probe, "bash", mode],
                                        cwd=ROOT, env=env, capture_output=True, timeout=15, check=True)
                expected = [] if mode in ("missing", "tab") else [b"client:unset"]
                self.assertEqual(result.stdout.splitlines(), expected + [b"prompt:unset"], result.stderr)

    def test_lock_across_worktrees(self):
        with tempfile.TemporaryDirectory(prefix="agent lock ") as temp:
            repo = Path(temp) / "main"
            worktree = Path(temp) / "test branch"
            subprocess.run(["git", "init", "-q", repo], check=True)
            subprocess.run(["git", "-c", "user.name=Test", "-c", "user.email=test@example.org",
                            "commit", "--allow-empty", "--no-gpg-sign", "-qm", "init"], cwd=repo, check=True)
            subprocess.run(["git", "worktree", "add", "-q", "--detach", worktree], cwd=repo, check=True)

            def locked(path):
                return [sys.executable, "-B", str(SCRIPTS / "with-integration-lock.py"),
                        "--repo", str(path), "--"]

            command = locked(worktree) + [sys.executable, "-c", "raise SystemExit(17)"]
            result = subprocess.run(locked(repo) + command, capture_output=True, timeout=20)
            self.assertEqual(result.returncode, 75, result.stderr)
            self.assertEqual(subprocess.run(command, timeout=20).returncode, 17)
            if os.environ.get("DOTFILES_TEST_CODEX") == "1":
                for cwd in (repo, worktree):
                    probe = subprocess.run(
                        ["codex", "debug", "prompt-input", "offline probe"],
                        cwd=cwd, capture_output=True, timeout=45,
                    )
                    self.assertEqual(probe.returncode, 0)
                    for marker in (b"93g-multi-agent-coder", b"93g-multi-agent-orchestrator", b"Shared agent rules"):
                        self.assertTrue(marker in probe.stdout, marker)

    @unittest.skipUnless(shutil.which("wezterm"), "WezTerm unavailable")
    def test_wezterm(self):
        result = subprocess.run(["wezterm", "--config-file", ROOT / "home/config/wezterm/wezterm.lua",
                                 "show-keys"], capture_output=True, check=True, timeout=20)
        self.assertTrue(any(b"F11" in line and b"ToggleFullScreen" in line
                            for line in result.stdout.splitlines()), result.stderr)
        if sys.platform == "win32":
            for key, action in ((b"n", b"SpawnWindow"), (b"t", b"SpawnTab")):
                self.assertTrue(any(b"SHIFT" in line and b"CTRL" in line and action in line
                                    and key in line.split() for line in result.stdout.splitlines()))


if __name__ == "__main__":
    unittest.main()
