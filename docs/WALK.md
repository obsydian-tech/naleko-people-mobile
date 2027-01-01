# Walking the journeys on a computer (NH-530)

`tool/stand_in_server.py` answers the phone's requests with made-up data and keeps a little state.
The look-at-it start file takes it as an address, so the real app (sign-in, Home, panels, HR's ID check)
runs against it over HTTP in Chrome:

    python3 tool/stand_in_server.py 8013
    flutter build web --no-web-resources-cdn -t lib/dev/gallery.dart -o /tmp/gal
    # serve /tmp/gal, open index.html?show=app&role=employee|hr&api=http://localhost:8013
    # start Chrome with certificate errors ignored (signed links must be https)

What this walk cannot prove, and only a real iPhone or the dev system can:
the camera, choosing a photo or file, Face ID, alerts, the paid document read, HR's real data,
company colour from the server, Ask Batsi (needs its own address), Android.
Pictures: `docs/screens/nh-530-side-by-side-*.png` (left prototype, right app).
