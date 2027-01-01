"""Counts TestFlight feedback and crash reports from the last day (NH-534).

Prints counts and dates only. A run page on a public repository is public, so
a tester's words, name and email never go on it: read those in App Store
Connect, under TestFlight, Feedback and Crashes.

Exit 1 (red) when a crash report is new, so it cannot be missed.
"""

import json
import os
import sys
import urllib.error
import urllib.parse
import urllib.request
from datetime import datetime, timedelta, timezone

from check_apple_setup import BUNDLE_ID, NAMES, token

API = "https://api.appstoreconnect.apple.com"
KINDS = (
    ("crash reports", "betaFeedbackCrashSubmissions"),
    ("feedback with a picture", "betaFeedbackScreenshotSubmissions"),
)


def fetch(jwt, path, **query):
    url = f"{API}{path}?{urllib.parse.urlencode(query)}"
    request = urllib.request.Request(url, headers={"Authorization": f"Bearer {jwt}"})
    with urllib.request.urlopen(request, timeout=60) as response:
        return json.load(response)["data"]


def main():
    missing = [name for name in NAMES if not os.environ.get(name, "").strip()]
    if missing:
        sys.exit("FAIL: missing repository secrets: " + ", ".join(missing))
    jwt = token(
        os.environ["ASC_KEY_ID"].strip(),
        os.environ["ASC_ISSUER_ID"].strip(),
        os.environ["ASC_KEY_P8"],
    )
    try:
        apps = fetch(jwt, "/v1/apps", **{"filter[bundleId]": BUNDLE_ID})
    except urllib.error.HTTPError as error:
        sys.exit(f"FAIL: Apple answered {error.code} when looking for the app.")
    if not apps:
        sys.exit("FAIL: there is no app with this ID in App Store Connect.")
    app_id = apps[0]["id"]

    since = datetime.now(timezone.utc) - timedelta(days=1)
    new_crashes = 0
    for label, route in KINDS:
        try:
            items = fetch(jwt, f"/v1/apps/{app_id}/{route}", limit=50, sort="-createdDate")
        except urllib.error.HTTPError as error:
            print(
                f"WARNING: Apple answered {error.code} for {label}, so they were not read. "
                "Look in App Store Connect, TestFlight."
            )
            continue
        recent = [
            i
            for i in items
            if datetime.fromisoformat(i["attributes"]["createdDate"].replace("Z", "+00:00")) >= since
        ]
        print(f"{len(recent)} new {label} in the last day.")
        if route == "betaFeedbackCrashSubmissions":
            new_crashes = len(recent)
    if new_crashes:
        print("::error title=New TestFlight crash report::Open App Store Connect, TestFlight, Crashes.")
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
