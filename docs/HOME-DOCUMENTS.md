# New starter's Home and Documents panel (NH-525)

[Side by side with the prototype](screens/nh-525-side-by-side.png): iPhone look, light and dark, drawn by a throwaway test with made-up data (Inter stands in for the iPhone's font; the test phone's top and bottom gaps are set by hand, so the tab bar sits a little higher than on the prototype).

## What is on screen
- Home: the one card (unchanged, NH-524), the ring "n of N required / Before your first day", four tiles, and the "Bank change" row while one is with HR.
- Documents panel (`lib/onboarding/documents_panel.dart`): the four documents with their real state. It opens from the ring, the Documents tile and Me's Documents row through one `DocumentsFlow` (`lib/onboarding/documents_flow.dart`, one per sign-in), so both show the same answer, follow every refresh, send nothing while the company is paused, start the camera flow for the document tapped (any of the four, NH-541), and say so with Try again when there is no answer.
- The Bank tile and the Bank change row open the Bank panel from Me (`showBankPanel`).

## Where each state comes from
`GET /v1/me/documents`: NOT_UPLOADED, WITH_HR (also while HR's reading is still running), ACCEPTED, SENT_BACK. A sent-back file carries `reason` (shown as written) and `returnedBy` (HR's name; a name with "@" is dropped on the phone as well). Nothing about Batsi or the ID checks is read. The bank change comes from `GET /v1/me/requests` (type `bank_account`, status `waiting`), asked after Home is drawn so Home never waits for it; if that route does not answer, there is no row.

## When there is no answer
A refresh with no signal keeps what was on screen. A first load with no signal shows the offline line and the four tiles; Documents then shows the offline line with Try again. While the company is paused the tiles stay and no row of the panel starts a send. An open panel follows every refresh.

## Differences from the prototype
- The greeting says "Home" when the sign-in has no first name; with one it says "Hi <name>" (unchanged from NH-537).
- The ID row shows "With HR" once, not twice.
- The Ask HR tile says "This is coming soon.". (Add on the other three documents opens their own camera since NH-541.)
- The ring's number counts what the server marks as required (today the ID and the bank letter).

## Which card Home shows (NH-541)
Worked out from the server's list, never from a fixed list of required types. Owed = required and not sent, or sent back.

| What the server says | Card |
|---|---|
| ID sent back | "New ID photo needed" with HR's reason; the ID alone |
| Two or more owed, ID not sent back | "Upload your documents"; opens the run (below) |
| Only the ID owed | "New ID photo needed" |
| Only the bank letter owed | "Upload bank letter", or "Upload a new letter" with HR's reason |
| Only matric / another qualification owed | "Upload matric" / "Upload qualification", or "Upload a new certificate" |
| Nothing owed | "You're all set for today", with "HR is checking your ID." or "HR is checking your documents." |

The tap reads the server again first and picks the row again. While the company is paused there is no card with a button. A certificate that is not required and was sent back is in no card; it shows only in the panel.

## The run (NH-541 part 2)
`DocumentsFlow.startRun` opens one screen, `DocumentRunScreen` (`lib/onboarding/document_run.dart`), that holds every step, so Home never shows between two documents. The list is fixed by a fresh read at the tap: every owed document in the server's order, then the matric certificate when it is not required and not sent (it has "Skip"). For each document: the camera (a line of bars under the title, "Skip" under the shutter on a document that is not required), "Can you read it?" (`IdCheckScreen` in run mode: "Yes, next", "Yes, send it" on the last, "Retake"), "Checking your photo" (a PDF has none). A photo that passes goes on by itself to the next camera.

Each confirmed document goes to the flow's `DocumentQueue` (`document_queue.dart`, one per sign-in) and is sent in the background, one at a time, in order. From the moment it is confirmed Home, the ring and the panel show it as with HR (`_justSent`, kept per person, company and document); when it fails for good they go back to "owed". A failed upload is not shown over the next photo: it is tried again by itself when the next one goes, or at the end; when the file step got no answer the list is read first, and a file that arrived counts as sent. After one more "no connection" at the end the rest is not worked through. The end shows "Sending" while something is on its way (the close button goes Home and the uploads go on), then "Sent" and "Done", or the names of what did not go with "Try again" (only those) and "Done"; the server's refusal (400, 403, 404) shows its own words and no "Try again". Each job is checked for the same sign-in before the link, after it and before the file; signing out drops the photos. The whole run, from the notice to "Done", is work an alert tap waits for; the uploads going on after it are not.

## Not done
- No real iPhone check (dots per inch, "Sharp" on fine print, the 48-megapixel photo's memory, how long iOS lets an upload run after the app is put away) and no look by someone other than the builder (AC-13).
- No real iPhone check and no look by someone other than the builder.
