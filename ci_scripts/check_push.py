#!/usr/bin/env python3
"""Fails when Witly Dev is built without the permission for push, or without the address of its push gateway.

    check_push.py <Info.plist> <entitlements>     a file with each, in any property list format
    check_push.py --archive <.xcarchive>          what was really signed, on a Mac

Without either of them no notification ever arrives, and nothing in the app says so.
"""

import pathlib
import plistlib
import subprocess
import sys

GATEWAY = "https://push.dev.agchat.uk"


def problems(info: dict, entitlements: dict, is_archive: bool = False) -> list[str]:
    found = []
    gateway = info.get("WitlyPushGateway")
    if gateway != GATEWAY:
        found.append(f"WitlyPushGateway in Info.plist is {gateway!r}, not {GATEWAY!r}. It comes from WITLY_PUSH_GATEWAY "
                     "in Components/Variants/WitlyDev/witly-dev.yml.")
    # Xcode turns "development" into "production" when it signs for TestFlight, which is after the archive is made.
    environment = entitlements.get("aps-environment")
    if environment not in ("development", "production"):
        where = "what was signed" if is_archive else "the entitlements"
        found.append(f"aps-environment in {where} is {environment!r}. It comes from Components/Variants/WitlyDev/witly-dev.yml, "
                     "and the App ID needs Push Notifications.")
    return found


def read(path: str) -> dict:
    return plistlib.loads(pathlib.Path(path).read_bytes())


def main(arguments: list[str]) -> int:
    if len(arguments) != 2:
        print(__doc__)
        return 2
    if arguments[0] == "--archive":
        apps = list(pathlib.Path(arguments[1], "Products/Applications").glob("*.app"))
        if len(apps) != 1:
            print(f"error: one app expected in the archive, found {len(apps)}.")
            return 1
        info = read(str(apps[0] / "Info.plist"))
        result = subprocess.run(["codesign", "--display", "--entitlements", "-", "--xml", str(apps[0])], capture_output=True)
        if result.returncode != 0:
            # Then the build has only checked what the project asks for.
            print("warning: Push: the archive isn't signed, so its permissions can't be checked.")
            found = problems(info, {"aps-environment": "production"})
        else:
            found = problems(info, plistlib.loads(result.stdout) if result.stdout else {}, is_archive=True)
    else:
        found = problems(read(arguments[0]), read(arguments[1]))
    for problem in found:
        # Xcode shows a line that starts like this as an error of the build.
        print(f"error: Push: {problem}")
    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
