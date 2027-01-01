# New ID photo (NH-524)

Numbered so the reviewer can tick each line. The screens follow the approved prototype: [side by side](screens/nh-524-side-by-side.png), drawn by the tests with made-up data.

1. Home shows "New ID photo needed", HR's reason if the last one was sent back, when it is due (South African days, the web's words) and "Take photo".
2. "Before you upload" comes only if the notice is not yet accepted: the server's intro and points, the full notice in a panel over the form, the tick, "Accept and continue" (off until ticked). Saved with `POST /v1/me/consent`; a changed notice (409) is shown again, unticked.
3. The app's own camera (NH-550). "Choose a file" gives a photo from the library or a PDF, JPG or PNG from Files.
4. "Can you read it?": "Yes, send it" or "Retake". A PDF shows its name instead.
5. "Checking your photo": the photo is turned upright, shrunk to 2000 pixels, saved as JPEG with no place or camera details, and ticked for "Light enough" then "Sharp". A check that did not run shows no tick. A dark photo shows "Too dark"; a failed check says "Move to better light and try again." and nothing is sent. Closing the camera after "Retake" goes Home.
6. A PDF up to 10 MB is sent as it is, with no ticks.
7. Sending uses `POST /v1/me/documents/upload-url` (the document's own type: `NATIONAL_ID`, `BANK_CONFIRMATION`, `MATRIC_CERTIFICATE` or `TERTIARY_QUALIFICATION`), then `PUT` to the signed link. The sign-in token never goes to storage. It ends with "With HR." and "Done".
8. Camera refused: the camera screen says where to turn it on, and a file can still be chosen. No connection: the file stays on screen (in memory only) and "Try again" asks for a new link.
9. Nothing is saved to the gallery, and the phone's temporary copies (pictures and PDFs) are deleted. The camera and check screens are covered as soon as the app is not in use, and Android keeps no picture of the app in the recent apps list (before Android 13 this also stops screenshots).
10. A sent ID counts as With HR at once. Home says "You're all set for today" only when nothing required is owed; the row "National ID, With HR" is gone (NH-541), the card for what is owed says the rest.
11. Tests use a made-up server, camera and files. Nothing calls the test system or the paid document read.

## Any one document (NH-541)
The same journey, with the same screens, now runs for the bank letter, the matric certificate and other qualifications, from the Home card or the Documents panel. The server's type, the file name (`national-id`, `bank-letter`, `matric-certificate`, `qualification`, in `fileNameFor`) and the camera title come from the document.

A letter or a certificate is an upright page, not a card:
- the camera frame and the photo preview are upright A4 (`letterShape`, 1 to 1.414);
- the camera opens at its highest setting (`Viewfinder.start(highest: true)`);
- the photo keeps up to 4032 pixels on its longest side (the ID keeps 2000) and stays under 5 MB: quality comes down first, then size;
- a photo from the library is still cut to 3000 pixels before the check;
- the page's picture on the preview and checking screens is never taller than the room the words, ticks and buttons leave (`FlowPicture`), so none of them is pushed off a small phone;
- the camera darkens everything outside the frame and outlines the corners, so its words can be read over a white page.

## Differences from the prototype

| Screen | Difference | Why |
|---|---|---|
| Home | No "1 of 2 required" ring or "Bank change" row | Not part of this card. |
| Before you upload | A Back button and the notice's intro line | A way out; the person accepts the server's words. |
| Can you read it? | A PDF shows its name, without the question | A PDF cannot be previewed. |
| Checking | "Checking your photo", two ticks, "With HR." | The card. Only checks that ran are ticked; "All four corners in view" waits for NH-551. |

## Not proven here
- The dots per inch for a letter (about 186) and a certificate (about 160) are worked out from the code, not measured on a phone. The dark and blur limits were set on cards; fine print may fail "Sharp" on a real phone. Prove once on an iPhone with made-up papers (NH-541 AC-13).
- HR seeing a photo or PDF sent from a real phone on the web. Use a test login: a person's upload runs the paid document read on dev.
- The camera on a real iPhone (NH-550).
- The dark and blur limits on real camera photos. They were set on made-up pictures.
- That no copy stays behind on a real iPhone or Android phone, and that the app switcher shows the cover (check with NH-550).
12. The same screens serve a run of several documents (NH-541 part 2, see HOME-DOCUMENTS.md): the line of bars shows "1 of 3" to a screen reader, the button says "Yes, next" (the last says "Yes, send it"), a good photo goes on by itself after the ticks, Back on "Can you read it?" is the camera for the same document, and nothing is sent from the screen: each document goes in the background from the flow's queue. Signing out between the link and the file stops the file, for one document as well.
