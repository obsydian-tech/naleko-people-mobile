# Side-by-side check before a build goes to testers

No build goes to testers on its own until someone who did not build it has put real pictures of
the app next to the agreed prototype and written down every difference.

Prototype: https://claude.ai/artifact/6Nxt81RZeEd5LBBSfVuw6k (the prototype is the spec; see `docs/PHONE-DECISIONS.md` for the differences chosen on purpose).

## Who
A reviewer who is not the builder of the changes in this build.

## Steps
1. Find the **app files fingerprint** of `main`: run `python3 -c "import sys; sys.path.insert(0,'tool'); import build_gate; print(build_gate.content_hash())"` in the repository, or read it on the front page of the newest `TestFlight` run ("No upload: the side-by-side check for app files ... is not written down").
2. Take real pictures of the build: a screenshot from an iPhone (or the iPhone simulator) and from an Android phone (or emulator). Use the same screen size as the prototype for each screen, or scale the prototype to match.
3. For every screen in the prototype that this build has, put the prototype picture and the build picture side by side. Do this for iPhone and for Android.
4. Write the report in `docs/builds/<fingerprint>.md`: the fingerprint, the date, the reviewer's name, and one line for every difference (screen, what the prototype shows, what the build shows, on purpose or a fault). No difference may be left out because it looks small.
5. If there is no fault left (every difference is on purpose and written in `docs/PHONE-DECISIONS.md`), add one line to `docs/builds/CHECKED.txt` (a line counts only when its report file exists): `<fingerprint> <date> <reviewer> docs/builds/<fingerprint>.md`.
6. If there are faults, do not add the line. The build does not go out on its own. Raise the faults on the card.

## What the machine does
- The daily upload at 05:00 (South Africa) sends a build only when the app files changed, no upload started in the last 20 hours, and the fingerprint is in `CHECKED.txt`.
- A person pressing Run workflow on `TestFlight` is never stopped, so a hand-started build can reach the tester group without the check. The run says when the check is missing; the person starting it takes that on.
- Any change to `lib/`, `packages/`, `ios/`, `android/`, `assets/`, the package files or `.github/workflows/testflight.yml` changes the fingerprint, so a checked build must be checked again.

## Crashes and feedback
The nightly run (`Nightly check`, 04:00) counts new TestFlight crash reports and feedback from the last day. A new crash report makes the run red. It never copies a tester's words onto the page, because this repository is public. Read the words in App Store Connect, TestFlight.
