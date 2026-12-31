"""Sends one test alert through Apple's live alert service. Prints no key and no code."""

import json
import os
import re
import subprocess
import sys
import tempfile
import time

from check_apple_setup import BUNDLE_ID, b64, raw_signature

NAMES = ("APPLE_TEAM_ID", "APNS_KEY_ID", "APNS_KEY_P8")
ALERT = {"aps": {"alert": {"title": "Naleko People", "body": "This is a test alert."}, "sound": "default"}}


def token(team_id, key_id, key):
    header = {"alg": "ES256", "kid": key_id}
    claims = {"iss": team_id, "iat": int(time.time())}
    signing = f"{b64(json.dumps(header).encode())}.{b64(json.dumps(claims).encode())}"
    with tempfile.NamedTemporaryFile("w") as handle:
        handle.write(key.strip() + "\n")
        handle.flush()
        signed = subprocess.run(
            ["openssl", "dgst", "-sha256", "-sign", handle.name],
            input=signing.encode(),
            capture_output=True,
        )
    if signed.returncode != 0:
        sys.exit("FAIL: APNS_KEY_P8 is not a readable key.")
    return f"{signing}.{b64(raw_signature(signed.stdout))}"


def main():
    missing = [name for name in NAMES if not os.environ.get(name, "").strip()]
    if missing:
        sys.exit("FAIL: missing repository secrets: " + ", ".join(missing))
    with open(os.environ["GITHUB_EVENT_PATH"]) as event:
        code = json.load(event)["inputs"]["code"].strip()
    if not re.fullmatch(r"[0-9a-fA-F]{64,200}", code):
        sys.exit("FAIL: that is not an alert code. Copy it again from the app.")

    jwt = token(os.environ["APPLE_TEAM_ID"].strip(), os.environ["APNS_KEY_ID"].strip(), os.environ["APNS_KEY_P8"])
    answer = subprocess.run(
        [
            "curl", "--silent", "--show-error", "--http2", "--max-time", "60",
            "--header", "@-",
            "--header", f"apns-topic: {BUNDLE_ID}",
            "--header", "apns-push-type: alert",
            "--header", "apns-priority: 10",
            "--data", json.dumps(ALERT),
            "--write-out", "\n%{http_code}",
            f"https://api.push.apple.com/3/device/{code}",
        ],
        input=f"authorization: bearer {jwt}\n",
        text=True,
        capture_output=True,
    )
    if answer.returncode != 0:
        sys.exit(f"FAIL: could not reach Apple (curl {answer.returncode}).")
    body, status = answer.stdout.rsplit("\n", 1)
    if status != "200":
        sys.exit(f"FAIL: Apple answered {status} {body}")
    print("PASS: Apple accepted the alert.")


if __name__ == "__main__":
    main()
