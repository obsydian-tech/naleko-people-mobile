# HR checks a waiting ID (NH-526)

HR Home lists documents waiting for HR's decision ("N things need you", the first as a big card, the rest as rows). Check opens a panel: name, document type, the picture, what Batsi compared, "Ask for a new one" and "Accept document".

## How it behaves

- Before the file opens, the phone asks for face or fingerprint (every time Check is tapped). If that fails the ID stays closed and no document route is called.
- The file is fetched on the 15 minute link, held in memory only and never written to the phone. The panel is covered while the app is not in use, so the app switcher keeps no picture. Signing out closes the panel.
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
| A PDF is not in the prototype | "This file is a PDF. Open it on the web to see it." | The phone has no PDF viewer yet. |

Not proven yet: HR opening a real phone upload on the test system, face or fingerprint on a real iPhone, the app switcher on a real iPhone, Android compile (GitHub check).
