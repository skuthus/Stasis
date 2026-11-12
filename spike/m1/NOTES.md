# M1 notes

iPhone 16e, iOS 27.2.1, cfgutil 2.21. Started 2026-11-12.

## Supervising without Configurator's GUI

Works end to end with a Stasis-generated identity:

```
# identity: self-signed RSA 2048, SHA-256, 20 years,
# keyUsage=critical,digitalSignature,keyEncipherment
# extendedKeyUsage=critical,codeSigning   (mirrors Configurator's)
# key exported as traditional PKCS#1 DER

cfgutil -C old.cert.der -K old.key.der erase          # only if already supervised
cfgutil activate                                       # quick; Prepare silently stalled without this
cfgutil -C stasis.cert.der -K stasis.key.der prepare \
  --supervised --name Stasis --host-cert stasis.cert.der \
  --skip-all --language en --locale en_US
```

- Running `prepare` straight after `erase` sat silently for several minutes with the phone `Unactivated`. Running `activate` first (about 10 seconds), then `prepare`, finished in seconds. Stasis should always activate explicitly before preparing.
- No Activation Lock pause this time, even though the phone had been signed in to an Apple ID. (Possibly because the erase came from the supervising host. Unverified.)
- After this, the phone trusts only the new identity for installs: the old Configurator identity gets "this device requires a supervision identity".

## Removal doesn't check the identity

- `cfgutil remove-profile` works **with no identity at all**, from any Mac the phone has paired with.
- That includes a `PayloadRemovalDisallowed` profile (Core Lock).
- So on-device protection is real, but any trusted computer can undo everything. The lever is pairing: `prepare --forbid-pairing` lets the phone pair only with the supervising host.
- **Stasis default: forbid pairing with other computers.** The user's own Stasis Mac can always undo things, which is intended. Trade-off to explain: no Finder backups or syncing with other Macs.
- To test: does `--forbid-pairing` block a second Mac, and does this Mac's existing pairing survive?

## StasisKit + CLI

- `cfgutil get` exits non-zero even on success; the wrapper trusts the JSON output instead of the exit status.
- `stasis apply spike/m1/dev.stasis` (Essentials + footnote + web off with Wikipedia + emergency access) installed Stasis · Core and Stasis · Web in one go. The phone's `get-icon-layout` matched the CLI's printed home screen exactly, Settings included and Safari left off.
- Profile identifiers are stable (`app.stasis.core`, `app.stasis.web`), so applying again replaces them; any other `app.stasis.*` profile (old M0 ones, or Web after switching to the open level) gets removed.
- Confirmed on the phone: the home screen matches, and the emergency code from `stasis apply` removes Stasis · Web on the phone.

## M2 setup-flow test (2026-11-12)

- **The identity StasisKit generates (swift-certificates) supervises a phone.** Created by the Mac app at 09:07, used by `prepare` at 09:16.
- **`prepare --forbid-pairing` refuses this Mac too until it pairs with the identity.** Plain queries fail with "Pairing is prohibited by a policy on the device." `cfgutil -C <cert> -K <key> pair` does the supervised pairing; after that, plain queries work from this Mac again. Without the identity, pairing stays refused, so other computers really are locked out.
- Stasis now pairs right after `prepare`, and the app re-pairs automatically whenever a query reports pairing prohibited.
- **Web Clip payload type is `com.apple.webClip.managed`**, not `com.apple.webClip`. With the wrong type, iOS installs the profile and silently ignores the payload: no icon anywhere, even with nothing else restricting the phone. Lost a few test rounds ruling out the allowlist, the fixed layout, and Safari being off before checking Apple's schema. Lesson: check payload types against apple/device-management first.
- Link style: `https://apps.apple.com/app/id…` opens the App Store directly from a Web Clip; `itms-apps://` doesn't.

## Home screen without the lock (2026-11-12)

- Removing the `com.apple.homescreenlayout` payload makes iOS go back to its own saved arrangement, not the one the payload set.
- `cfgutil -C -K set-icon-layout <file.json>` arranges the home screen with no profile: the file is the `get-icon-layout` format (Dock, then pages; a folder is `[name, apps...]`). It took the exact arrangement, and kept an empty page one for the Dock-only look (iOS split the folder into pages of 9).
- So Stasis sends the arrangement once and leaves it the user's. Core no longer carries a layout payload.
- Confirmed by hand on the phone: icons move freely, and with `allowAppRemoval: false` there's no Delete App (Remove from Home Screen stays).

## Identity backup and recognition (M3, 2026-11-12)

- Backups are password-protected PKCS#12 made with macOS's `/usr/bin/openssl` (LibreSSL 3.3.6; password passed through the environment). Round trip restores the identity byte for byte, and OpenSSL 3 reads the file with `-legacy`, like Configurator's own exports. Importing it into Apple Configurator itself is untested.
- cfgutil exposes no supervisor fingerprint (`organizationMagic` reads as missing). To tell whether an identity supervises a phone, Stasis installs and removes a profile that changes nothing (`allowAppClips: false`, already set by Core). The supervisor succeeds; any other identity gets "requires a supervision identity". A profile with no payloads is rejected as invalid, so it needs one.
- The app runs that check once per supervised "Stasis" phone it doesn't already know, so a restored backup (or a lost Supervised.json) picks the phone up without an erase.
