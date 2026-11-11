# M0 findings

Device: iPhone 16e (iPhone17,5), iOS 27.2.1. Apple Configurator 2.21, cfgutil 2.21. Started 2026-11-10.

## Summary

**Verdict: the Configurator approach works on iOS 27.2.1.** Every core mechanism Stasis needs does what we hoped, including the two deprecated app-list keys.

**Works**
- Supervision through Configurator's Prepare; silent `cfgutil` installs and removals once it has the supervision identity.
- App allowlist hides apps from the home screen, App Library, Spotlight, and Siri. Blocklist hides them too, widgets included.
- Fixed home screen locks icons in place. A true Dock-only look works with an empty page one and a folder on page two.
- Built-in web filter covers Safari and the in-app Safari sheet. Safari can be turned off entirely.
- Emergency access: removing the Web profile with its password reopens the web instantly.
- Core profile can't be removed on the phone; the Mac still can.
- Lock screen footnote, badges off (Settings too), wallpaper stays changeable by the user.

**Leaks (dead ends, not escapes)**
- Share sheet keeps Mail (opens Add Account), Books (does nothing), Accessibility Reader.
- Today View keeps widgets of allowlist-hidden apps as dead tiles. The blocklist removes them.
- App Store search lists blocked apps; they won't open.
- Sign-in windows (Google in Gmail) skip the web filter, but offer no way to browse elsewhere.

**Not tested yet**
- App Clips off, WKWebView with a blocked domain, widget gallery contents, tinted icons, Messages links, third-party badge suppression, which Setup Assistant panes really get skipped.
- Whether `cfgutil prepare` with a Stasis-generated identity can replace the Configurator GUI step.

## Setup

- **Find My on at Prepare time triggers Activation Lock** after the erase: Prepare pauses at "The device may be activation locked" until the user unlocks on the phone (old passcode or Apple ID), then Try Again works. Turning Find My off first avoids the pause. Either way, Find My should be back on after setup; hiding the Find My app with the allowlist should not turn the service off (expected, not yet verified).
- Prepare with Manual Configuration + Supervise works on iOS 27.2.1. Phone reports `isSupervised: yes`, `organizationName: Stasis`.
- A fresh pairing needs the user to tap **Trust** on the phone; until then cfgutil returns "The user has not yet responded to the pairing request."
- Configurator installs its own `com.apple.configurator.usbrestrictedmode` profile during Prepare.

## Supervision identity

- **cfgutil does not install profiles silently by itself.** Without the identity it fails with "User interaction on the device is required to install this profile" (code 625).
- It must be passed `-C <cert.der> -K <key.der>`. Configurator's "Export Supervision Identity" gives a `.p12` with no password, encrypted with legacy RC2-40, so OpenSSL 3 needs `-legacy`.
- **The key must be traditional (PKCS#1) RSA DER.** PKCS#8 DER fails with "couldn't create supervision identity: (null)".
- Working conversion:
  ```
  openssl pkcs12 -legacy -in Stasis.p12 -passin pass: -nokeys -clcerts | openssl x509 -outform DER -out identity.cert.der
  openssl pkcs12 -legacy -in Stasis.p12 -passin pass: -nocerts -nodes | openssl pkey -traditional -outform DER -out identity.key.der
  ```
- The identity is a 2048-bit RSA cert, `CN=Apple Configurator: Stasis (<uuid>)`, valid 20 years.
- **Product implication:** Stasis for Mac should own the identity (generate or import it, store in the Keychain) and pass it to cfgutil. Worth testing whether `cfgutil prepare` with our own generated identity can replace the Configurator GUI step entirely.

## Profiles

### 00-allowlist
- Installs silently with the identity. **Deprecated `allowListedAppBundleIDs` still works on iOS 27.2.1**: `get-icon-layout` lists only kept apps, and the Utilities folder now holds only Calculator.
- [x] Home screen shows only kept apps
- [x] App Library shows nothing extra
- [x] Spotlight: News, App Store, Music don't appear
- [x] Siri suggestions only suggest kept apps
- [ ] **Leak: share sheet** still offers Mail, Books, Accessibility Reader (plus AirDrop, Notes, Gmail, which are fine). Share extensions of hidden apps survive the allowlist. To check: do they actually work when tapped?
- [ ] **Leak: Today View** (swipe left from page one) still shows the News widget. Widgets already placed for hidden apps stay. To check: does the widget gallery offer hidden apps' widgets? Does tapping the widget open News?
- Tapping the leaks: **Mail** jumps to the Add Account flow (system mail compose with no account), **Books** does nothing, **News widget** does nothing. So they're dead ends, not escapes, but they look broken. The product should hide them where possible and explain them in setup ("leftovers iOS won't let us remove").
- Mail's Add Account could be blocked with an account-modification restriction; test side effects before using it.
- Possible mitigations: guided step to clear Today View during setup; AirDrop/Mail restrictions where they exist; test whether `allowLockScreenTodayView` or the home screen layout payload affects it.

### 01-homescreen
- [x] Installs silently; `get-icon-layout` and the phone both show exactly the layout set (Dock: Phone, Messages; page one in order). The empty Utilities folder disappears.
- [ ] Can icons be moved or deleted?

### 03-native
- [x] **Lock screen footnote works**: "Stasis · present" shows at the bottom of the lock screen.
- [ ] Badges off for Gmail, on for Phone and Messages
- [ ] App Clips off

### 02-web-lock
- Installed silently alongside 00/01/03.
- [ ] Safari icon gone
- [ ] Gmail in-app browser: allowed site vs other site
- [ ] Link in Messages
- [ ] Emergency code removes the profile from Settings; Safari back without restart
- [x] **Safari icon gone** with `allowSafari: false`.
- [ ] **Gmail sign-in loads accounts.google.com** in its in-app browser despite the allowlist filter (only apple.com and wikipedia.org allowed). Either sign-in sessions are exempt, or the built-in filter isn't active. Next: 02b (filter only, Safari on) to see if the filter works in Safari at all; Wikipedia app for WKWebView and SFSafariViewController.
- Messages link test not possible: no SIM, iMessage not enabled. Using a link in Notes instead.
- Links in Notes with Safari off: **nothing happens** (no error, no prompt).
- **Apps not in the fixed layout get appended after it**, alphabetically by bundle ID, filling page one and onto new pages (seen after removing 00 with 01 still installed). So the layout payload alone doesn't hide anything; it needs the allowlist.
- `cfgutil remove-profile` needs the identity flags too. In zsh, pass `-C`/`-K` literally (a `$ID` string var isn't word-split).

### 02b-web-filter-only (Safari on)
- [x] **Built-in filter works in Safari on iOS 27.2.1**: Wikipedia loads, nytimes.com blocked.
- [x] **Filter covers SFSafariViewController**: an outside link in the Wikipedia app opens in the Safari sheet with "website not allowed".
- [ ] **Sign-in sessions are not filtered**: Gmail's Google sign-in page loads with Safari on or off. Likely ASWebAuthenticationSession is exempt. To check: can you navigate from it to other sites (Help, Privacy, Terms)?
- WKWebView not isolated: Wikipedia's own pages are on the allowlist, so they don't prove anything either way.
- Gmail's Google sign-in page has no Help/Privacy/Terms links, so no obvious way to wander off from it. **Sign-in windows are a sign-in exception, not a practical escape** (at least for Google). Good: Stasis may not need sign-in domain groups for the Off and Allowed sites levels. Recheck with other providers (Microsoft, banks).

### Emergency access
- [x] **Removing Stasis · Web in Settings with the removal password works on a supervised phone**, and websites open normally right away, no restart.

### 01b-homescreen-dockonly
- **An empty `Pages` array doesn't leave pages empty**: every allowed app not in the Dock gets appended to page one (sorted by bundle ID). A true Dock-only look means the allowlist must contain only the Dock apps, or the rest go in a folder on a later page (to test). Stasis's arranger must show this honestly.
- Confirmed visually: 4 Dock apps, all other allowed apps on page one above them.
- [x] **Icons can't be moved or deleted** while the layout profile is installed.

### 05-removal-disallowed
- [x] **No Remove button** in Settings for a `PayloadRemovalDisallowed` profile on a supervised phone.

### Badges (03-native)
- Only Settings, Phone, and Messages show badges. Settings wasn't in the badges-off list; its badge is probably a setup nag, so Stasis should turn Settings badges off too (testing). Gmail isn't signed in, so third-party badge suppression is still unproven.
- [x] **The supervising Mac can still remove it** with `cfgutil remove-profile` + identity.

### 01c-homescreen-dock-folder
- [x] **True Dock-only look works**: `Pages: [[], [folder]]` gives an empty page one (just the Dock) and a "More" folder on page two holding everything else. iOS does not collapse the empty page. This is how Stasis should build the Dock-only layout.
- [x] **Settings badge off** once Settings is in the badges-off list.

### 04-blocklist
- [x] **Deprecated `blockedAppBundleIDs` still works on iOS 27.2.1**: News, Tips, Stocks gone from home screen, App Library, Spotlight.
- [x] The News widget disappears from Today View under the blocklist (it lingered as a dead tile under the allowlist).
- [x] App Store still lists blocked apps in search, but they won't open. "Remove these" mode must also lock the App Store (as planned) or the listings will look broken.

### Wallpaper
- [x] Not restricted by any profile. The user can change it on the phone with the fixed layout installed. Configurator wallpaper setting skipped (optional feature).
