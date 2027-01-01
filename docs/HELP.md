# Help and Ask HR on the phone (NH-543, step A)

What an employee sees, and what the code does. The alert when HR replies (NH-557) and tapping it (step C) are not here yet.

## Screens

- **Help tab** (`lib/help/help_tab.dart`): "How can we help?", a search box, the company's suggested answers as pills, your questions with a status, "Something private", and "Ask HR a question" straight after the list. Pull down to refresh.
- **Answer** (`answer_sheet.dart`): the company's words, "Open the link" or "Open the file" (https only; the file link is asked for at the tap), "That helps".
- **Ask HR** (`compose_screen.dart`): the box, a matching answer shown while typing, who will read it, the question "Is this private, or about someone in HR?" with "No, send it to HR" and "Yes", and "Send to HR". Nothing is chosen at first; with no answer Send sends nothing and says "This is required". Choosing Yes wipes the words and leaves one button, "Something private". The answer lives in this screen only (NH-565).
- **Chat** (`chat_screen.dart`): your words right, HR's left, the server's own sentence about the wait under the newest message. Refreshes every 30 seconds while on screen.
- **Something private** (`private_sheet.dart`): who to speak to. Opening it makes one call (the contacts). It sends nothing.

## Rules that matter

- Help is hidden when the server says 403 on `/today`. A failed check never hides it.
- One tap is one question. `request_id` belongs to the trimmed words alone and is kept until a send succeeds or the words change. A new `seen` keeps the same id.
- Everything typed lives in memory only (`HelpStore`), goes on sign-out, and is never logged or stored. Each screen has a `PrivacyCover`.
- No paid AI is called: search matches words on the company's own answers.

## Tests

`test/help/` answers the help desk routes in memory. Nothing calls the live system.

## Not proven

- Phone and mail links on a real iPhone (the simulator has neither).
- The test against the test system (AC-14) and side by side pictures (AC-13) wait for a build on Iggie's phone and a separate checker.
