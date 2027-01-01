# Your details on the phone (NH-542)

The Me tab for an employee. Spec: `onboarding-cards/specs/NH-542.md` (project files). App only; the five
routes are the web's own (`GET/PATCH /v1/me/details`, `POST /v1/me/details/reveal`, `GET /v1/me/requests`,
`GET /v1/me/documents`). No request names a person or a company.

## Showing a hidden number (bank account, ID number, tax number)

1. Every Show asks for **face or fingerprint**, every time, and also checks that the phone's set of faces is still the one set up at sign-in (NH-559). The phone's passcode does not count
   (`biometricOnly: true`).
2. The call is made only after the check passes, and only if, at that moment: the panel is still open, the app
   has not gone out of sight since the tap, the unlock screen is not up, and the same person is signed in.
3. One check shows **one** number. The ID does not open the tax number.
4. It hides on a second tap, after 2 minutes, when the panel closes, when the app goes **out of sight**
   (`hidden`, not `inactive`: the face prompt itself makes the app inactive), and on sign-out.
5. No face or fingerprint set up, or a build with no lock (the browser build): the number stays hidden.
   HR's Check uses `confirm()`, which says yes in a build with no lock; a Show must not use it.
6. A second tap while one is under way does nothing. Going out of sight ends the tap, so the next tap works.
   The check for a Show does not carry on after the person leaves the app (`carryOnAway: false`).
7. The number lives only in the open panel, in memory. Never in storage, the clipboard, a log or an error text.
   Every error from the API class becomes "not reached"; the original is never kept (a `FormatException` carries
   the text it was reading).
8. Panels sit under `PrivacyCover`, so the iPhone app switcher keeps no picture.

Code: `lib/me/reveal_controller.dart` (the rules above), `lib/me/my_details.dart` (the API class),
`lib/me/details_holder.dart` (the last answer, one per sign-in, emptied on sign-out), `lib/me/panels.dart`.

## Saving phone and address

The panel keeps the `version` and values it opened with. Only a save, or a `CHANGED` answer, replaces them; a
refresh behind the open panel never does, so HR's change is not overwritten without a word. Only changed
fields are sent (trimmed), so someone with no address on record can still save a phone number.

## Side by side with the prototype (AC-17)

Done on 1 January 2027 by the separate reviewer: Me and the four panels, iPhone and Android look, light and
dark, against the prototype. They match apart from the list below, and the Documents row, which now opens the
Documents panel (NH-525) and (until NH-530) had no second line. Pictures: `phone-app/nh-542-pr20-review/` in the project files.

| Prototype | App | Why |
|---|---|---|
| One tap opens both ID and tax numbers | One at a time | The server records each Show |
| "Change account" stays while a change is With HR | Hidden | The web hides it; one bank change at a time |
| Account number only | Number, with bank, branch and type under it | The web shows them |
| "1012 344 417" in groups | As the server sends it | Matches the web |
| No line about recording | "Showing this is recorded" | The person should know, as on the web |
| Emergency contact: one | Up to two | The record holds two |

## On a real iPhone (AC-18)

Not done. Needs a login whose record has bank, ID and tax numbers. Compare each value with My details on the
web, show a number with Face ID, look at the app switcher while it is showing, change the address and see it on
the web, then put it back.
