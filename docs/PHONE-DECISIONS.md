# Phone decisions

One line per decision about screen, alert or permission words, or any choice taken on the recommended option.
Newest at the bottom. Iggie can change any of them.

| Date | Card | Decision | Why |
|---|---|---|---|
| 2026-12-31 | NH-531 | Skeleton uses `--dart-define` for addresses and a single `ApiClient`; sign-in library chosen: SRP via `amazon_cognito_identity_dart_2` (added in NH-522). | See docs/CHOICES.md. |

## NH-522 sign-in (31 Dec 2026)
- D-522.1 Sign-in words are the web's own, copied exactly (`lib/auth/auth_words.dart`).
- D-522.2 New words: "You were signed out. Sign in again." (session ran out); button "Sign in"; "Sign out"; fields "Email" and "Password".
- D-522.3 Forgot password is out of NH-522.
- D-522.4 A person in two companies, or in no company, is refused with "This account can't use Naleko People yet. Ask your HR team." until the server offers a way to choose.
- D-522.5 `admin`-only and `manager` logins are refused for now; only HR staff and employees have a home in milestone 1.
- D-522.6 The library reports every network failure as `NetworkError` or `Unknown error`; both show the "no connection" words.
