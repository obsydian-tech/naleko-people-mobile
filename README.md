# Naleko People (phone app)

A Flutter app for iPhone and Android.

- App ID: `com.naleko.peopleMobile`
- Flutter: 3.50.4
- This repository is public. Never commit keys, passwords or logins.

## Run it

```bash
flutter pub get
flutter test
flutter run -d chrome
```

## Builds

- `Checks` runs on every push to `main` and on pull requests: analyze, tests, web build and an Android test file (`app-debug.apk`) to install by hand. The iPhone build runs on `main` and on pull requests, and only when iPhone files changed (it is not a required check).
- Optional build values: `DOCUMENT_API_BASE_URL` (HR's documents), `TALENT_FLOW_API_BASE_URL` (recruitment), `AGENT_API_BASE_URL` (Batsi). A build without one still starts.
- Choices every card leans on: `docs/CHOICES.md`. Decisions on words: `docs/PHONE-DECISIONS.md`.
- `TestFlight` is started by hand from the Actions tab, or runs by itself once a day under the rules below. It builds the iPhone app and uploads it to TestFlight.

`TestFlight` needs four repository secrets: `APPLE_TEAM_ID`, `ASC_KEY_ID`, `ASC_ISSUER_ID` and `ASC_KEY_P8`.

## Testers and the nightly check (NH-534)
- Install steps for testers: `docs/INSTALL.md`.
- The side-by-side check before a build goes out: `docs/BUILD-CHECK.md`.
- `TestFlight` also runs by itself once a day, but only when the app files changed and the check is written down in `docs/builds/CHECKED.txt`.
- `Nightly check` (04:00) signs in to the test system with a test login and lists its documents, and counts new TestFlight crash reports. It needs two more repository secrets: `NIGHTLY_EMAIL` and `NIGHTLY_PASSWORD` (a test login made for this, never the web's automatic-test login).
