# Stasis

Turn your iPhone into a dumb phone that can't be talked out of it.

Stasis is a self-serve kit, not a hosted service. Everything runs on your Mac:

- **Stasis for Mac**: pick the apps you keep (or start from a bundle), set how much web is reachable, arrange where icons start, and lock the phone over USB.
- **Configurator profiles** underneath: an app allowlist or blocklist, web limits, a locked App Store, and profiles that can't be removed on the phone. Emergency web access comes from a code on a printed card.

## Download

Download the latest universal macOS DMG from [GitHub Releases](https://github.com/skuthus/Stasis/releases/latest), drag **Stasis.app** into **Applications**, and open it.

**Requirements:**
- A Mac running macOS 14 (Sonoma) or later
- [Apple Configurator](https://apps.apple.com/app/id1037126344) (free from the Mac App Store) with Automation Tools installed (**Apple Configurator › Install Automation Tools…**)
- Your iPhone and its USB cable

Read the [setup guide](docs/GUIDE.md) and the [data & backup guide](docs/BACKUP.md) before erasing your phone. The plan and test findings are in [docs/PLAN.md](docs/PLAN.md).

## Updating

Quit Stasis, then drag the new **Stasis.app** into **Applications** and choose **Replace**. Use the same Mac and the same macOS user account. **You don't need to erase or set up your iPhone again:** its link to this Mac lives in `~/.stasis`, and your setup in `~/Library/Application Support/Stasis`, both outside the app. Don't delete those folders.

## Build from source

Needs Xcode 16 or later and Apple Configurator's Automation Tools (`cfgutil`).

```bash
swift build
swift test
Scripts/build-app.sh            # dist/Stasis.app (Developer ID signed when available)
.build/debug/stasis --help      # the command-line tool
```

To build a universal, notarized DMG:

```bash
NOTARY_PROFILE=<keychain-profile> Scripts/release.sh 0.3.0
```

## License

[MIT](LICENSE)
