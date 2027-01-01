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
| 2026-12-31 | NH-522 | admin-only and manager logins are refused for now. Replaced on 2027-01-01 by NH-554 (below). | Only HR staff and employees had a home in milestone 1. |
| 2026-12-31 | NH-522 | Both network failure codes the library gives (NetworkError, Unknown error) show the no-connection words. | The library names every network failure one of the two. |
| 2026-12-31 | NH-521 | First Home words: "Nothing to do now", button "Ask HR". Corrected by NH-537: the prototype says "You're all set for today", and the app now does too. | The first version was wrongly logged as prototype wording. |
| 2026-12-31 | NH-521 | Tab names stop growing at 1.3 times text size so three tabs always fit; all other text follows the phone's size. | Tabs overflowed at the largest size in a test. |
| 2026-12-31 | NH-532 | Camera permission words: "Naleko People uses the camera so you can take a photo of your documents." Photos: "Naleko People reads only the photos you choose, such as a picture of your document." | Says why, in plain words. |
| 2026-12-31 | NH-532 | A temporary "Phone test" block on the Me tab: "Turn on alerts", "Copy alert code", "Take a photo", with short notes for on, refused and failed. Test alert reads "Naleko People" / "This is a test alert." | Only for the proof; the document and alert cards replace it. |
| 2026-12-31 | NH-524 | The privacy notice, its title and the consent words are the server's and the web's, copied exactly (lib/onboarding/words.dart). | Same words a person accepts on the web. |
| 2026-12-31 | NH-524 | New words: "Take a photo", "Choose a photo", "Yes, send it", "Retake", "The photo is too dark. Take the photo again in good light.", "The photo is blurry. Take the photo again in good light.", "The camera is off. Turn it on in Settings, Naleko People.", "The camera could not be opened. Try again." | The web has no camera screen; the first four follow the approved prototype, the rest the web's short style. |
| 2026-12-31 | NH-524 | With the camera refused, an existing photo can be chosen instead. | A way forward without changing phone settings; the web also accepts a chosen file. |
| 2026-12-31 | NH-524 | Once the ID is sent, Home shows only "National ID, With HR" (or "Accepted"), not "Nothing to do now". | The bank letter may still be owed on the web; NH-524 covers the ID only. |
| 2026-12-31 | NH-524 | Screens follow the approved prototype and the card; these replace the earlier "Take a photo", "Choose a photo" and the long dark and blur messages. New: "New ID photo needed", "Take photo", "Before you upload", "Can you read it?", "Checking your photo", "Light enough", "Too dark", "Sharp", "Move to better light and try again.", "With HR.", "Done", "HR is checking your ID." | The prototype is the spec. |
| 2026-12-31 | NH-524 | Home asks for the document states before the notice is accepted, so it can show the ID card first. This only reads the person's own states. | The card puts Home before "Before you upload"; the server allows the read. |
| 2026-12-31 | NH-524 | "You're all set for today" only when no other required document is owed. | Otherwise it would not be true. |
| 2026-12-31 | NH-524 | Android keeps no recent-apps picture of the app; before Android 13 that also stops screenshots. | The older phones have no other way, and a document must not be left there. |
| 2026-12-31 | NH-523 | Face ID words: "Naleko People uses Face ID to open the app without your password." Prompt words: "Open Naleko People" (Android adds its own standard title above). | Says why, in plain words. |
| 2026-12-31 | NH-523 | A phone with no face or fingerprint set up shows the password screen at each fresh start. The phone's passcode does not count. | The card names face or fingerprint, with the password as the fallback. |
| 2026-12-31 | NH-523 | Unlock screen words are the approved prototype's: "Welcome", "Face ID", "Fingerprint", "Use password", "Checking it's you". The check starts when the button is tapped. | The card now says to match the prototype. |
| 2026-12-31 | NH-523 | The lock is asked when the app starts after being closed, and again after 5 minutes away (Iggie's answer on a decision card). Shorter trips, such as the camera or photo picker, do not ask. | Iggie's choice. |
| 2026-12-31 | NH-532 | The app icon is the Naleko mark on its white tile, the design system's `pepla-app-icon.svg`. | Iggie asked for the logo as the app icon; the logo is never redrawn or recoloured. |
| 2026-12-31 | NH-536 | Opening, sign-in and unlock follow the prototype: the three circles, "Welcome", filled fields and the button at the bottom, no product name. | Iggie: the prototype is what was agreed. |
| 2026-12-31 | NH-536 | "Forgot password?" is shown and says "This is coming soon." until NH-538. | In the prototype, but nothing behind it yet. |
| 2026-12-31 | NH-537 | HR signs out on the Me tab, with Auto/Light/Dark there too. HR Home stays as drawn. | Iggie chose this on 31 December. |
| 2026-12-31 | NH-537 | A tab, tile or button with nothing behind it yet says "This is coming soon." | Nothing is made up to fill a screen. |
| 2026-12-31 | NH-537 | The account panel shows the email where the prototype shows the company name. | The sign-in does not give the phone a company name. |
| 2026-12-31 | NH-537 | Not on screen yet because no data is behind them: the progress ring and bank row on Home, the rows on Me, the search and answers on Help, the + on HR Home. | Left out, not faked. Their own cards bring them. |
| 2026-12-31 | NH-537 | The gentle pulse on the main button runs three times and stops. | Movement that never ends is tiring; the prototype repeats it. |
| 2026-12-31 | NH-550 | The camera screen follows the prototype: "Fit all four corners", "Choose a file", four corners, round shutter, no flash. The live picture fills the screen behind the frame. | Prototype is the spec. |
| 2026-12-31 | NH-550 | "Choose a file" first asks "Photo library" or "Files". Files takes PDF, JPG or PNG. | An iPhone keeps photos and files in two places; the web page in the prototype asks the same. |
| 2026-12-31 | NH-550 | Camera refused or broken: the words already used ("The camera is off..." / "The camera could not be opened. Try again.") sit under the frame, "Choose a file" stays, and a broken camera gets "Try again". New: "The file could not be opened. Try again.", "PDF chosen: <name>. It stays on this phone.", "Photo ready. It stays on this phone." | A way forward without the camera. |
| 2026-12-31 | NH-550 | Microphone words: "Naleko People does not record sound." The app never asks for the microphone. | The camera part mentions sound, and Apple wants the words present. |
| 2026-12-31 | NH-540 | The parts live in their own package, `packages/phone_parts`. Screens use only these. | Iggie: a separate design system and parts for the phone app is fine. |
| 2026-12-31 | NH-540 | "See the parts" sits in the temporary "Phone test" block and opens every part, with made-up names. | So each can be looked at on a real phone; it goes when that block goes. |
| 2026-12-31 | NH-540 | Side-by-side buttons, and a label at the end of a row, stand under each other when the phone's text is very large. | They do not fit next to each other then. |
| 2026-12-31 | NH-526 | HR Home lists every waiting document, not only IDs: "ID to check." for an ID, "<type> to check." for the rest. | The route lists all types; the card says documents. |
| 2026-12-31 | NH-526 | "Starts 1 Dec." is left out of the card. | The waiting list carries no start date. |
| 2026-12-31 | NH-526 | The ticks are the server's own comparisons, in the web's words (e.g. "Surname matches the record"), not the prototype's "Name matches the record". | The server does not compare the name. |
| 2026-12-31 | NH-526 | New words: "The ID stays closed until your face or fingerprint is checked.", "This file is a PDF. Open it on the web to see it.", "This document is not there any more.", "You can't open this.", "This build cannot open documents yet.", "The employee reads the reason." | No prototype or web words exist for them. Rule 7a; Iggie can change them. |
| 2026-12-31 | NH-526 | Face or fingerprint is asked every time Check is tapped. A phone with none set up cannot open an ID. | Iggie, 31 December. |
| 2026-12-31 | NH-526 | The document address is `DOCUMENT_API_BASE_URL`. A build without it still starts; only HR's Home says it cannot open documents. | Employees never use it. |
| 2026-12-31 | NH-526 | New words: "This picture could not be shown." HR cannot decide on a PDF or a picture that will not draw. | HR never accepts a document they have not seen. |
| 2026-12-31 | NH-538 | Step 2 of forgot password uses the web's words, because the prototype draws step 1 only. | Prototype has none. |
| 2026-12-31 | NH-538 | The new password is typed once, with an eye button, as on the web. | Web does the same. |
| 2026-12-31 | NH-538 | After the change the person signs in themselves. The session saved on this phone is removed. | As the web; an old session must not come back by Face ID. |
| 2026-12-31 | NH-538 | "Too many attempts" is shown, as on the web. | Hiding it leaves a real person waiting for an email that never comes. |
| 2026-12-31 | NH-538 | New words for the screen reader only: "Show password", "Hide password" on the eye button. | The web's eye has no words to copy. Rule 7a; Iggie can change them. |
| 2027-01-01 | NH-552 | The phone uses the company's colour on buttons even where the web keeps the standard colour (pale colours, ones near our green or red). Words stay readable by the four rules in the design system's phone page. | The phone has no header bar, so following the web would show such a company nothing. The approved prototype puts the colour on buttons. Iggie may want to look at this one. |
| 2027-01-01 | NH-552 | The same company colour in light and dark, as in the prototype. The web lightens it in dark. | Prototype is the spec. |
| 2027-01-01 | NH-552 | Purple until someone is known: the opening, sign-in and forgot password stay Naleko's. | Nobody is known yet. |
| 2027-01-01 | NH-552 | The Home card chip and, in dark, the chosen iPhone tab change slightly for everyone. | They were too faint to read well. |
| 2027-01-01 | NH-543 | Help follows the prototype's words. New: "Open the link" (made from "Open the file"), "Nobody yet", "No answers", "not in HR". Errors use the web's words: "This is required", "This is too long", "This page has changed. Check it and send it again.", "Changes are switched off for now.", "We can't find your record. Ask your HR team." | Screen text on a pure screen card (rule 7a). |
| 2027-01-01 | NH-543 | A suggested pill opens the company's answer; it does not send a question. | Same promise as the search: no need to wait; no accidental question. |
| 2027-01-01 | NH-543 | Phone questions carry no topic, so all of HR reads them; a line above Send says who. | Topics can be added later without a server change. |
| 2027-01-01 | NH-543 | Help is hidden when the company has not opened it (403); a failed check never hides it. It asks again on coming to the front, at most once a minute after a "closed". | The server also answers 403 when it could not read the company card. |
| 2027-01-01 | NH-543 | "Private" and "Something private" wipe the typed words and stop any look-up. Drafts are kept in memory only, never on the phone. | A question can be about health or pay. |
| 2027-01-01 | NH-543 | "Ask for a change" stays "This is coming soon." It is the web's request with proof, a later card (NH-556). | Proof and encrypted numbers do not belong in a chat. |
| 2027-01-01 | NH-543 | For Iggie: the web asks "Is this private, or about someone in HR?" before sending; the phone has only the Private button (as the prototype). Can be added; a small change. | D-543.11. |
| 2027-01-01 | NH-525 | Home under the greeting: the one card, then "n of N required" with "Before your first day" (the required documents sent or accepted), the four tiles, and a "Bank change" row with "With HR" only while a bank change is waiting. | The approved prototype's Home. |
| 2027-01-01 | NH-525 | The Documents panel opens from the ring and the Documents tile. It lists ID, Bank letter, Matric certificate, Other qualifications, each as "With HR", "Accepted", "Add" or "Sent back". A file still being read shows as sent ("With HR"). | The card. |
| 2027-01-01 | NH-525 | "Sent back" shows HR's reason, then "From <name>". HR's reason is shown as written; only a name that is an email address is left out. New words: "Sent back", "From", "Add" (the prototype has "Add"). | The server gives HR's name, never the email; the card says never an email. |
| 2027-01-01 | NH-525 | Only the ID can be sent from the panel today. "Add" on the other three says "This is coming soon." The Ask HR tile says it too. | Their screens are not built (NH-524 covers the ID only). |
| 2027-01-01 | NH-525 | The Bank tile and the Bank change row open the same Bank panel that Me's Bank row opens. The Documents row on Me opens the same Documents panel as Home: it follows a refresh, sends nothing while the company is paused, the ID goes to the camera, and with no answer it says so with Try again. | One panel, one set of rules, wherever it opens. |
| 2027-01-01 | NH-525 | The ID row shows "With HR" once, as the chip. The prototype shows it twice (words and chip). | One say is enough. |
| 2027-01-01 | NH-525 | Pulling Home down, or coming back to the app, asks the server again. | The card. |
| 2027-01-01 | NH-525 | "Accepted" in the panel is green (the design rules' `ok`), not the company colour. | Phone design rules: passed or accepted, with words and an icon. |
| 2027-01-01 | NH-542 | A number is shown only after face or fingerprint, every time, one number per check. No face or fingerprint set up: it stays hidden, and the password is not offered. | Iggie's rule for HR opening an ID (D-542.3). |
| 2027-01-01 | NH-542 | A shown number hides as soon as the app goes out of sight, after 2 minutes, on closing the panel and on sign-out. | D-542.4; the web hides after 2 minutes. |
| 2027-01-01 | NH-542 | Emergency contact can be looked at, not changed, on the phone. Personal email, salary, legal name and date of birth stay on the web. | D-542.1, D-542.2. |
| 2027-01-01 | NH-542 | New words: "The number stays hidden until your face or fingerprint is checked." and the phone's own prompt "Show your number". | No prototype or web words exist for them. Rule 7a; Iggie can change them. |
| 2027-01-01 | NH-542 | The Documents row opens the Documents panel (NH-525), the same one as on Home, with the same rules. It has no second line yet. Corrected by NH-530: the row shows the line the page already reads ("ID needs a new photo", or "1 of 2 required"). | The panel is in main with NH-525. |
| 2027-01-01 | NH-529 |  | Iggie's own choice, 31 December. |
| 2027-01-01 | NH-529 |  | The alert shows on a locked phone, so it cannot carry the reason; "Open the app to see why" needs the camera to say why. |
| 2027-01-01 | NH-529 |  | An iPhone asks only once; the moment explains itself. |
| 2027-01-01 | NH-529 |  | Without it there is no way back once the phone test block is gone. Shows only when the iPhone says plainly denied. |
| 2027-01-01 | NH-529 |  | The alert cards replace the block; the script needed a code copied from it. |
| 2027-01-01 | NH-529 |  | The alert is what brings the person back, and a tap while signed out must work. |
| 2027-01-01 | NH-529 |  | Two checks for one tap would be a fault. |
| 2027-01-01 | NH-529 |  | A phone with no face or fingerprint set up is never stuck. |
| 2027-01-01 | NH-529 |  | Nothing unsent is thrown away. |
| 2027-01-01 | NH-554 | Managers and admins can sign in. Tabs: manager Home, Me, Help (Search comes in step B); admin alone Home, Me; HR with any other role keeps HR's four. | D-554.2, D-554.3. The web's rights, exact group names. |
| 2027-01-01 | NH-554 | A manager, an admin or someone who may approve offers sees a list of what waits for them on Home: feedback owed, candidates waiting for their decision, offers to approve, employees' change requests. An employee with an extra role keeps their own Home first, the list under it. | D-554.5. The web gives these rights. |
| 2027-01-01 | NH-554 | Home never says "Nothing needs you" while anything could not be read. It says "Some things could not be loaded." with Try again. | D-554.6. Phone rule from NH-545. |
| 2027-01-01 | NH-554 | New words: "Waiting for your decision.", the button "Decide" (the web's word) and "Company settings are on the web." under "Nothing needs you" for an admin alone. The buttons say "This is coming soon." until their screens are built. | D-554.9, D-554.10. Rule 7a; Iggie can change them. |
| 2027-01-01 | NH-554 | No "My details", pay, bank or alerts test for a person who is not an employee. | D-554.4. The web has none either. |
| 2027-01-01 | NH-554 | A change of person, company or any right starts the app afresh on Home. A pause alone does not. A call begun before the change is never sent. | D-554.7, D-554.11. |
| 2027-01-01 | NH-554 | The recruitment server's address (`TALENT_FLOW_API_BASE_URL`) is optional and https only. Without it a manager's list says some things could not be loaded. | Same variable NH-545 needs. Owed by Iggie. |
| 2027-01-01 | NH-554 | `AppRole` stays only for the phone alerts (HR's or the employee's), drawn from the rights; nothing else asks it. | Keeps the alert tests as they are. |
| 2027-01-01 | NH-541 | Home's card follows the server's list of what is owed: a sent-back ID first and alone; two or more owed "Upload your documents"; one owed, that document's own words. | Spec section 3. |
| 2027-01-01 | NH-541 | Words taken from the web: "Upload your documents", "Upload bank letter", "Upload a new letter", "Upload matric", "Upload a new certificate", "Upload qualification". A sent-back qualification says "Upload a new certificate". | The web's approved words; the web has none for a sent-back qualification. Rule 7a. |
| 2027-01-01 | NH-541 | Under "You're all set for today": "HR is checking your ID." when the ID is the only required document with HR, "HR is checking your documents." when any other required one is, nothing when all are accepted. | The prototype's words. |
| 2027-01-01 | NH-541 | The row "National ID, With HR" on Home is gone. The row "National ID, Accepted" stays while something else is owed. | The card for what is owed replaces the first; the spec names only that one. |
| 2027-01-01 | NH-541 | The Home card reads again at the tap. If the read fails, the short message says so and nothing opens. | Spec 4.1. |
| 2027-01-01 | NH-541 | Until the run of several documents is built (part 2), "Upload your documents" opens the first owed document alone, and Home asks for the next when the person is back. | The run is the second half of the card. |
| 2027-01-01 | NH-541 | "Add" and a sent-back row in the Documents panel open that document for all four types, in place of "This is coming soon.". | D-541.4. |
| 2027-01-01 | NH-541 | A letter or a certificate gets an upright A4 frame and preview, the camera's highest setting, and a photo of up to 4032 pixels on its longest side (the ID keeps 2000). A JPEG over 5 MB loses quality first, then size. | D-541.5; an ID-card frame gives a letter about 40 dots per inch, the paid read wants 150. |
| 2027-01-01 | NH-541 | The camera's titles are "ID card", "Bank letter", "Matric certificate", and "Other qualifications" (from the panel only). | Spec section 4.2. |
| 2027-01-01 | NH-547 | New words, taken under rule 7(a): "Nobody was added. Add a person on the web." (a "register this person" draft), "Copied", "Batsi is reading your records", "Checking the documents", "Writing the answer". The last three are for step B. | Spec section 6. The rest of the chat's words are the web's (chat.service.ts, chat-dialogs.ts) or the prototype's. |
| 2027-01-01 | NH-547 | Batsi's server address is the optional build value `AGENT_API_BASE_URL` (https only). Without it the Batsi tab says "This is coming soon." and calls nothing. With it, the tab is there only while the company has Ask Batsi on. | Spec 3 and 4.1. The same value NH-546 uses. Owed by Iggie as a repository variable. |
| 2027-01-01 | NH-547 | The answer types in on the phone after the whole masked answer has arrived: 0.06 s a word, at most 6 seconds, a tap shows all, reduce motion shows all at once, a screen reader hears it once. | D-547.1. No change to the server or to number hiding. |
| 2027-01-01 | NH-547 | Stop is not listened to for the first third of a second after Send, so a quick second tap on the same button cannot stop the question it just sent. | Two fast taps on Send must make one call (AC-6). |
| 2027-01-01 | NH-547 | The drawer's foot shows the person's name. The company's name is not there yet: the phone has no read that gives it. | Spec 4.7 asks for both. Comes with NH-545 step B. |
| 2027-01-01 | NH-547 | "Is {name} ready to start on {day}?" has no source yet, so the card does not show. | Spec 4.2: no starter, no such card. Comes with NH-545 step B. |
| 2027-01-01 | NH-547 | "No chats match." shows in the chats drawer when the search finds nothing. | New wording under rule 7(a). |
| 2027-01-01 | NH-547 | The register-draft line "Nobody was added. Add a person on the web." shows only at the onboarding door. The recruitment door keeps its own suggestion text. | Review S-3. |
| 2027-01-01 | NH-541 | A run of several documents: the camera, "Can you read it?" and "Checking your photo" for each, one screen that holds every step so Home never shows between two. The ID is first, in the server's order; the matric certificate last when it is not required, with "Skip". | D-541.1 to D-541.3; spec section 4. |
| 2027-01-01 | NH-541 | Each document is sent in the background as soon as it is confirmed, one at a time, in order. From then on Home, the ring and the panel show it with HR; if it fails for good they ask for it again. | D-541.1. |
| 2027-01-01 | NH-541 | A failed upload is tried once more by itself when the next one goes, or at the end. After one more "no connection" at the end the result shows at once with what is left. "Try again" sends only those that did not go. | Spec 4.3. |
| 2027-01-01 | NH-541 | New words from the prototype: "Skip", "Yes, next", "Sending", "Sent", "HR will check your documents.". The list of what did not go shows the documents' names and the existing "We can't connect right now..." line; a refusal shows the server's own words. No new wording was made up. | Spec section 6, rule 7(a). |
| 2027-01-01 | NH-541 | While the company is paused, a sent-back ID that is not required no longer gets a button on Home. | Review S-3. |
| 2027-01-01 | NH-541 | Signing out between the link and the file stops the file, for a single document as well as for the run. | Review S-4, AC-10. |
| 2027-01-01 | NH-541 | The camera's dark layer reaches the screen's own top and bottom, so no lighter strip shows in the phone's safe gaps. | Review S-5. |
| 2027-01-01 | NH-541 | When a document fails for good and there is no signal, Home goes back to the server's last answer at once and asks for the document again. It no longer keeps showing it with HR until the next read. | Opus review F-1, spec 4.4. |
| 2027-01-01 | NH-541 | When a file got no answer and the list cannot be read either, the file is not sent again blind; it counts as "no connection". | Opus review F-2, spec 4.3. |
| 2027-01-01 | NH-522 | Sign out also ends the sign-in on the server, behind the screen and after the alerts' clean-up. "Use password", a failed check and a session that ran out do not. | Security review F-1. A copied token is worth nothing after Sign out. |
| 2027-01-01 | NH-522 | A new install on an iPhone starts signed out, even when the same app was deleted from it before. Phones that already have the app sign in once more after this update. | Security review F-2. An iPhone keeps the saved sign-in when an app is deleted. |
