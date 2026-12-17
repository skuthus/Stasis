#!/bin/bash
# Builds a universal Stasis.app, packages it into a DMG, signs, and notarizes it.
# Usage:
#   NOTARY_PROFILE=stasis-notary Scripts/release.sh 0.3.0
#   Scripts/release.sh 0.3.0 --skip-notarize
#
# One-time setup for notarytool:
#   xcrun notarytool store-credentials stasis-notary \
#     --apple-id "you@example.com" --team-id "TEAMID" --password "app-specific-password"
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

VERSION="${1:-}"
if [[ -z "$VERSION" || "$VERSION" == --* ]]; then
    echo "Usage: Scripts/release.sh <version> [--skip-notarize]" >&2
    exit 1
fi
shift

SKIP_NOTARIZE=0
while [[ $# -gt 0 ]]; do
    case "$1" in
        --skip-notarize) SKIP_NOTARIZE=1; shift ;;
        *) echo "Unknown option: $1" >&2; exit 1 ;;
    esac
done

echo "==> Running tests"
swift test

echo "==> Building universal Stasis.app ($VERSION)"
"$ROOT/Scripts/build-app.sh" --universal --version "$VERSION"

echo "==> Verifying app signature"
codesign --verify --strict --verbose=2 "$ROOT/dist/Stasis.app"

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
ditto "$ROOT/dist/Stasis.app" "$STAGE/Stasis.app"
ln -s /Applications "$STAGE/Applications"

DMG="$ROOT/dist/Stasis-$VERSION.dmg"
rm -f "$DMG"
echo "==> Creating $DMG"
hdiutil create -volname "Stasis" -srcfolder "$STAGE" -ov -format UDZO "$DMG"

IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null | grep -o '"Developer ID Application:[^"]*"' | head -1 | tr -d '"' || true)"
if [[ -n "$IDENTITY" ]]; then
    echo "==> Signing DMG with $IDENTITY"
    codesign --force --timestamp --sign "$IDENTITY" "$DMG"
else
    echo "Warning: no Developer ID Application certificate found; DMG is unsigned." >&2
fi

if [[ "$SKIP_NOTARIZE" -eq 1 ]]; then
    echo "==> Skipping notarization (--skip-notarize)"
elif [[ -n "${NOTARY_PROFILE:-}" ]]; then
    echo "==> Submitting to Apple notarization (profile: $NOTARY_PROFILE)"
    xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait
    echo "==> Stapling notarization ticket"
    xcrun stapler staple "$DMG"
    xcrun stapler validate "$DMG"
else
    echo "==> NOTARY_PROFILE not set; skipping notarization."
    echo "    To notarize: NOTARY_PROFILE=<profile> Scripts/release.sh $VERSION"
fi

echo "==> Ready: $DMG"
shasum -a 256 "$DMG"
