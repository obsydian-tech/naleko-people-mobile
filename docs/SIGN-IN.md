# Sign-in (NH-522)

Numbered so the reviewer can tick each line.

1. Sign-in uses the secure remote password method (`amazon_cognito_identity_dart_2`, default flow). The password is never sent as plain text and never stored.
2. The test system addresses come from `--dart-define` (see `docs/CHOICES.md`). With none, the app shows which are missing. No password, key or login is in the repository.
3. A person in group `hr_staff` lands on the HR home; a person in `employee` on the employee home. Both homes are placeholders for later cards. Other roles (`admin`, `manager`, `guest` only) are told "This account can't use Naleko People yet. Ask your HR team." and nothing is kept.
4. The company is never typed or sent. It is read from the `tenant_id` claim the server puts in the token. A person with no `tenant_id` claim is refused with the same words as (3). **Two companies:** the server's token step leaves out `tenant_id` when a person is in more than one company, so the app refuses them. A company picker is out of scope until the server offers one.
5. Messages (the web's own sign-in words, exactly): wrong password and unknown email read the same; too many attempts; no connection; "Use the link in your invite email to set your password." for a new-password-required or unconfirmed account; second sign-in step not offered; anything else. New short words for the phone: "You were signed out. Sign in again." when the session ran out.
6. **Forgot password: out** for this card. The web has it; a later card can add it. A new-password-required person is sent to their invite email.
7. Only the sign-in name and the refresh token are kept, in the phone's secure store (Keychain / Keystore) via `flutter_secure_storage`. The ID token lives in memory. Sign out removes both.
8. On start, a saved session is renewed with the refresh token. No connection keeps the saved session for a retry; a refused refresh token clears it and says the person was signed out.
9. The server gets the ID token (the same token the web sends) as `Authorization: Bearer`. `AuthController.idToken()` renews it a minute before it runs out, once even when several requests ask at once. If renewal is refused the person is signed out with the message in (5); with no connection they stay signed in.
10. (NH-523) On a fresh start with a saved session, iPhone and Android show "Welcome", one Face ID or Fingerprint button and "Use password". The saved token is not used until face or fingerprint passes. The phone's passcode does not count. "Use password", or a check that fails, is cancelled, is not set up or is not allowed, shows the password screen, and the saved session stays for the next start. It is asked when the app starts after being closed, and again after 5 minutes or more away from the app (decided by Iggie, 31 December). After time away the screen underneath is kept and returns when the check passes; a failed check or "Use password" signs out to the password screen. It is a lock on the phone only; the web build has none.

## Not proven here
- The face or fingerprint prompt on a real iPhone or Android phone. Tests use a fake lock.
- A real sign-in against the test system. Tests use a fake sign-in service. Someone needs to sign in on a phone or in Chrome with a test login (not the web's employee login, which the nightly web run wipes).
- `flutter_secure_storage` on a real iPhone or Android phone (no entitlement change is expected; Keychain works without one).

## Known and left for later (from the review)
- Sign out is on the phone only; the refresh token is not revoked on the server. Decide before real users.
- With no connection while renewing, `idToken()` gives null and the request goes out without a token (the server refuses it). A later card should show "no connection" instead.
- The app reads the token's claims for the role and home but does not check its signature; the server is the real check. `company_paused` is not used yet.
- Do not turn on refresh-token rotation for the app client; the library does not support it.
- If the secure store fails during sign-out, the saved token may remain and sign the person back in at the next start (rare).
