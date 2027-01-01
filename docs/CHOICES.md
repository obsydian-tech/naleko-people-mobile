# Choices every phone card leans on (NH-531)

Written 31 Dec 2026. A later card may change one of these only by editing this
file in its own pull request and saying why.

## Rules that never bend
- This repository is public. No password, key, login, or Apple/AWS secret goes in it.
- Dev test system only. No production address, no store release.
- The company is never sent by the app. The server works it out from the signed-in person.

## Sign-in
- Library: `amazon_cognito_identity_dart_2` (pure Dart, does SRP). Added by NH-522, not before.
- Method: SRP, so the password is never sent as plain text. The dev web client also allows plain password and refresh; the app uses SRP and refresh only.
- Role comes from `cognito:groups` in the token. MFA is off on dev.
- Tokens are kept in the phone's secure storage (Keychain / Keystore), never in plain preferences. NH-522 picks the storage package.
- NH-522 must decide: session ran out, forgot password in or out, a person in two companies.

## Talking to the server
- One class does it: `lib/api/api_client.dart`. Screens never build requests.
- It sends `Authorization: Bearer <token>` and never a company.
- Errors come back as `ApiException(status, body)`; screens turn them into the app's own short words.

## Test-system addresses
- Passed in at build time with `--dart-define`, read in `lib/config/app_config.dart`:
  `API_BASE_URL`, `COGNITO_REGION`, `COGNITO_USER_POOL_ID`, `COGNITO_CLIENT_ID`.
- CI passes them from GitHub repository **variables** with the same names (not secrets: they are addresses, but they stay out of the code). TestFlight stops if one is missing; an app built without them starts and says which are missing.
- Example:
  `flutter run --dart-define=API_BASE_URL=... --dart-define=COGNITO_REGION=... --dart-define=COGNITO_USER_POOL_ID=... --dart-define=COGNITO_CLIENT_ID=...`

## How screens are tested
- `flutter test`: widget tests with a fake `http.Client` (`package:http/testing.dart`). No test calls the real server, Apple or the paid document read.
- Picture comparison (golden) tests wait until NH-521 and run on one kind of machine; not a required check until steady.
- The nightly sign-in check (separate card) uses a test login, never the web's employee login.

## What CI builds
- `Checks` job: analyze, test, web build, Android test file. Required on every pull request.
- iPhone build: on `main` after a merge and on a pull request, and only when `ios/`, `pubspec.*` or the checks file changed. It is not a required check (NH-529).
- TestFlight: by hand, or by itself once a day at 05:00 (South Africa) when the app files changed and the side-by-side check is written down (`docs/BUILD-CHECK.md`). At most once a day either way.
- Nightly check: 04:00, signs in with `NIGHTLY_EMAIL` / `NIGHTLY_PASSWORD` and lists the documents (`tool/nightly_check.dart`); also counts new TestFlight crash reports.

## Branches
- `main` is protected: pull request, the `Analyze, test, web and Android` check must pass, no force-push, no deletion.
- Branch names `feat/…`, `fix/…`; commits authored by Ignecious.

## Words
- Screen, alert and permission words take the recommended option and are logged in `docs/PHONE-DECISIONS.md` (standing rule 7a). Anything that emails or alerts real people waits for Iggie.
