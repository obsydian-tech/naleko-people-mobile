# Install the Naleko People test app

This is a test app for the test system. It is not in the App Store or Google Play.
Today the only tester is Iggie, on an iPhone.

## iPhone (TestFlight)

1. Open the TestFlight app on the iPhone. If it is not there, get it from the App Store (it is free).
2. Open Naleko People and tap Install or Update. The newest build is at the top.
3. Open the app and sign in with your test login.
4. To send a note or a picture of a fault: in TestFlight open Naleko People, tap Send Beta Feedback. A crash is sent for you when TestFlight asks.
5. New builds arrive at most once a day, and only after the side-by-side check (`docs/BUILD-CHECK.md`).

To add a new iPhone tester, the owner adds their Apple ID email in App Store Connect, TestFlight, group `obsydian-testers`. They get an email to accept.

## Android (install file)

1. On the phone, open this page in the browser and sign in to GitHub: https://github.com/obsydian-tech/naleko-people-mobile/actions/workflows/checks.yml
2. Tap the newest run with a green tick on `main`. At the bottom, under Artifacts, download `naleko-people-android`. It is a zip with `app-debug.apk` inside.
3. Unzip it and tap `app-debug.apk`. Android asks to allow installs from this source: allow it for this one install.
4. Open Naleko People and sign in with your test login.
5. The file is kept for 14 days, then a newer one must be used.

This is a test file, not a store release. Android phone alerts are not ready yet (NH-553).

## If something goes wrong
- "Could not sign in": check the email and password, then tell the owner. The nightly check (`Nightly check` in the Actions tab) shows whether the test system itself is answering.
- A build you expected is missing: the daily upload skipped it. The run `TestFlight` in the Actions tab says why on its front page.
