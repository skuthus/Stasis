#!/bin/bash
# Builds Stasis.app from the Swift package into dist/.
# Usage: Scripts/build-app.sh [--universal]
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

ARCHS=(--arch arm64)
[[ "${1:-}" == "--universal" ]] && ARCHS=(--arch arm64 --arch x86_64)

echo "==> Building"
swift build -c release "${ARCHS[@]}" --product StasisMac
BIN="$(swift build -c release "${ARCHS[@]}" --product StasisMac --show-bin-path)"

# Assembled outside ~/Documents: iCloud Desktop & Documents sync re-tags bundles
# mid-signing (same reason as Envy's build script).
WORK="$(mktemp -d)"
APP="$WORK/Stasis.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/StasisMac" "$APP/Contents/MacOS/Stasis"
cp -R "$BIN/Stasis_StasisKit.bundle" "$APP/Contents/Resources/"

VERSION="$(git describe --tags --always 2>/dev/null || echo dev)"
cat > "$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>Stasis</string>
    <key>CFBundleDisplayName</key><string>Stasis</string>
    <key>CFBundleIdentifier</key><string>app.stasis.mac</string>
    <key>CFBundleExecutable</key><string>Stasis</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>0.2</string>
    <key>CFBundleVersion</key><string>$VERSION</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
EOF

IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null | grep -o '"Developer ID Application:[^"]*"' | head -1 | tr -d '"' || true)"
if [[ -n "$IDENTITY" ]]; then
    echo "==> Signing with $IDENTITY"
    codesign --force --deep --options runtime --timestamp --sign "$IDENTITY" "$APP"
else
    echo "==> Ad-hoc signing (no Developer ID found)"
    codesign --force --deep --sign - "$APP"
fi

mkdir -p "$ROOT/dist"
rm -rf "$ROOT/dist/Stasis.app"
ditto "$APP" "$ROOT/dist/Stasis.app"
rm -rf "$WORK"
echo "==> dist/Stasis.app"
