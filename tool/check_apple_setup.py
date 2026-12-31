"""Checks the four TestFlight secrets against Apple. Prints pass or fail, never a value."""

import base64
import json
import os
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request

BUNDLE_ID = "com.naleko.peopleMobile"
NAMES = ("APPLE_TEAM_ID", "ASC_KEY_ID", "ASC_ISSUER_ID", "ASC_KEY_P8")


def b64(data):
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


def raw_signature(der):
    """Turns openssl's DER signature into the 64 bytes a JWT needs."""
    pos = 2 if der[1] < 0x80 else 2 + (der[1] & 0x7F)
    out = b""
    for _ in range(2):
        length = der[pos + 1]
        number = der[pos + 2 : pos + 2 + length]
        out += number.lstrip(b"\0").rjust(32, b"\0")
        pos += 2 + length
    return out


def token(key_id, issuer_id, key):
    now = int(time.time())
    header = {"alg": "ES256", "kid": key_id, "typ": "JWT"}
    claims = {"iss": issuer_id, "iat": now, "exp": now + 600, "aud": "appstoreconnect-v1"}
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
        sys.exit("FAIL: ASC_KEY_P8 is not a readable key. Paste the whole .p8 file.")
    return f"{signing}.{b64(raw_signature(signed.stdout))}"


def get(jwt, path, **query):
    url = f"https://api.appstoreconnect.apple.com{path}?{urllib.parse.urlencode(query)}"
    request = urllib.request.Request(url, headers={"Authorization": f"Bearer {jwt}"})
    try:
        with urllib.request.urlopen(request, timeout=60) as response:
            return json.load(response)["data"]
    except urllib.error.HTTPError as error:
        if error.code == 401:
            sys.exit("FAIL: Apple refused the key. Check ASC_KEY_ID, ASC_ISSUER_ID and ASC_KEY_P8.")
        sys.exit(f"FAIL: Apple answered {error.code} for {path}.")


def main():
    missing = [name for name in NAMES if not os.environ.get(name, "").strip()]
    if missing:
        sys.exit("FAIL: missing repository secrets: " + ", ".join(missing))
    print("PASS: all four secrets are there.")

    jwt = token(
        os.environ["ASC_KEY_ID"].strip(),
        os.environ["ASC_ISSUER_ID"].strip(),
        os.environ["ASC_KEY_P8"],
    )

    ids = [
        item
        for item in get(jwt, "/v1/bundleIds", **{"filter[identifier]": BUNDLE_ID})
        if item["attributes"]["identifier"] == BUNDLE_ID
    ]
    print("PASS: Apple accepted the key.")
    if not ids:
        sys.exit(f"FAIL: the app ID {BUNDLE_ID} is not registered.")
    print("PASS: the app ID is registered.")

    if ids[0]["attributes"].get("seedId") != os.environ["APPLE_TEAM_ID"].strip():
        print("WARNING: APPLE_TEAM_ID differs from the app ID's prefix. Check it.")

    if not get(jwt, "/v1/apps", **{"filter[bundleId]": BUNDLE_ID}):
        sys.exit("FAIL: there is no app with this ID in App Store Connect.")
    print("PASS: the app exists in App Store Connect.")


if __name__ == "__main__":
    main()
