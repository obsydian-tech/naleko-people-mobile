import os
import subprocess
import tempfile
import unittest
from unittest import mock
from datetime import datetime, timedelta, timezone

import build_gate

NOW = datetime(2027, 1, 2, 2, 0, tzinfo=timezone.utc)
OLD = NOW - timedelta(hours=30)
RECENT = NOW - timedelta(hours=3)


class Decide(unittest.TestCase):
    def test_a_person_always_goes_ahead(self):
        go, _ = build_gate.decide("workflow_dispatch", "aaa", set(), False, RECENT, NOW)
        self.assertTrue(go)

    def test_timed_run_needs_the_check(self):
        go, reason = build_gate.decide("schedule", "aaa", set(), True, OLD, NOW)
        self.assertFalse(go)
        self.assertIn("side-by-side", reason)

    def test_timed_run_with_the_check(self):
        go, _ = build_gate.decide("schedule", "aaa", {"aaa"}, True, OLD, NOW)
        self.assertTrue(go)

    def test_check_for_other_app_files_does_not_count(self):
        go, _ = build_gate.decide("schedule", "bbb", {"aaa"}, True, OLD, NOW)
        self.assertFalse(go)

    def test_nothing_changed(self):
        go, _ = build_gate.decide("schedule", "aaa", {"aaa"}, False, OLD, NOW)
        self.assertFalse(go)

    def test_at_most_one_a_day(self):
        go, _ = build_gate.decide("schedule", "aaa", {"aaa"}, True, RECENT, NOW)
        self.assertFalse(go)

    def test_first_ever_run(self):
        go, _ = build_gate.decide("schedule", "aaa", {"aaa"}, True, None, NOW)
        self.assertTrue(go)

    def test_checked_file_ignores_notes(self):
        text = "# notes\n\naaa 2027-01-02 reviewer docs/builds/aaa.md\n"
        self.assertEqual(build_gate.checked_hashes(text), {"aaa"})


    def test_checked_line_needs_its_report(self):
        text = "aaa 2027-01-02 reviewer docs/builds/aaa.md\n"
        self.assertEqual(build_gate.checked_hashes(text, lambda path: False), set())
        self.assertEqual(build_gate.checked_hashes(text, lambda path: True), {"aaa"})

    def test_line_without_a_report_name_does_not_count(self):
        self.assertEqual(build_gate.checked_hashes("aaa 2027-01-02\n"), set())


class Fingerprint(unittest.TestCase):
    """F-1: anything that shapes the build changes the fingerprint."""

    def test_phone_parts_and_the_workflow_are_counted(self):
        self.assertIn("packages", build_gate.APP_PATHS)
        self.assertIn(".github/workflows/testflight.yml", build_gate.APP_PATHS)

    def test_editing_a_package_file_changes_it(self):
        with tempfile.TemporaryDirectory() as repo:
            def run(*args):
                subprocess.run(args, cwd=repo, check=True, capture_output=True)

            run("git", "init", "-q")
            os.makedirs(os.path.join(repo, "packages/phone_parts"))
            part = os.path.join(repo, "packages/phone_parts/a.dart")
            open(part, "w").write("one")
            run("git", "add", "-A")
            run("git", "-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qm", "a")
            before = self.hash_in(repo)
            open(part, "w").write("two")
            run("git", "add", "-A")
            run("git", "-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qm", "b")
            self.assertNotEqual(before, self.hash_in(repo))

    @staticmethod
    def hash_in(repo):
        here = os.getcwd()
        os.chdir(repo)
        try:
            return build_gate.content_hash()
        finally:
            os.chdir(here)


def run_(run_id, created, sha="s1"):
    return {"id": run_id, "created_at": created, "head_sha": sha, "conclusion": "success"}


def job(conclusion):
    return {"name": build_gate.UPLOAD_JOB, "conclusion": conclusion}


class LastUploads(unittest.TestCase):
    """F-3: a timed run that decided "no upload" is not an upload."""

    def test_skipped_upload_job_counts_for_nothing(self):
        runs = [run_(2, "2027-01-01T03:00:00Z", "skipped-sha")]
        self.assertEqual(build_gate.last_uploads(runs, lambda i: [job("skipped")]), (None, None))

    def test_real_upload_counts(self):
        runs = [run_(2, "2027-01-01T03:00:00Z", "new"), run_(1, "2026-12-31T03:00:00Z", "old")]
        jobs = {2: [job("skipped")], 1: [job("success")]}
        started, good = build_gate.last_uploads(runs, lambda i: jobs[i])
        self.assertEqual(good, "old")
        self.assertEqual(started.day, 31)

    def test_failed_upload_blocks_the_day_but_is_not_good(self):
        runs = [run_(2, "2027-01-01T03:00:00Z", "bad")]
        started, good = build_gate.last_uploads(runs, lambda i: [job("failure")])
        self.assertIsNotNone(started)
        self.assertIsNone(good)


class ThroughMain(unittest.TestCase):
    """A skipped run yesterday, the check written today, same app files: go."""

    def test_skipped_yesterday_then_checked_today_goes(self):
        fingerprint = build_gate.content_hash()
        with tempfile.TemporaryDirectory() as tmp:
            report = os.path.join(tmp, "report.md")
            open(report, "w").write("x")
            checked = os.path.join(tmp, "CHECKED.txt")
            open(checked, "w").write(f"{fingerprint} 2027-01-02 reviewer {report}\n")
            out = os.path.join(tmp, "out")

            def fake_github(path):
                if path.startswith("actions/workflows"):
                    return {"workflow_runs": [run_(5, "2027-01-01T03:00:00Z", "skipped-sha")]}
                return {"jobs": [job("skipped")]}

            env = {
                "GITHUB_EVENT_NAME": "schedule",
                "GITHUB_RUN_ID": "9",
                "GITHUB_OUTPUT": out,
                "GITHUB_STEP_SUMMARY": os.devnull,
            }
            with mock.patch.dict(os.environ, env), mock.patch.object(
                build_gate, "github", fake_github
            ), mock.patch.object(build_gate, "CHECKED_FILE", checked):
                build_gate.main()
            self.assertIn("go=true", open(out).read())


class NightlyCanGoRed(unittest.TestCase):
    """F-2: a step that pipes into tee needs pipefail, which `shell: bash` gives."""

    def test_nightly_uses_explicit_bash(self):
        import re

        path = os.path.join(os.path.dirname(__file__), "..", ".github/workflows/nightly-check.yml")
        text = open(path).read()
        self.assertRegex(text, r"(?m)^defaults:\n  run:\n    shell: bash$")

    def test_explicit_bash_stops_on_a_piped_failure(self):
        code = subprocess.run(
            ["bash", "-e", "-o", "pipefail", "-c", "false | tee /dev/null"]
        ).returncode
        self.assertNotEqual(code, 0)


if __name__ == "__main__":
    unittest.main()
