# Phone decisions

One line per decision about screen, alert or permission words, or any choice taken on the recommended option.
Newest at the bottom. Iggie can change any of them.

| Date | Card | Decision | Why |
|---|---|---|---|
| 2026-12-31 | NH-531 | Skeleton uses `--dart-define` for addresses and a single `ApiClient`; sign-in library chosen: SRP via `amazon_cognito_identity_dart_2` (added in NH-522). | See docs/CHOICES.md. |
| 2026-12-31 | NH-522 | Sign-in words are the web's own, copied exactly (lib/auth/auth_words.dart). | Matches the web; Iggie approved them there. |
| 2026-12-31 | NH-522 | New words: "You were signed out. Sign in again." (session ran out); button "Sign in"; "Sign out"; fields "Email", "Password". | Short, plain. |
| 2026-12-31 | NH-522 | Forgot password is out of NH-522. | Keeps the card medium; a later card can add it. |
| 2026-12-31 | NH-522 | A person in two companies, or in none, is refused with "This account can't use Naleko People yet. Ask your HR team." | The server leaves tenant_id out for them; no way to choose yet. |
| 2026-12-31 | NH-522 | admin-only and manager logins are refused for now. | Only HR staff and employees have a home in milestone 1. |
| 2026-12-31 | NH-522 | Both network failure codes the library gives (NetworkError, Unknown error) show the no-connection words. | The library names every network failure one of the two. |
| 2026-12-31 | NH-521 | Home words kept from the approved prototype: "Nothing to do now", button "Ask HR", tabs "Home", "Me", "Help". Placeholder lines on Me and Help are draft. | Prototype wording; Iggie can change it. |
| 2026-12-31 | NH-521 | Tab names stop growing at 1.3 times text size so three tabs always fit; all other text follows the phone's size. | Tabs overflowed at the largest size in a test. |
| 2026-12-31 | NH-532 | Camera permission words: "Naleko People uses the camera so you can take a photo of your documents." Photos: "Naleko People reads only the photos you choose, such as a picture of your document." | Says why, in plain words. |
| 2026-12-31 | NH-532 | A temporary "Phone test" block on the Me tab: "Turn on alerts", "Copy alert code", "Take a photo", with short notes for on, refused and failed. Test alert reads "Naleko People" / "This is a test alert." | Only for the proof; the document and alert cards replace it. |
| 2026-12-31 | NH-523 | Face ID words: "Naleko People uses Face ID to open the app without your password." Prompt words: "Open Naleko People" (Android adds its own standard title above). | Says why, in plain words. |
| 2026-12-31 | NH-523 | A phone with no face or fingerprint set up shows the password screen at each fresh start. The phone's passcode does not count. | The card names face or fingerprint, with the password as the fallback. |
| 2026-12-31 | NH-523 | Unlock screen words are the approved prototype's: "Welcome", "Face ID", "Fingerprint", "Use password", "Checking it's you". The check starts when the button is tapped. | The card now says to match the prototype. |
| 2026-12-31 | NH-523 | The lock is asked when the app starts after being closed, and again after 5 minutes away (Iggie's answer on a decision card). Shorter trips, such as the camera or photo picker, do not ask. | Iggie's choice. |
| 2026-12-31 | NH-524 | The privacy notice, its title and the consent words are the server's and the web's, copied exactly (lib/onboarding/words.dart). | Same words a person accepts on the web. |
| 2026-12-31 | NH-524 | New words: "Take a photo", "Choose a photo", "Yes, send it", "Retake", "The photo is too dark. Take the photo again in good light.", "The photo is blurry. Take the photo again in good light.", "The camera is off. Turn it on in Settings, Naleko People.", "The camera could not be opened. Try again." | The web has no camera screen; the first four follow the approved prototype, the rest the web's short style. |
| 2026-12-31 | NH-524 | With the camera refused, an existing photo can be chosen instead. | A way forward without changing phone settings; the web also accepts a chosen file. |
| 2026-12-31 | NH-524 | Once the ID is sent, Home shows only "National ID, With HR" (or "Accepted"), not "Nothing to do now". | The bank letter may still be owed on the web; NH-524 covers the ID only. |
| 2026-12-31 | NH-532 | The app icon is the Naleko mark on its white tile, the design system's `pepla-app-icon.svg`. | Iggie asked for the logo as the app icon; the logo is never redrawn or recoloured. |
