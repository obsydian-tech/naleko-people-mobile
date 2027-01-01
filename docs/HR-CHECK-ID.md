# HR checks a waiting ID (NH-526)

HR Home lists documents waiting for HR's decision ("N things need you", the first as a big card, the rest as rows). Check opens a panel: name, document type, the picture or the PDF pages, what Batsi compared, "Ask for a new one" and "Accept document".

## How it behaves

- Check opens the file at once. It asks for no face or fingerprint of its own (NH-566, Iggie 1 January: "they keep asking for Face ID all of these, its unnecessary"). The phone still asks when the app is opened from closed and after 5 minutes or more away (docs/SIGN-IN.md), and that is the only ask. This replaces the 31 December answer "always before HR opens an ID". A tapped alert for an ID asks nothing more either (docs/ALERTS.md). The employee's own new-photo alert and the Me tab's "Show" are not changed.
- Accept and Ask for a new one only appear once the picture has really been drawn. A picture that will not draw ("This picture could not be shown.") or a PDF that will not ("This PDF could not be shown.") gets its line and no decision buttons. A PDF needs every page drawn first.
- A comparison that could not be made (not read, nothing on the record) gets a neutral mark, not a cross, as on the web.
- A decision pressed again after a lost answer keeps its request number.
- HR Home reloads when the app comes back to the front.
- The file is fetched on the 15 minute link, held in memory only, never written to the phone, and let go of when the panel closes or on sign-out.
- A PDF is drawn inside the app (iPhone: Apple's PDFKit in `ios/Runner/PdfPreview.swift`, in memory; Dart asks for one page picture at a time, a PDF of more than 20 pages, or over 20 MB, is refused with "This PDF could not be shown." and never cut short). The panel shows the pages as pictures under each other, in a box that scrolls. There is no Download, Save, Share or Open in, no selectable text, and the phone's own PDF viewer is never used. Swift holds the opened document only until the panel closes (or a newer PDF opens), then lets go of it. Each opened document has a number that every page and close request carries, so a late close for an old PDF cannot touch the next one. A page counts as drawn only when its picture really decodes. Stamps, signatures and filled-in form boxes (annotations) are drawn on the page; not yet seen on a real iPhone. A password protected, broken or empty PDF, or a page that will not draw, says "This PDF could not be shown." Android and the web build cannot draw a PDF yet and keep "This file is a PDF. Open it on the web to see it."
- What the app cannot prevent: a screenshot, a screen recording, or a photo of the screen with another phone. iOS lets an app notice a screenshot only after it is taken, not stop it, and the same goes for Android without a blocking flag. HR must be told that what is on the screen can still be copied that way. The copy that matters most, a saved file or a shared one, is what this removes. The panel is covered while the app is not in use, so the app switcher keeps no picture. Signing out closes the panel.
- Accept asks "Accept this document?" / "This cannot be undone." first.
- "Ask for a new one" cannot be sent until one of Too dark, Cut off, Wrong document is picked; the API refuses an empty reason before any call. The employee reads that reason.
- 409 (already decided, or Batsi is still reading) shows the server's own words and the card stays.
- Only a `hr_staff` login gets these screens; the server also refuses everyone else.
- Document routes use a second address: build variable `DOCUMENT_API_BASE_URL` (repository variable of the same name for CI and TestFlight). Without it the HR Home says "This build cannot open documents yet."

## Differences from the prototype (side-by-side: docs/screens/nh-526-side-by-side.png)

| Prototype | App | Why |
|---|---|---|
| "ID to check. Starts 1 Dec." | "ID to check." | The waiting list has no start date. |
| Two ticks, "Name matches the record", "ID number matches the record" | One line per comparison the server sends, in the web's words | The server compares surname and last four digits; it does not compare the name. |
| "+" top right | none | Logged under NH-537: nothing behind it yet. |
| Other kinds of work in the list (HR desk, offers, Batsi) | documents only | The card covers documents only. |
| A drawn card as the picture | the real photo | Real data. |
| Bank confirmation etc. | listed too, "Bank confirmation to check." | Same route; the card says "documents". |
| A PDF is not in the prototype | The pages drawn in the panel like the ID photo (iPhone). Android and the web build still say "This file is a PDF. Open it on the web to see it." | NH-566: HR looks, nothing is saved. |
| Cancel on "Accept this document?" closes the panel | goes back to the document | Safer: HR keeps the picture and the other choice. |
| Side-by-side compared in the iPhone look | the picture is the iPhone look, with Roboto standing in for the phone's own font | Test machine has no iPhone font. |

Not proven yet: a real PDF on a real iPhone (the Swift part has only been compiled by the GitHub check, and the phone has not drawn a page), HR opening a real phone upload on the test system, the app switcher on a real iPhone, Android compile (GitHub check).
