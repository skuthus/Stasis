# Stasis Pre-Release Hardware Checklist

Checks that require a physical iPhone (or a second Mac) before tagging a public release.

## 1. Supervision & `--forbid-pairing` on a Second Mac
- [ ] Supervise the test iPhone from Mac A with **Only connect to this Mac** enabled.
- [ ] Plug the iPhone into Mac B (without the Stasis key) and run:
  ```bash
  cfgutil get name
  cfgutil remove-profile app.stasis.core
  ```
- [ ] Confirm Mac B is refused (`Pairing is prohibited`) and cannot remove `Stasis · Core` or `Stasis · Web`.
- [ ] Plug back into Mac A and confirm Stasis recognizes the phone and can apply changes without re-pairing prompts.

## 2. Supervision Key Backup & Apple Configurator Interop
- [ ] Export the key via **File › Back Up Stasis Key…** (`Stasis Key.p12`).
- [ ] Open **Apple Configurator › Settings › Organizations**, import `Stasis Key.p12` with the backup password, and confirm it imports without error.
- [ ] On Mac B (or a fresh user account on Mac A), use **File › Restore Stasis Key…** with `Stasis Key.p12`, plug in the phone, and confirm Stasis adopts the phone and applies a change without erasing.

## 3. Third-Party Sign-Ins with Web = Off
- [ ] Lock the phone with **Web = Off** and 2–3 real third-party apps (e.g., Google, Microsoft, a banking app).
- [ ] Sign in to each app and verify whether `ASWebAuthenticationSession` / OAuth flows complete cleanly and cannot escape to open browsing.
- [ ] If any common provider breaks with Web = Off, document the required sign-in domain(s) in [docs/GUIDE.md](GUIDE.md).

## 4. Erase, Activation Lock, and Setup Assistant Screens
- [ ] Leave **Find My iPhone** on, erase the phone via Settings (keeping eSIM if present), and run **Set Up iPhone…** through `Link iPhone`.
- [ ] Confirm what Activation Lock prompt appears during `activate` / `prepare` and that SetupFlow's copy matches the real screen.
- [ ] Walk through the remaining Setup Assistant screens (`Wi-Fi`, `Face ID / Passcode`, `Apple Account`, `iMessage`) and verify no essential screen was accidentally skipped.

## 5. Emergency Card Re-Lock & Release DMG
- [ ] On the locked phone, remove `Stasis · Web` using the printed card code; plug back into the Mac and confirm `DeviceBar` reports *"web unlocked with emergency code"* and **Apply Changes** re-locks it with a new code.
- [ ] Build and notarize the release DMG:
  ```bash
  NOTARY_PROFILE=stasis-notary Scripts/release.sh 0.3.0
  ```
- [ ] Copy the DMG to a clean macOS user account (or download from GitHub), drag `Stasis.app` to `/Applications`, launch it, and verify Gatekeeper opens it cleanly with the Stasis icon and `.stasis` file association working.
