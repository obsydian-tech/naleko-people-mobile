# Alerts on the iPhone (NH-529)

An alert tells HR an ID is waiting, or tells a new starter their ID was sent back or accepted. A tap opens the screen the alert is about. The phone asks for face or fingerprint when the app was closed or away 5 minutes; an employee's new-photo alert in the open app asks once more; HR's ID alert asks nothing more (NH-566). The server sends the alerts (NH-528); this app asks for permission, says which phone to send to, and opens the right screen.

## What the alerts carry

| `kind` | For | Id | A tap opens |
|---|---|---|---|
| `id_waiting` | HR | `document_id` | That ID, in the check panel |
| `id_sent_back` | Employee | `document_id` | The camera for the ID, with HR's reason on it |
| `id_accepted` | Employee | `document_id` | Home with the Documents panel open |
| anything else | | | The app as normal, with no extra face check |

The words are the server's (see `docs/PHONE-DECISIONS.md`). The app never writes one. The alert only points: everything on screen is read fresh with the person's own sign-in. For `id_sent_back` the id is not compared, because `GET /v1/me/documents` gives no ids; what counts is that this person's ID is sent back now.

More kinds are one line in `lib/alerts/alert_kinds.dart`. The waiting tap, the face check, the sign-in and the closing of panels are written once around that list.

## Asking

- Employee: the first time Home shows the ID as with HR. HR: the first time HR Home has loaded its list. Never at sign-in, never over an open panel or with a tap waiting. The iPhone asks only when it has never asked; only alerts and sound, no number on the icon.
- A "no" stops nothing. "Alerts are off" / "Turn them on in Settings." shows in the account panel (employee) or Me (HR) and opens the app's page in Settings. Turned on later: the app sees it when it comes back to the front.

## Telling the server

`PUT /v1/me/phones` with `token` and `service` (`test` for a debug build, `live` for the rest; Swift decides with `#if DEBUG`, set on the Runner target's Debug configuration only). Sent at every sign-in, when the app starts and is unlocked, when permission is given and when Apple hands over a new token. Never the company or the person. The token is asked from the iPhone each time and held in memory only.

| Answer | The app |
|---|---|
| 200 | Done for this session, unless the token changes |
| 409, 400, 403 | Stop for this session, show nothing |
| 401, 404, 500, no connection, over 10 seconds, no token | Try once more each time the app comes back to the front |

## Signing out

Only the Sign out button. The sign-in screen shows at once. The phone's alerts are stopped and old alerts taken off the screen at once; behind that, for 10 seconds at most, a register still under way gets up to 4 seconds to finish, then `POST /v1/me/phones/remove` goes with the copied sign-in (renewed once without touching the app's session or storage). A new register waits until that ends. If the remove got no answer, the app registers once more the next time it comes to the front.

## A tap

Swift passes every response on as it came (the alert's id, the action, the top-level text values except `aps`, at most 10). Dart chooses: only the normal tap counts; a second copy of the same alert id is dropped, even after the first was opened; `kind` and ids must be text, ids `A-Z a-z 0-9 _ -` up to 100 (a bad id opens Home). The app holds one waiting tap, the newest, for 15 minutes. It opens once the opening has played, someone is signed in and unlocked, the app is in front and their Home is there, and nothing protected is in the way (a photo being taken, HR's decision on its way, a details form with changes).

Face check: unlock screen (closed or away 5 minutes) starts the check by itself. In the open app an employee's new-photo alert asks once ("Checking it's you" shows while it is asked); HR's ID alert does not ask (NH-566, Iggie 1 January), because opening the app and coming back after 5 minutes already asked. HR who signs in with a password opens the ID without a face check too. The one-time pass (60 seconds, one ID) is still in the code for the employee's alert and is not used for HR; it can go when NH-559 has merged. Not passed in the open app: the person stays signed in on Home.

Order: wait, face (not for HR's ID), close plain panels, read, open. The tap makes its own read (not the screen's ordinary refresh) and opens on that answer alone.

## Not in this card

Sending alerts (NH-528), the chat that "HR replied" opens (NH-543 step C), Android, a number on the icon, choosing which alerts to get.

## Proof on a real phone (by hand)

AC-19 each of the three alerts tapped with the app closed, in the background and open: the right screen (HR's ID asks nothing more than the app's own check; an employee's new-photo alert in the open app asks once). AC-20 one tap while signed out; one sign-out, then HR decides: no alert arrives. AC-21 one cold start from the locked screen (the one thing no automatic test can show). Needs NH-527 and NH-528 on the test system, Apple's key in place, and employee and HR logins with real email addresses.
