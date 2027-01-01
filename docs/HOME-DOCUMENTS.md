# New starter's Home and Documents panel (NH-525)

[Side by side with the prototype](screens/nh-525-side-by-side.png), drawn by a throwaway test with made-up data (Roboto stands in for the phone's font, so letter weight differs).

## What is on screen
- Home: the one card (unchanged, NH-524), the ring "n of N required / Before your first day", four tiles, and the "Bank change" row while one is with HR.
- Documents panel (`lib/onboarding/documents_panel.dart`): the four documents with their real state. `OnboardingApi.load()` returns them as `MyOnboarding.documents`, so Me (NH-542, PR 20) can open the same panel: `showAppSheet(context, builder: (_) => DocumentsPanel(documents: mine.documents, onAdd: ...))`.

## Where each state comes from
`GET /v1/me/documents`: NOT_UPLOADED, WITH_HR (also while HR's reading is still running), ACCEPTED, SENT_BACK. A sent-back file carries `reason` and `returnedBy` (HR's name; an address with "@" is dropped on the phone as well). Nothing about Batsi or the ID checks is read. The bank change comes from `GET /v1/me/requests` (type `bank_account`, status `waiting`); if that route does not answer, there is no row.

## Differences from the prototype
- The greeting says "Home" when the sign-in has no first name; with one it says "Hi <name>" (unchanged from NH-537).
- The ID row shows "With HR" once, not twice.
- The Bank tile, Ask HR tile and Bank change row say "This is coming soon."; Add on Bank letter, Matric certificate and Other qualifications too.
- The ring's number counts what the server marks as required (today the ID and the bank letter).
- The prototype's tick colour on "Accepted" is the company colour here, not green.

## Not done
- No real iPhone check and no look by someone other than the builder.
