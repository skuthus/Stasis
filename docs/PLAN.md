# Stasis plan

Turn your own iPhone (your everyday phone, not a spare) into a dumb phone that stays that way. Setup checks what matters is saved, erases it, links it to the Mac, and starts it **empty** (no restore; decided 2026-11-12): iCloud brings back photos, messages, and contacts, and only the chosen apps get installed.

## Principles

- **A dumb phone is a reward, not a punishment.** Apps are kept or gone. No earned apps, unlock windows, streaks, caps, or usage stats. Copy talks about what you keep and what you get back, never about what's withheld.
- **Self-serve, not a service.** Everything runs on the user's own Mac and phone. No server we operate. Requiring a Mac is accepted.
- **The profile is the floor.** Supervision plus configuration profiles do the real lockdown. Anything an app does on the phone is optional polish on top.
- **Feel native.** Use iOS's own surfaces (lock screen, Settings, home screen) so Stasis feels like part of the phone.

## What gets built

### 1. StasisKit (Swift package)

- **Config model:** the user's choices as a `.stasis` JSON file (kept apps, home screen layout, web level, switches, bundle it started from).
- **Profile generator:** config to `.mobileconfig`. Two profiles:
  - **Stasis · Core** (not removable on-device): app allowlist or blocklist, App Store, App Clips off, notifications, lock screen footnote, Siri/Spotlight web results, other switches.
  - **Stasis · Web** (removable only with the emergency code): Safari on/off, web content filter.
  - Plus a **setup profile** (App Store still open) used during installation.
- **App catalog:** curated built-in app bundle IDs; App Store search via the iTunes Search API (name, icon, bundle ID); per-app sign-in domain groups (Google, Microsoft, Apple, Okta, ...).
- **Bundles:** curated starting configs shipped as JSON.
- **Device control:** thin wrapper over Configurator's `cfgutil`.
- Unit tests against known-good profiles.

### 2. `stasis` CLI

`stasis build my.stasis`, `stasis apply`, and so on. Lets us dogfood on a real phone before any UI. Stays useful for power users and debugging.

### 3. Stasis for Mac (the product)

- **Preflight:** Configurator and Automation Tools installed, phone connected and trusted, erase warning. Find My: either turn it off just before the erase, or be ready to unlock on the phone with its passcode or Apple ID when Prepare pauses at Activation Lock. **Find My stays on afterwards**: the setup checklist includes signing in and confirming Find My is on.
- **Bundles:** pick a starting point, then edit freely.
- **Picker:** built-in apps as toggles, App Store search. Kept or gone.
- **Home screen arranger:** drag-and-drop grid and Dock, with a live preview using real icons. Every kept app must be placed (iOS appends unplaced apps to the end). Dock-only option = empty page one + a folder on page two. Widgets in the Today View can't be cleared by profile (only `allowLockScreenTodayView` exists, for the lock screen), so the lock screen popup tells the user to remove unwanted ones by hand. **Not locked** (decided 2026-11-12): the arrangement is sent with `cfgutil set-icon-layout` as a starting point, and the phone stays free to rearrange, add widgets and tint icons. The Mac sends it again only when the arrangement changes there.
- **Web section:** level picker and emergency access setting (below).
- **Personal touches:** device name, lock screen footnote, supervising organization name, optional wallpaper from a Stasis set. Wallpaper is never locked; the user can always change it on the phone.
- **Setup wizard:** supervise (skipping Setup Assistant panes), install setup profile, install-apps checklist, guided steps, lock. Locking should feel like a small ceremony, not a progress bar.
- **Printed card:** emergency access code, kept apps, setup date.
- **Return visits:** edit and re-lock; detect a removed Web profile and re-lock with a new code; Release restores the full phone.
- **Supervision identity:** Stasis generates it and owns it (Keychain), passing it to `cfgutil` as DER cert + PKCS#1 DER key. Supervising is `cfgutil activate` then `cfgutil prepare --supervised --skip-all`, no Configurator GUI (proven in M1). Default `--forbid-pairing`: profile removal needs no identity, only a trusted pairing. Backup prompted hard: losing it means only a full erase can change the phone.
- **Leftovers screen:** honestly explain the dead ends iOS won't let us remove (share sheet Mail/Books, Today View widgets), with a guided step to clear Today View.
- Distributed as a Developer ID signed, notarized DMG (Mac App Store is out: sandboxed apps can't run `cfgutil`).

### 4. Stasis for iPhone (optional, undefined)

Nothing in v1 depends on it. Maybe a minimal front end later.

### 5. Docs and site

Requirements (Mac, your iPhone, cable, Configurator, room for a backup), setup walkthrough, FAQ, recovery (lost Mac or identity means a recovery-mode erase; Activation Lock).

## Bundles

| Bundle | Mode | Contents |
|---|---|---|
| **Most Minimal** | Keep only | Phone, Messages, Clock. Web off, no lock screen widgets. |
| **Essentials** | Keep only | Most Minimal + Maps, Camera, Photos, Calendar, Notes, Weather, Music, Calculator, Wallet, Find My. |
| **Productivity** | Keep only | Essentials + Mail, Reminders, Files, Allowed sites web. Room for picks like Todoist or Envy. |
| **No Social Media** | Remove these | Blocks major social apps and their websites; App Store locked. |

- **Keep only** uses the app allowlist. **Remove these** uses the app blocklist plus the web filter, and locks the App Store so new apps can't slip in.
- Bundles set apps, web level, and switches. Updated with app releases, never fetched from a server.
- Later: stackable add-on packs (Travel, Audio).

## Web

| Level | Safari | Web filter |
|---|---|---|
| **Off** | Off | Allowlist of only the sign-in domains kept apps need |
| **Allowed sites** | On | Allowlist of the user's sites + sign-in domains |
| **Filtered** | On | Blocklist (social, adult, user's own) |
| **Open** | On | Adult filter only, or none |

- Always: App Clips off; Shortcuts and third-party browsers out unless explicitly added.
- The built-in web filter (not the Safari switch) is what covers in-app browsers.
- Optional **network filter:** user's own NextDNS or Cloudflare config, installed as managed encrypted DNS that can't be turned off. Covers native app traffic the web filter misses.
- Allowed sites can appear on the home screen as full-screen Web Clips with custom icons.
- Later, maybe: on-device NEFilter content filter.

### Emergency access

| Setting | How | Re-lock |
|---|---|---|
| **None** | Back at the Mac | Mac |
| **Emergency card** (default for Off and Allowed sites) | Remove Stasis · Web in Settings with the code printed on the card | Mac re-locks and generates a new code |

Emergency SOS and emergency calls always work regardless; the setup screen says so.

## Native touches

**Set by profile or Configurator:** lock screen footnote, supervising organization name, well-named profiles with plain descriptions, skipped Setup Assistant panes, Stasis wallpapers, device name, no badges except Phone and Messages, Dock-only layout, Web Clips.

**Guided steps (iOS doesn't allow profiles to set these):** tinted gray icons, triple-click grayscale shortcut, simple lock screen clock with no widgets, optional Stasis Focus.

**Left out on purpose:** usage stats, streaks, "time saved" counters.

## Milestones

| | Milestone | Done when |
|---|---|---|
| **M0** | Spike on a test iPhone ✅ (2026-11-10, iOS 27.2.1; see `spike/m0/FINDINGS.md`) | We know what handwritten profiles really do on current iOS |
| **M1** | StasisKit + CLI ✅ (2026-11-12; see `spike/m1/NOTES.md`) | `stasis apply` locks the phone from a JSON file |
| **M2** | Mac app MVP ✅ (2026-11-12; app in `Sources/StasisMac`, build with `Scripts/build-app.sh`) | Pick, arrange, supervise, lock without the terminal |
| **M3** | Polish ✅ (2026-11-12; user guide in `docs/GUIDE.md`) | Bundles, personal touches, card, edit/re-lock, release, identity backup, docs, guided welcome / setup / stopping for non-technical users |
| **M4** | Companion app (maybe) | Decided either way; built only if a clear reason appears. First candidate: a free text-list launcher widget; the spike shows direct launches for Apple apps and for apps with universal links, a black-screen bounce for the rest (Stasis Launcher, its own private repo: [skuthus/Stasis-Launcher](https://github.com/skuthus/Stasis-Launcher)) |
| **M5** | Public release (always last) | Notarized DMG, site |

## M0 checklist

**Apps**
- [x] Allowlist hides apps everywhere: home screen, App Library, Spotlight, Siri suggestions. Share sheets leak Mail, Books, Accessibility Reader (dead ends); placed widgets linger as dead tiles
- [x] Blocklist does the same, and also removes the hidden apps' widgets (share sheets not checked)
- [ ] What can't be removed (Settings, Phone, Control Center, lock screen Camera, widgets)
- [x] Fixed home screen layout honored exactly, icons can't be moved or deleted; apps left off the layout are appended by bundle ID
- [x] Dock-only layout leaves pages truly empty, using `Pages: [[], [folder]]` (an empty `Pages` array doesn't)

**Device control**
- [x] `cfgutil` installs profiles silently on a supervised phone, given the supervision identity (`-C`/`-K`)
- [x] `cfgutil` can supervise without the Configurator GUI: `activate`, then `prepare --supervised` (M1)
- [ ] Phone-side experience after erase, including the supervised notice
- [ ] Skipping Setup Assistant panes

**Web**
- [ ] Web filter covers WKWebView, SFSafariViewController, ASWebAuthenticationSession. SFSafariViewController: yes. Sign-in sessions: exempt, but Google's can't browse elsewhere. WKWebView: not isolated yet
- [ ] Tapping a link in Messages with Safari off (no SIM to test; links in Notes do nothing)
- [ ] Allowlist mode and subresources (images, scripts from other domains)
- [ ] Full-screen Web Clips with Safari off (App Store "Get" clips need Safari allowed to apps.apple.com)
- [x] Removal password works on a supervised phone's restrictions profile
- [x] Removing Stasis · Web restores Safari immediately, no restart
- [x] Safari in Core allowlist + Safari off in Web profile: "off" wins cleanly

**Native touches**
- [x] Lock screen footnote
- [x] ~~Wallpaper via Configurator~~ Dropped: wallpaper stays the user's to change, never restricted
- [x] Badges removed via notification settings, Settings included (third-party apps unproven)
- [ ] Tinted icons (now the user's to set, since the layout isn't locked)

## Open questions

- **iOS 27 deprecated `allowListedAppBundleIDs` and `blockedAppBundleIDs`** in favor of the declarative "App settings" configuration, which is delivered by an MDM server. They still work today. When Apple removes them, the options are: a tiny MDM that runs locally on the user's Mac only during setup, if declarations can be delivered that way; or whatever Configurator gains by then. Watch every iOS beta.
- Siri restriction (`allowAssistant`) was deprecated in 26.4 and moved to declarative configurations; same concern.

- EU alternative browser engines and the built-in web filter.
- Sign-in domain groups may be unnecessary: Google sign-in windows skip the web filter but can't browse elsewhere. Recheck with Microsoft and banking apps before building the groups.
- Remaining M0 gaps: App Clips, WKWebView with a blocked domain, widget gallery, tinted icons, third-party badges.
- Region availability of App Store apps in bundles.
