"""Behavioral tests for the orchestrator CLI using disposable repositories."""

import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

CLI = Path(__file__).with_name("agent_orchestrator.py")


def git(root: Path, *args: str) -> str:
    result = subprocess.run(["git", *args], cwd=root, text=True, capture_output=True, check=True)
    return result.stdout.strip()


def commit(root: Path, message: str, filename: str | None = None) -> str:
    filename = filename or f"{message.replace(' ', '-')}.txt"
    (root / filename).write_text(message + "\n", encoding="utf-8")
    git(root, "add", filename)
    git(root, "-c", "user.name=Test", "-c", "user.email=test@example.test", "commit", "-m", message)
    return git(root, "rev-parse", "HEAD")


def commit_index(root: Path, message: str) -> str:
    git(root, "-c", "user.name=Test", "-c", "user.email=test@example.test", "commit", "-m", message)
    return git(root, "rev-parse", "HEAD")


def git_true(root: Path, *args: str) -> bool:
    return subprocess.run(["git", *args], cwd=root, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode == 0


def command_output(code: str) -> list[str]:
    return [sys.executable, "-c", code]


def write_config(root: Path, *, verify_code: str = "pass", allow_remove: bool = True) -> None:
    config = {
        "schemaVersion": 2,
        "baseBranch": "main",
        "allowWorktreeRemove": allow_remove,
        "runtimeStoppedStates": ["stopped", "not-started"],
        "commands": {
            "setup": command_output("print('setup')"),
            "verify": command_output(verify_code),
            "runtimeStatus": command_output(
                "import json; print(json.dumps({'state':'stopped','phase':'stopped','processes':{}}))"
            ),
            "runtimeStop": command_output("print('stop')"),
        },
    }
    (root / ".agent-integration.json").write_text(json.dumps(config), encoding="utf-8")


def make_fixture(task_name: str = "agent/test") -> tuple[Path, Path, str, str, str]:
    directory = tempfile.TemporaryDirectory(prefix="orchestrator-cli-")
    unittest.addModuleCleanup(directory.cleanup)
    temporary = Path(directory.name)
    root = temporary / "repo"
    root.mkdir()
    git(root, "init", "-b", "main")
    base = commit(root, "base")
    write_config(root)
    git(root, "add", ".agent-integration.json")
    base = commit_index(root, "repository integration config")
    git(root, "branch", task_name)
    task_root = temporary / "task"
    git(root, "worktree", "add", str(task_root), task_name)
    task = commit(task_root, "task change")
    return temporary, root, task_root, base, task


def cli(*args: str) -> dict:
    result = subprocess.run(
        [sys.executable, str(CLI), *args],
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        check=False,
    )
    try:
        payload = json.loads(result.stdout)
    except json.JSONDecodeError as error:
        raise AssertionError(f"CLI did not emit JSON: {result.stdout}\n{result.stderr}") from error
    payload["_returncode"] = result.returncode
    payload["_stderr"] = result.stderr
    return payload


class OrchestratorCliTests(unittest.TestCase):
    maxDiff = None

    def test_coder_reuses_host_branch_and_creates_only_when_detached(self):
        # Parses SKILL.md on purpose so the documented branch snippet and script
        # behavior cannot drift apart.
        _, root, checkout, base, sha = make_fixture("orca/admin-user-country")
        coder = CLI.parents[2] / "93g-multi-agent-coder" / "SKILL.md"
        snippet = coder.read_text().split("```sh\n", 1)[1].split("```", 1)[0]
        fallback = "agent/admin-user-country"
        def prepare():
            subprocess.run(["sh", "-ec", snippet], cwd=checkout, check=True,
                           env=dict(os.environ, fallback=fallback), capture_output=True)
        prepare()
        self.assertEqual(git(checkout, "branch", "--show-current"), "orca/admin-user-country")
        self.assertFalse(git_true(root, "show-ref", "--verify", f"refs/heads/{fallback}"))
        git(checkout, "switch", "--detach", sha)
        prepare()
        self.assertEqual(git(checkout, "branch", "--show-current"), fallback)
        self.assertEqual(git(checkout, "rev-parse", "HEAD"), sha)

    def test_preflight_cannot_leave_dirty_task_for_merge(self):
        _, root, checkout, base, sha = make_fixture()
        config = root / ".agent-integration.json"
        data = json.loads(config.read_text())
        data["commands"]["preflight"] = command_output("open('../task/pending', 'w').close()")
        config.write_text(json.dumps(data))
        git(root, "add", config.name)
        base = commit_index(root, "preflight")
        result = cli("integrate", "--repo", str(root), "--expected-base-head", base, "--merge", f"agent/test={sha}")
        self.assertEqual(result["status"], "task-dirty")
        self.assertEqual(git(root, "rev-parse", "HEAD"), base)

    def test_host_names_and_legacy_filter(self):
        _, root, checkout, base, sha = make_fixture("orca/admin-country")
        names = ["agent/fix/example", "daihere1993/example", "other"]
        for branch in names:
            git(root, "branch", branch, sha)
        git(root, "branch", "release", sha)
        config = root / ".agent-integration.json"
        data = json.loads(config.read_text())
        data["protectedBranches"] = ["release"]
        config.write_text(json.dumps(data))
        result = cli("discover", "--repo", str(root))
        self.assertEqual(set(result["aliases"][sha]), {*names, "orca/admin-country"})
        states = {row["branch"]: row["status"] for row in result["candidates"]}
        self.assertEqual(states, {**dict.fromkeys(names, "missing"), "orca/admin-country": "candidate"})
        data["taskBranchPrefix"] = "agent/"
        config.write_text(json.dumps(data))
        rows = cli("discover", "--repo", str(root))["candidates"]
        self.assertEqual([r["branch"] for r in rows], [names[0]])

    def test_moved_dirty_and_archived_tasks_are_blocked(self):
        _, root, checkout, base, sha = make_fixture("orca/task")
        args = ["integrate", "--repo", str(root), "--expected-base-head", base, "--merge", f"orca/task={sha}"]
        (checkout / "pending").write_text("local")
        self.assertEqual(cli(*args)["status"], "task-dirty")
        git(checkout, "add", "pending")
        self.assertEqual(cli(*args)["status"], "task-dirty")
        new = commit_index(checkout, "changed after acceptance")
        self.assertEqual(cli(*args)["status"], "task-moved")
        args[-1] = f"orca/task={new}"
        git(root, "worktree", "remove", str(checkout))
        self.assertEqual(cli(*args)["status"], "task-missing")
        git(root, "worktree", "add", str(checkout), "orca/task")
        self.assertEqual(cli(*args, "--worktree-path", f"orca/task={root}")["status"], "task-relocated")
        self.assertEqual(cli(*args)["status"], "verified")
        self.assertEqual(cli("discover", "--repo", str(root))["candidates"][0]["status"], "squashed")

    def test_duplicate_source_and_protected_branch(self):
        _, root, checkout, base, sha = make_fixture()
        git(root, "branch", "alias", sha)
        args = ["integrate", "--repo", str(root), "--expected-base-head", base]
        self.assertEqual(cli(*args, "--merge", f"main={base}")["status"], "protected-branch")
        self.assertEqual(cli(*args, "--merge", f"alias={sha}", "--merge", f"agent/test={sha}")["status"],
                         "duplicate-task")

    def test_rebase_invalidates_selection(self):
        _, root, checkout, base, sha = make_fixture()
        current = commit(root, "main change")
        git(checkout, "-c", "user.name=Test", "-c", "user.email=test@example.test", "rebase", current)
        args = ["integrate", "--repo", str(root), "--expected-base-head", current, "--merge"]
        self.assertEqual(cli(*args, f"agent/test={sha}")["status"], "task-moved")
        tip = git(checkout, "rev-parse", "HEAD")
        self.assertEqual(cli(*args, f"agent/test={tip}")["status"], "verified")

    def test_preflight_requires_the_clean_primary_checkout(self):
        _, root, checkout, base, sha = make_fixture()
        args = ["preflight", "--repo", str(root), "--expected-base-head", base, "--merge", f"agent/test={sha}"]
        (root / "pending").write_text("local")
        self.assertEqual(cli(*args)["status"], "base-dirty")
        (root / "pending").unlink()
        git(root, "checkout", "-q", "--detach")
        self.assertEqual(cli(*args)["status"], "wrong-target")
        self.assertEqual(git(root, "rev-parse", "HEAD"), base)

    def test_integrate_cleanup_rejects_supplied_integrated_sha(self):
        _, root, checkout, base, sha = make_fixture()
        args = ["integrate", "--repo", str(root), "--expected-base-head", base, "--merge", f"agent/test={sha}"]
        result = cli(*args, "--cleanup", f"agent/test={sha}={base}")
        self.assertEqual(result["status"], "invalid-cleanup")
        self.assertIn("integrated SHA", result["message"])
        self.assertEqual(git(root, "rev-parse", "HEAD"), base)

    def test_runtime_status_output_is_truncated_in_discovery(self):
        _, root, checkout, base, sha = make_fixture()
        config = root / ".agent-integration.json"
        data = json.loads(config.read_text())
        data["commands"]["runtimeStatus"] = command_output(
            "import json; print(json.dumps(dict(state='stopped')), 'y' * 40000)"
        )
        config.write_text(json.dumps(data))
        row = cli("discover", "--repo", str(root))["candidates"][0]
        self.assertEqual(row["runtime"]["state"], "stopped")
        self.assertLessEqual(len(row["runtime"]["output"]), 32000)

    def test_running_task_is_a_candidate_but_must_stop_when_required(self):
        _, root, checkout, base, sha = make_fixture()
        config = root / ".agent-integration.json"
        data = json.loads(config.read_text())
        data["requireStoppedTaskRuntime"] = True
        data["commands"]["runtimeStatus"] = command_output(
            "import json,pathlib; print(json.dumps(dict(state='running' if pathlib.Path.cwd().name=='task' else 'stopped')))"
        )
        config.write_text(json.dumps(data))
        git(root, "add", config.name)
        base = commit_index(root, "runtime gate")
        row = cli("discover", "--repo", str(root))["candidates"][0]
        self.assertEqual((row["status"], row["runtime"]["state"]), ("candidate", "running"))
        result = cli("integrate", "--repo", str(root), "--expected-base-head", base, "--merge", f"agent/test={sha}")
        self.assertEqual(result["status"], "runtime-running")
        self.assertEqual(git(root, "rev-parse", "HEAD"), base)

    def test_host_cleanup_requires_separate_scopes_and_exact_mapping(self):
        _, root, checkout, base, sha = make_fixture()
        config = root / ".agent-integration.json"
        data = json.loads(config.read_text())
        data["allowWorktreeRemove"] = False
        data["commands"]["cleanupTask"] = command_output(
            "import json,sys; m=json.load(open(sys.argv[1])); "
            "json.dump(dict(m, status='cleaned', resources=[]),open(sys.argv[2],'w'))"
        ) + ["{cleanup_manifest}", "{cleanup_receipt}"]
        config.write_text(json.dumps(data))
        git(root, "add", config.name)
        base = commit_index(root, "host cleanup")
        args = ["integrate", "--repo", str(root), "--expected-base-head", base, "--merge", f"agent/test={sha}"]
        self.assertEqual(cli(*args, "--cleanup", f"agent/test={sha}")["status"], "invalid-cleanup")
        result = cli(*args)
        head = result["finalBaseHead"]
        self.assertEqual(result["cleanup"], [])
        args = ["cleanup", "--repo", str(root), "--expected-base-head", head, "--cleanup", f"agent/test={sha}={head}"]
        self.assertEqual(cli(*args)["status"], "cleanup-failed")
        self.assertEqual(cli(*args, "--scope", "branch")["status"], "cleanup-failed")
        self.assertEqual(cli(*args, "--scope", "resources")["status"], "cleanup-failed")
        paths = ["--scope", "resources", "--worktree-path", f"agent/test={checkout}"]
        self.assertEqual(cli(*args[:-1], f"agent/test={sha}={base}", *paths)["cleanup"][0]["reason"],
                         "squash-mapping-mismatch")
        self.assertEqual(cli(*args, *paths)["cleanup"][0]["result"], "resources-cleaned")
        self.assertEqual(git(checkout, "rev-parse", "HEAD"), sha)
        git(root, "worktree", "remove", str(checkout))
        self.assertEqual(cli(*args, "--scope", "branch")["cleanup"][0]["result"], "deleted")

    def test_discovery_lists_a_committed_clean_task_as_a_candidate(self):
        temporary, root, task_root, base, task = make_fixture()
        payload = cli("discover", "--repo", str(root), "--json")
        self.assertEqual(payload["_returncode"], 0)
        self.assertEqual(payload["baseHead"], base)
        self.assertEqual(len(payload["candidates"]), 1)
        candidate = payload["candidates"][0]
        self.assertEqual(candidate["branch"], "agent/test")
        self.assertEqual(candidate["sha"], task)
        self.assertTrue(candidate["hasContentDiff"])
        self.assertEqual(candidate["aheadCount"], 1)
        self.assertEqual(candidate["worktree"]["state"], "clean")
        self.assertEqual(candidate["status"], "candidate")

    def test_discovery_excludes_a_dirty_task(self):
        temporary, root, task_root, base, task = make_fixture()
        (task_root / "uncommitted.txt").write_text("work in progress\n", encoding="utf-8")
        payload = cli("discover", "--repo", str(root), "--json")
        self.assertEqual(payload["candidates"][0]["status"], "dirty")

    def test_diverged_task_is_discovered_and_integrated(self):
        temporary, root, task_root, base, task = make_fixture()
        current_base = commit(root, "independent main patch")
        payload = cli("discover", "--repo", str(root), "--json")
        candidate = payload["candidates"][0]
        self.assertEqual(candidate["status"], "candidate")
        self.assertTrue(candidate["aheadOfBase"])
        self.assertEqual((candidate["aheadCount"], candidate["behindCount"]), (1, 1))
        result = cli("integrate", "--repo", str(root), "--expected-base-head", current_base,
                     "--merge", f"agent/test={task}")
        self.assertEqual(result["status"], "verified", result)
        self.assertTrue((root / "independent-main-patch.txt").exists())
        self.assertTrue((root / "task-change.txt").exists())

    def test_integrate_requires_an_unchanged_expected_base(self):
        temporary, root, task_root, base, task = make_fixture()
        commit(root, "unrelated main movement")
        current = git(root, "rev-parse", "main")
        payload = cli(
            "integrate", "--repo", str(root), "--expected-base-head", base,
            "--merge", f"agent/test={task}",
        )
        self.assertEqual(payload["_returncode"], 1)
        self.assertEqual(payload["status"], "base-moved")
        self.assertEqual(git(root, "rev-parse", "main"), current)

    def test_integrate_merge_verify_and_cleanup(self):
        temporary, root, task_root, base, task = make_fixture()
        payload = cli(
            "integrate",
            "--repo", str(root),
            "--expected-base-head", base,
            "--merge", f"agent/test={task}",
            "--cleanup", f"agent/test={task}",
            "--result-file", str(temporary / "result.json"),
        )
        self.assertEqual(payload["_returncode"], 0, payload)
        self.assertEqual(payload["status"], "verified-and-cleaned")
        self.assertEqual(payload["merges"][0]["mode"], "squash")
        self.assertEqual(payload["merges"][0]["result"], "squashed")
        self.assertNotEqual(payload["merges"][0]["integratedSha"], task)
        self.assertEqual(payload["cleanup"][0]["result"], "deleted")
        self.assertEqual(payload["cleanup"][0]["mode"], "squash")
        self.assertEqual(git(root, "rev-parse", "main"), payload["finalBaseHead"])
        self.assertFalse(git_true(root, "merge-base", "--is-ancestor", task, "main"))
        self.assertTrue(git_true(root, "merge-base", "--is-ancestor", payload["merges"][0]["integratedSha"], "main"))
        result = subprocess.run(["git", "rev-parse", "--verify", "agent/test"], cwd=root, capture_output=True)
        self.assertNotEqual(result.returncode, 0)

    def test_regular_merge_preserves_commits_and_cleans_with_ancestry(self):
        temporary, root, task_root, base, task = make_fixture()
        payload = cli(
            "integrate",
            "--repo", str(root),
            "--expected-base-head", base,
            "--merge-mode", "merge",
            "--merge", f"agent/test={task}",
            "--cleanup", f"agent/test={task}",
        )
        self.assertEqual(payload["_returncode"], 0, payload)
        self.assertEqual(payload["status"], "verified-and-cleaned")
        self.assertEqual(payload["merges"][0]["mode"], "merge")
        self.assertEqual(payload["merges"][0]["result"], "merged")
        self.assertTrue(git_true(root, "merge-base", "--is-ancestor", task, "main"))
        self.assertEqual(git(root, "branch", "--list", "agent/test", "--format=%(refname:short)"), "")

    def test_squash_cleanup_requires_the_integrated_commit_mapping(self):
        temporary, root, task_root, base, task = make_fixture()
        integration = cli(
            "integrate",
            "--repo", str(root),
            "--expected-base-head", base,
            "--merge", f"agent/test={task}",
        )
        self.assertEqual(integration["_returncode"], 0, integration)
        integrated = integration["merges"][0]["integratedSha"]
        payload = cli(
            "cleanup",
            "--repo", str(root),
            "--expected-base-head", integration["finalBaseHead"],
            "--cleanup", f"agent/test={task}={integrated}",
        )
        self.assertEqual(payload["_returncode"], 0, payload)
        self.assertEqual(payload["cleanup"][0]["result"], "deleted")
        self.assertEqual(payload["cleanup"][0]["mode"], "squash")
        result = subprocess.run(["git", "rev-parse", "--verify", "agent/test"], cwd=root, capture_output=True)
        self.assertNotEqual(result.returncode, 0)

    def test_verification_failure_preserves_the_merge_and_skips_cleanup(self):
        temporary, root, task_root, base, task = make_fixture()
        config = json.loads((root / ".agent-integration.json").read_text())
        config["commands"]["verify"] = [sys.executable, "-c", "raise SystemExit('verify failed')"]
        (task_root / ".agent-integration.json").write_text(json.dumps(config))
        git(task_root, "add", ".agent-integration.json")
        git(task_root, "-c", "user.name=Test", "-c", "user.email=test@example.test", "commit", "-m", "failing verify config")
        task = git(task_root, "rev-parse", "HEAD")
        payload = cli(
            "integrate",
            "--repo", str(root),
            "--expected-base-head", base,
            "--merge", f"agent/test={task}",
            "--cleanup", f"agent/test={task}",
        )
        self.assertEqual(payload["_returncode"], 1)
        self.assertEqual(payload["status"], "verification-failed")
        self.assertEqual(payload["merges"][0]["result"], "squashed")
        self.assertEqual(payload["cleanup"], [])
        integrated = payload["merges"][0]["integratedSha"]
        self.assertTrue(git_true(root, "merge-base", "--is-ancestor", integrated, "main"))
        self.assertEqual(git(root, "branch", "--list", "agent/test", "--format=%(refname:short)"), "agent/test")

    def test_repository_preflight_failure_stops_before_merge(self):
        temporary, root, task_root, base, task = make_fixture()
        config = json.loads((root / ".agent-integration.json").read_text())
        config["commands"]["preflight"] = command_output("raise SystemExit('collision')")
        (root / ".agent-integration.json").write_text(json.dumps(config), encoding="utf-8")
        git(root, "add", ".agent-integration.json")
        git(root, "-c", "user.name=Test", "-c", "user.email=test@example.test", "commit", "-m", "preflight")
        base = git(root, "rev-parse", "main")
        payload = cli(
            "integrate", "--repo", str(root), "--expected-base-head", base,
            "--merge", f"agent/test={task}",
        )
        self.assertEqual(payload["_returncode"], 1, payload)
        self.assertEqual(payload["status"], "preflight-failed")
        self.assertEqual(git(root, "rev-parse", "main"), base)
        self.assertEqual(git(root, "branch", "--list", "agent/test", "--format=%(refname:short)"), "agent/test")

    def test_verification_receipt_mismatch_rejects_the_run(self):
        temporary, root, task_root, base, task = make_fixture()
        config = json.loads((root / ".agent-integration.json").read_text())
        config["commands"]["verify"] = command_output(
            "import json,sys; json.dump({'schemaVersion':1,'status':'passed','targetHead':'wrong','stages':[{'id':'x','status':'passed'}]},open(sys.argv[2],'w'))"
        )
        config["commands"]["verify"].extend(["{verification_log}", "{verification_receipt}"])
        (root / ".agent-integration.json").write_text(json.dumps(config), encoding="utf-8")
        git(root, "add", ".agent-integration.json")
        git(root, "-c", "user.name=Test", "-c", "user.email=test@example.test", "commit", "-m", "receipt config")
        base = git(root, "rev-parse", "main")
        payload = cli(
            "integrate", "--repo", str(root), "--expected-base-head", base,
            "--merge", f"agent/test={task}",
        )
        self.assertEqual(payload["_returncode"], 1, payload)
        self.assertEqual(payload["status"], "verification-invalid")

    def test_cleanup_manifest_uses_an_approved_worktree_path(self):
        temporary, root, task_root, base, task = make_fixture()
        config = json.loads((root / ".agent-integration.json").read_text())
        config["commands"]["cleanupTask"] = command_output(
            "import json,sys; manifest=json.load(open(sys.argv[1])); json.dump("
            "{'schemaVersion':1,'status':'cleaned','branch':manifest['branch'],'sourceSha':manifest['sourceSha'],"
            "'integratedSha':manifest['integratedSha'],'resources':[{'kind':'managed','path':'/tmp/orchestrator-test-removed','status':'removed'}]},"
            "open(sys.argv[2],'w'))"
        )
        config["commands"]["cleanupTask"].extend(["{cleanup_manifest}", "{cleanup_receipt}"])
        (root / ".agent-integration.json").write_text(json.dumps(config), encoding="utf-8")
        git(root, "add", ".agent-integration.json")
        git(root, "-c", "user.name=Test", "-c", "user.email=test@example.test", "commit", "-m", "cleanup config")
        base = git(root, "rev-parse", "main")
        payload = cli(
            "integrate",
            "--repo", str(root),
            "--expected-base-head", base,
            "--merge", f"agent/test={task}",
            "--cleanup", f"agent/test={task}",
            "--worktree-path", f"agent/test={task_root}",
        )
        self.assertEqual(payload["_returncode"], 0, payload)
        self.assertEqual(payload["cleanup"][0]["result"], "deleted")
        self.assertEqual(payload["cleanup"][0]["resourceCleanup"]["status"], "cleaned")
        self.assertFalse(task_root.exists())

    def test_temp_integration_branch_fast_forwards_only_after_verification(self):
        temporary, root, task_root, base, task = make_fixture()
        payload = cli(
            "integrate",
            "--repo", str(root),
            "--expected-base-head", base,
            "--merge", f"agent/test={task}",
            "--integration-branch", "agent/integration/test",
        )
        self.assertEqual(payload["_returncode"], 0, payload)
        self.assertEqual(payload["status"], "verified")
        self.assertEqual(git(root, "rev-parse", "main"), payload["finalBaseHead"])
        result = subprocess.run(["git", "rev-parse", "--verify", "agent/integration/test"], cwd=root, capture_output=True)
        self.assertNotEqual(result.returncode, 0)

    def test_cleanup_rejects_a_moved_branch_tip(self):
        temporary, root, task_root, base, task = make_fixture()
        git(task_root, "checkout", "--detach", "main")
        git(root, "branch", "-f", "agent/test", "main")
        payload = cli(
            "cleanup", "--repo", str(root), "--expected-base-head", base,
            "--cleanup", f"agent/test={task}",
        )
        self.assertEqual(payload["_returncode"], 1)
        self.assertEqual(payload["status"], "cleanup-failed")
        self.assertEqual(payload["cleanup"][0]["reason"], "tip-moved")

    def test_minimal_config_uses_defaults(self):
        temporary, root, task_root, base, task = make_fixture()
        config = {
            "schemaVersion": 2,
            "allowWorktreeRemove": True,
            "commands": {
                "setup": command_output("print('setup')"),
                "verify": command_output("pass"),
                "runtimeStatus": command_output(
                    "import json; print(json.dumps({'state':'stopped','phase':'stopped','processes':{}}))"
                ),
                "runtimeStop": command_output("print('stop')"),
            },
        }
        (root / ".agent-integration.json").write_text(json.dumps(config), encoding="utf-8")
        payload = cli("discover", "--repo", str(root), "--json")
        self.assertEqual(payload["_returncode"], 0, payload)
        self.assertEqual(payload["baseBranch"], "main")
        candidates = [entry["branch"] for entry in payload.get("candidates", [])]
        self.assertIn("agent/test", candidates)

    def test_config_schema_below_minimum_is_rejected(self):
        temporary, root, task_root, base, task = make_fixture()
        config = json.loads((root / ".agent-integration.json").read_text())
        config["schemaVersion"] = 1
        (root / ".agent-integration.json").write_text(json.dumps(config), encoding="utf-8")
        payload = cli("discover", "--repo", str(root), "--json")
        self.assertEqual(payload["_returncode"], 1)
        self.assertEqual(payload["status"], "config-invalid")
        self.assertIn("at least 2", payload["message"])

    def test_config_schema_above_minimum_is_accepted(self):
        temporary, root, task_root, base, task = make_fixture()
        config = json.loads((root / ".agent-integration.json").read_text())
        config["schemaVersion"] = 3
        (root / ".agent-integration.json").write_text(json.dumps(config), encoding="utf-8")
        payload = cli("discover", "--repo", str(root), "--json")
        self.assertEqual(payload["_returncode"], 0, payload)


if __name__ == "__main__":
    unittest.main()
