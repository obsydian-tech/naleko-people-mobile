"""Decides whether the TestFlight workflow may upload on its own (NH-534).

A person pressing "Run workflow" always goes ahead (a warning says if the
side-by-side check is missing). A timed run goes ahead only when:
  1. the app files changed since the last good upload,
  2. no upload was started in the last 20 hours (at most one a day), and
  3. the side-by-side check for exactly these app files is written down in
     docs/builds/CHECKED.txt.

Prints go=true or go=false to $GITHUB_OUTPUT and the reason to the run page.
Never prints a secret.
"""

import hashlib
import json
import os
import subprocess
import sys
import urllib.request
from datetime import datetime, timedelta, timezone

APP_PATHS = ["lib", "ios", "android", "assets", "pubspec.yaml", "pubspec.lock"]
CHECKED_FILE = "docs/builds/CHECKED.txt"
QUIET_HOURS = 20


def git(*args):
    return subprocess.run(["git", *args], capture_output=True, text=True, check=True).stdout


def content_hash(ref="HEAD"):
    """One short fingerprint of everything that goes into the app."""
    listing = git("ls-tree", "-r", ref, "--", *APP_PATHS)
    return hashlib.sha256(listing.encode()).hexdigest()[:16]


def checked_hashes(text):
    found = set()
    for line in text.splitlines():
        line = line.strip()
        if line and not line.startswith("#"):
            found.add(line.split()[0])
    return found


def decide(event, fingerprint, checked, app_changed, last_upload_started, now):
    """Returns (go, reason)."""
    if event != "schedule":
        if fingerprint not in checked:
            return True, (
                f"Started by a person. The side-by-side check for {fingerprint} "
                "is not written down yet; the build goes ahead because a person asked."
            )
        return True, "Started by a person. The side-by-side check is written down."
    if not app_changed:
        return False, "The app files have not changed since the last upload."
    if last_upload_started and now - last_upload_started < timedelta(hours=QUIET_HOURS):
        return False, "An upload was started in the last 20 hours. At most one a day."
    if fingerprint not in checked:
        return False, (
            f"No upload: the side-by-side check for app files {fingerprint} is not "
            f"written down in {CHECKED_FILE}. See docs/BUILD-CHECK.md."
        )
    return True, f"Upload: app files {fingerprint} changed and were checked side by side."


def github(path):
    request = urllib.request.Request(
        f"https://api.github.com/repos/{os.environ['GITHUB_REPOSITORY']}/{path}",
        headers={
            "Authorization": f"Bearer {os.environ['GITHUB_TOKEN']}",
            "Accept": "application/vnd.github+json",
        },
    )
    with urllib.request.urlopen(request, timeout=60) as response:
        return json.load(response)


def parse_time(text):
    return datetime.fromisoformat(text.replace("Z", "+00:00"))


def main():
    event = os.environ.get("GITHUB_EVENT_NAME", "")
    fingerprint = content_hash()
    try:
        with open(CHECKED_FILE, encoding="utf-8") as handle:
            checked = checked_hashes(handle.read())
    except FileNotFoundError:
        checked = set()

    runs = github("actions/workflows/testflight.yml/runs?per_page=30&status=completed")["workflow_runs"]
    current = int(os.environ.get("GITHUB_RUN_ID", "0"))
    others = [r for r in runs if r["id"] != current and r["conclusion"] != "cancelled"]
    last_upload_started = max((parse_time(r["created_at"]) for r in others), default=None)
    good = [r for r in others if r["conclusion"] == "success"]
    app_changed = True
    if good:
        last_good = good[0]["head_sha"]
        app_changed = (
            subprocess.run(
                ["git", "diff", "--quiet", last_good, "HEAD", "--", *APP_PATHS]
            ).returncode
            != 0
        )

    go, reason = decide(
        event, fingerprint, checked, app_changed, last_upload_started, datetime.now(timezone.utc)
    )
    print(("GO: " if go else "NO UPLOAD: ") + reason)
    with open(os.environ.get("GITHUB_STEP_SUMMARY", os.devnull), "a", encoding="utf-8") as summary:
        summary.write(("Upload: yes. " if go else "Upload: no. ") + reason + "\n")
    with open(os.environ.get("GITHUB_OUTPUT", os.devnull), "a", encoding="utf-8") as out:
        out.write(f"go={'true' if go else 'false'}\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
