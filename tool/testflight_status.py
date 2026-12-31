"""Says what Apple did with the last builds and who can get them. Read only; prints no tester."""

import os

from check_apple_setup import BUNDLE_ID, get, token


def main():
    jwt = token(
        os.environ["ASC_KEY_ID"].strip(),
        os.environ["ASC_ISSUER_ID"].strip(),
        os.environ["ASC_KEY_P8"],
    )
    app = next(
        item["id"]
        for item in get(jwt, "/v1/apps", **{"filter[bundleId]": BUNDLE_ID})
        if item["attributes"]["bundleId"] == BUNDLE_ID
    )

    builds = get(jwt, "/v1/builds", **{"filter[app]": app, "sort": "-uploadedDate", "limit": 3})
    for build in builds:
        a = build["attributes"]
        beta = get(jwt, f"/v1/builds/{build['id']}/buildBetaDetail")["attributes"]
        print(
            f"Build {a['version']}: uploaded {a['uploadedDate']}, processing {a['processingState']}, "
            f"expired {a['expired']}, internal testing {beta['internalBuildState']}, "
            f"encryption answer {a.get('usesNonExemptEncryption')}"
        )

    numbers = {build["id"]: build["attributes"]["version"] for build in builds}
    for group in get(jwt, f"/v1/apps/{app}/betaGroups"):
        a = group["attributes"]
        testers = get(jwt, f"/v1/betaGroups/{group['id']}/relationships/betaTesters", limit=200)
        linked = get(jwt, f"/v1/betaGroups/{group['id']}/relationships/builds", limit=200)
        has = sorted(numbers[b["id"]] for b in linked if b["id"] in numbers)
        print(
            f"Group {a['name']}: internal {a['isInternalGroup']}, gets every build "
            f"{a.get('hasAccessToAllBuilds')}, testers {len(testers)}, has builds {has}"
        )


if __name__ == "__main__":
    main()
