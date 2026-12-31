# Naleko People (phone app)

A Flutter app for iPhone and Android. Today it only shows the app name.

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

- `Checks` runs on every push to `main` and on pull requests: analyze, tests, web build and an Android test file (`app-debug.apk`) to install by hand. The iPhone build runs only on `main`, and only when iPhone files changed.
- Choices every card leans on: `docs/CHOICES.md`. Decisions on words: `docs/PHONE-DECISIONS.md`.
- `TestFlight` is started by hand from the Actions tab. It builds the iPhone app and uploads it to TestFlight.

- `Test alert` is started by hand and sends one alert to the iPhone whose code you paste (needs the secrets `APNS_KEY_ID`, `APNS_KEY_P8`, `APPLE_TEAM_ID`).

`TestFlight` needs four repository secrets: `APPLE_TEAM_ID`, `ASC_KEY_ID`, `ASC_ISSUER_ID` and `ASC_KEY_P8`.
