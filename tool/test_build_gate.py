import unittest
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


if __name__ == "__main__":
    unittest.main()
