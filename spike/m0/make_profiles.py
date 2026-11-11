#!/usr/bin/env python3
"""Generate the M0 spike profiles into ./out.

Each profile tests one thing so they can be installed and removed independently.
Restriction allowlists intersect across profiles, so only 00 carries one.
"""

import plistlib
import secrets
import uuid
from pathlib import Path

OUT = Path(__file__).parent / "out"
ID = "app.stasis.m0"

# Third-party apps installed before lockdown, for in-app browser tests.
TEST_APPS = ["com.google.Gmail", "org.wikimedia.wikipedia"]

PHONE, MESSAGES = "com.apple.mobilephone", "com.apple.MobileSMS"
CLOCK, CAMERA, MAPS = "com.apple.mobiletimer", "com.apple.camera", "com.apple.Maps"
NOTES, WEATHER, CALC = "com.apple.mobilenotes", "com.apple.weather", "com.apple.calculator"
PHOTOS, SAFARI, SETTINGS = "com.apple.mobileslideshow", "com.apple.mobilesafari", "com.apple.Preferences"

KEPT = [PHONE, MESSAGES, CLOCK, CAMERA, MAPS, NOTES, WEATHER, CALC, PHOTOS, SAFARI, SETTINGS, *TEST_APPS]


def payload(ptype, name, **keys):
    return {
        "PayloadType": ptype,
        "PayloadVersion": 1,
        "PayloadIdentifier": f"{ID}.{name.lower().replace(' ', '-')}.{ptype}",
        "PayloadUUID": str(uuid.uuid4()).upper(),
        "PayloadDisplayName": name,
        **keys,
    }


def profile(filename, display, description, payloads, removal_disallowed=False):
    doc = {
        "PayloadType": "Configuration",
        "PayloadVersion": 1,
        "PayloadIdentifier": f"{ID}.{filename}",
        "PayloadUUID": str(uuid.uuid4()).upper(),
        "PayloadDisplayName": display,
        "PayloadDescription": description,
        "PayloadOrganization": "Stasis",
        "PayloadRemovalDisallowed": removal_disallowed,
        "PayloadContent": payloads,
    }
    path = OUT / f"{filename}.mobileconfig"
    path.write_bytes(plistlib.dumps(doc))
    print(f"wrote {path.name}")


def app(bundle_id):
    return {"Type": "Application", "BundleID": bundle_id}


def restrictions(name, **keys):
    return payload("com.apple.applicationaccess", name, **keys)


def main():
    OUT.mkdir(exist_ok=True)

    profile("00-allowlist", "Stasis · M0 Allowlist",
            "Only the kept apps are visible and can launch.",
            [restrictions("Allowlist", allowListedAppBundleIDs=KEPT)])

    profile("01-homescreen", "Stasis · M0 Home Screen",
            "Fixed home screen: two apps in the Dock, the rest on page one.",
            [payload("com.apple.homescreenlayout", "Home Screen",
                     Dock=[app(PHONE), app(MESSAGES)],
                     Pages=[[app(b) for b in (CLOCK, CAMERA, MAPS, NOTES, WEATHER,
                                              CALC, PHOTOS, SAFARI, SETTINGS, *TEST_APPS)]])])

    profile("01b-homescreen-dockonly", "Stasis · M0 Dock Only",
            "Fixed home screen: four apps in the Dock, no pages.",
            [payload("com.apple.homescreenlayout", "Dock Only",
                     Dock=[app(PHONE), app(MESSAGES), app(CAMERA), app(MAPS)],
                     Pages=[])])

    rest = [CLOCK, NOTES, WEATHER, CALC, PHOTOS, SAFARI, SETTINGS, *TEST_APPS]
    profile("01c-homescreen-dock-folder", "Stasis · M0 Dock + Folder",
            "Four apps in the Dock, page one empty, everything else in a folder on page two.",
            [payload("com.apple.homescreenlayout", "Dock Folder",
                     Dock=[app(PHONE), app(MESSAGES), app(CAMERA), app(MAPS)],
                     Pages=[[], [{"Type": "Folder", "DisplayName": "More",
                                  "Pages": [[app(b) for b in rest]]}]])])

    code = "-".join(secrets.token_hex(2).upper() for _ in range(4))
    profile("02-web-lock", "Stasis · M0 Web",
            "Safari off and web limited to a few sites. Removable with the emergency code.",
            [restrictions("Safari Off", allowSafari=False),
             payload("com.apple.webcontent-filter", "Web Filter",
                     FilterType="BuiltIn", AutoFilterEnabled=False,
                     AllowListBookmarks=[
                         {"URL": "https://www.apple.com/", "Title": "Apple"},
                         {"URL": "https://en.wikipedia.org/", "Title": "Wikipedia"},
                     ]),
             payload("com.apple.profileRemovalPassword", "Removal Code", RemovalPassword=code)])
    (OUT / "02-web-lock.code.txt").write_text(code + "\n")
    print(f"  emergency code: {code} (also in out/02-web-lock.code.txt)")

    profile("02b-web-filter-only", "Stasis · M0 Web Filter Only",
            "Safari stays on; web limited to Apple and Wikipedia. Tests the filter by itself.",
            [payload("com.apple.webcontent-filter", "Web Filter",
                     FilterType="BuiltIn", AutoFilterEnabled=False,
                     AllowListBookmarks=[
                         {"URL": "https://www.apple.com/", "Title": "Apple"},
                         {"URL": "https://en.wikipedia.org/", "Title": "Wikipedia"},
                     ])])

    quiet = [{"BundleIdentifier": b, "NotificationsEnabled": True, "BadgesEnabled": False}
             for b in (NOTES, WEATHER, PHOTOS, CALC, MAPS, SETTINGS, *TEST_APPS)]
    profile("03-native", "Stasis · M0 Native Touches",
            "Lock screen footnote, badges off except Phone and Messages, App Clips off.",
            [payload("com.apple.shareddeviceconfiguration", "Lock Screen",
                     LockScreenFootnote="Stasis · present"),
             payload("com.apple.notificationsettings", "Notifications", NotificationSettings=quiet),
             restrictions("Side Doors", allowAppClips=False, allowSpotlightInternetResults=False)])

    profile("04-blocklist", "Stasis · M0 Blocklist",
            "Remove-these mode: hides News, Tips and Stocks. Do not combine with 00.",
            [restrictions("Blocklist", blockedAppBundleIDs=[
                "com.apple.news", "com.apple.tips", "com.apple.stocks"])])

    profile("05-removal-disallowed", "Stasis · M0 Core Lock",
            "Cannot be removed on the phone. Tests the Core profile behavior.",
            [restrictions("Core", allowAppInstallation=False)],
            removal_disallowed=True)


if __name__ == "__main__":
    main()
