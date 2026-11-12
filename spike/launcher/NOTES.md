# Launcher spike (2026-11-12)

Question: can a free Stasis companion app offer a text-list Home Screen widget, like Dumb Phone (dp), that opens your apps directly?

Tested on the Stasis test iPhone (iPhone 16e, iOS 27.2.1, supervised, Keep only these). The app logs every event to its own and the widget's Documents; `Scripts/results.sh` pulls both over the cable and merges them. `Scripts/install.sh` builds and installs it.

## How a widget can open an app

| Method | Apple apps (Music, Maps, Calendar) | Other apps (Todoist, 1Password) |
|---|---|---|
| A. `Link` to the app's scheme | Goes to our app with the URL, never to the target | Same |
| B. `Button(intent:)` returning `OpenURLIntent(url)` | **Opens directly**, our app never runs | **Nothing happens** (the intent runs, iOS ignores the URL) |
| C. `Link` to our scheme, our app calls `open(url)` | Opens, after our app shows for ~0.2 s | **Opens**, same flash |
| D. B with a **universal link** the app claims (https) | n/a | **Opens directly**, our app never runs |

So: B with the app's scheme for Apple apps, D for apps that claim a web address, and C (the bounce) only for the rest. Tap to target is about 0.5 s with C, warm or cold. This beats dp, whose reviews say widget taps "go to the dumb phone app then open it".

D worked for Todoist (`https://app.todoist.com/app/today`), Claude (`https://claude.ai/new`), HEY Email (`https://app.hey.com/`), HEY Calendar (`https://app.hey.com/calendar/`), Teams (`https://teams.microsoft.com/l/chat/0/0`), 1Password (`https://1password.com/open/i/`), and X (`https://x.com/subscription`), all with Stasis's web set to Allowed sites. The URL must match a path in the app's `apple-app-site-association` (`/.well-known/apple-app-site-association` on its domain); some apps only claim narrow paths, so the app opens on a specific screen. Outlook claims none, so it needs C.

Finding a universal link could be automatic: the iTunes lookup gives the app's website (`sellerUrl`); fetch the AASA there and on likely subdomains (`app.`, `www.`), find the entry for the bundle ID, and build a URL from a wildcard path. A curated table covers the rest.

The bounce, done well (C): the app shows a plain black screen whenever it isn't opened on purpose, from a black launch screen (`UILaunchScreen` › `UIColorName`) and a black cover dropped on going to the background (so the snapshot iOS animates from is black), lifted only when the app turns active without a bounce URL. It then reads as a transition, the trick dp uses. "Way more seamless", though still a detour.

## Which apps have a working scheme

Opened: Music `music://`, Maps `maps://`, Notes `mobilenotes://`, Calendar `calshow://`, Weather `weather://`, Photos `photos-redirect://`, Messages `sms:`, Settings `App-prefs:`, Wallet `shoebox://`, Find My `findmy://`, Files `shareddocuments://`, Shortcuts `shortcuts://`, FaceTime `facetime://`, Health `x-apple-health://`, Stocks `stocks://`, Todoist `todoist://`, Outlook `ms-outlook://`, Teams `msteams://`, 1Password `onepassword://`, X `twitter://`, Claude `claude://`, HEY Email `hey://`, HEY Calendar `hey-calendar://`, Microsoft Authenticator `msauth://`. `App-prefs:PASSWORDS` opens something (Passwords or Settings, unconfirmed).

No working scheme found: Phone (`mobilephone`, `mobilephone-favorites`, `mobilephone-recents`, `vmshow`), Clock (`clock-alarm`, `clock-worldclock`, `clock-timer`, `clock-stopwatch`), Contacts (`contacts`, and `contact`, which it declares), Calculator, Voice Memos, Compass, Camera, Grok.

Apps Stasis hides can't be opened at all (Reminders, Podcasts have real schemes but aren't kept). Good: a launcher is no back door.

The schemes Apple's apps declare can be read from the simulator runtime (`RuntimeRoot/Applications/*.app/Info.plist`, CFBundleURLTypes), but several bundles there are stubs. A third-party app's scheme isn't readable from the Mac or the phone, so the launcher needs a curated table of schemes per bundle ID, like dp's.

## Design consequences

- Phone, Camera, and Clock have no scheme, and they're the apps that most need one tap. Keep them as real icons in the Dock (Camera and Clock are also on the lock screen and in Control Center); the list covers everything else. Shortcuts' Open App is a fallback for apps with no scheme, where Shortcuts is kept.
- `devicectl device info apps --include-all-apps` lists every app on the phone, Apple's included, with names. Stasis on the Mac knows the kept list and its order, so it can hand the launcher its list instead of the person rebuilding it.

## Installing on a Stasis phone

- `allowAppInstallation=false` (the App Store lock) also blocks developer installs: "Installation on this device is prohibited by ManagedConfiguration". A companion app goes on only while installs are open, the same window as App Store apps.
- In Keep only these mode the app must be on the kept list, or it's hidden.
- Erasing the phone turns Developer Mode off; developer builds need it back on (Settings › Privacy & Security › Developer Mode).
- Signing used the App Store Connect API key (`-authenticationKeyPath`), since Xcode's saved Apple Account login had expired. Creating an App Group failed with that key ("Authentication failed"), so the logs live in each process's own container instead.
