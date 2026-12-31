# New ID photo (NH-524)

Numbered so the reviewer can tick each line.

1. An employee's Home shows the one thing needed: the privacy notice first, then the ID.
2. The notice is shown as the server sends it (`GET /v1/me`). Acceptance needs the tick, and is saved with `POST /v1/me/consent`. A changed notice (409) is shown again, unticked. Nothing about documents is asked before acceptance.
3. The photo is turned upright, shrunk to 2000 pixels on the long side and saved as JPEG with no place or camera details.
4. A too dark or blurred photo is refused on the phone and nothing is sent. The phone does not judge the document.
5. Sending uses the web's route: `POST /v1/me/documents/upload-url` (NATIONAL_ID only), then `PUT` to the signed link. The sign-in token never goes to storage.
6. Camera refused: the words say where to turn it on, and a photo can be chosen instead.
7. No connection: the photo stays on screen (in memory only) and "Try again" asks for a new link.
8. The app never saves a new photo to the gallery, and deletes the copies the phone writes to its temporary folders, after each pick and when the employee's Home next opens.
9. A sent ID shows as With HR at once, as on the web, and stays so until the server lists it (it does that once the reading starts).
10. Tests use a made-up server, camera and picture. Nothing calls the test system or the paid document read.

## Not proven here
- HR seeing a photo sent from a real phone on the web. Use a test login: a person's upload runs the paid document read on dev.
- The dark and blur limits on real camera photos. They were set on made-up pictures.
- That no copy stays behind on a real iPhone or Android phone. Some Android camera apps keep their own copy in the gallery, which the app cannot remove.
