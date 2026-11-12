# Stasis

Turn a spare iPhone into a dumb phone that can't be talked out of it.

Stasis is a self-serve kit, not a hosted service:

- **Mac picker app**: choose the apps you keep, arrange the home screen, pick the lockdown switches.
- **Configurator profiles**: generated from your picks, installed on a supervised iPhone over USB. App allowlist, a starting home screen you can rearrange, no App Store, profile can't be removed on-device.
- **Companion iPhone app** (optional): minimal front end plus "earned" apps unlocked on a schedule via Screen Time.

Status: M1. StasisKit and the `stasis` command-line tool work on a real phone. See `docs/PLAN.md`.

## Try it

Needs Apple Configurator with its Automation Tools (`cfgutil`), a supervised iPhone, and the Stasis supervision identity in `~/.stasis/`.

```
swift build
.build/debug/stasis bundles                        # starter bundles
.build/debug/stasis init --bundle essentials my.stasis
.build/debug/stasis build my.stasis                # write profiles only
.build/debug/stasis apply my.stasis                # lock the connected iPhone
.build/debug/stasis status
.build/debug/stasis release                        # remove every Stasis profile
swift test
```
