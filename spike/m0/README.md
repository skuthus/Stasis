# M0 spike

Handwritten test profiles to learn what supervision really does on iOS 27 before building StasisKit. Results go in `FINDINGS.md`.

## iOS 27 note

`allowListedAppBundleIDs` and `blockedAppBundleIDs` are **deprecated in iOS 27.0** (Apple's device-management schema) in favor of the declarative "App settings" configuration, which needs an MDM server. Deprecated keys still work. M0 must confirm they do, and the plan needs a long-term answer for when Apple removes them.

## Before you start

1. On the spare iPhone: Settings → your name → Sign Out (turns off Find My, avoids Activation Lock after the erase).
2. On the Mac: Apple Configurator → Apple Configurator menu → **Install Automation Tools…** (puts `cfgutil` in `/usr/local/bin`, asks for your admin password).
3. Generate profiles: `python3 spike/m0/make_profiles.py` (writes `spike/m0/out/`, prints the emergency code).

## Steps

1. **Supervise.** In Configurator, select the phone → Prepare → Manual configuration → Supervise devices. Organization name: `Stasis`. Skip as many Setup Assistant panes as it allows. This erases the phone.
2. **Set up the phone** and note what the supervised notice looks like. Sign in to Apple ID, install Gmail from the App Store.
3. **Install profiles one at a time** and check each against the checklist in `docs/PLAN.md`:
   ```
   cfgutil install-profile spike/m0/out/00-allowlist.mobileconfig
   ```
   Remove with `cfgutil remove-profile <identifier>` (identifiers start with `app.stasis.m0.`). `cfgutil list` shows connected devices.
4. Order: 00 → 01 → 03 → 02 (web) → 05. Then remove 00 and try 04 alone. Try 01b instead of 01 for the Dock-only check.
5. Wallpaper: try Configurator's Actions → Modify → Wallpaper.

## What each profile tests

| Profile | Tests |
|---|---|
| 00-allowlist | Allowlist hides apps everywhere (home, App Library, Spotlight, Siri, share sheets); what can't be hidden |
| 01-homescreen | Fixed layout honored; where apps not in the layout go |
| 01b-homescreen-dockonly | Pages truly empty |
| 02-web-lock | Safari off, allowlist filter, in-app browsers (Gmail links), Messages links, emergency code removal restores Safari instantly |
| 03-native | Lock screen footnote, badges off, App Clips off, Spotlight web results off |
| 04-blocklist | Blocked apps hidden everywhere |
| 05-removal-disallowed | No Remove button on the phone; `cfgutil` can still remove it |
