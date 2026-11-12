# Stasis

Turn your iPhone into a dumb phone that can't be talked out of it.

Stasis is a self-serve kit, not a hosted service. Everything runs on your Mac:

- **Stasis for Mac**: pick the apps you keep (or start from a bundle), set how much web is reachable, arrange where icons start, and lock the phone over USB.
- **Configurator profiles** underneath: an app allowlist or blocklist, web limits, a locked App Store, and profiles that can't be removed on the phone. Emergency web access comes from a code on a printed card.

Read the [guide](docs/GUIDE.md) to set up a phone. The plan and test findings are in [docs/PLAN.md](docs/PLAN.md).

Status: M3. The Mac app sets up, locks, and changes a real iPhone end to end.

## Build

Needs Xcode 16 or later and Apple Configurator's Automation Tools (`cfgutil`).

```
swift build
swift test
Scripts/build-app.sh            # dist/Stasis.app (Developer ID signed when available)
.build/debug/stasis --help      # the command-line tool
```
