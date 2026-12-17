#!/bin/bash
# Builds Stasis.app from the Swift package into dist/.
# Usage: Scripts/build-app.sh [--universal] [--version 0.3.0]
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

ARCHS=(--arch arm64)
SHORT_VERSION="0.2"
while [[ $# -gt 0 ]]; do
    case "$1" in
        --universal) ARCHS=(--arch arm64 --arch x86_64); shift ;;
        --version) SHORT_VERSION="$2"; shift 2 ;;
        *) echo "Unknown option: $1" >&2; exit 1 ;;
    esac
done

if [[ ! -f "$ROOT/Assets/AppIcon.icns" ]]; then
    echo "==> Generating app icon"
    swift "$ROOT/Scripts/make-icon.swift"
fi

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
cp "$ROOT/Assets/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"

VERSION="$(git describe --tags --always 2>/dev/null || echo dev)"
YEAR="$(date +%Y)"
cat > "$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>Stasis</string>
    <key>CFBundleDisplayName</key><string>Stasis</string>
    <key>CFBundleIdentifier</key><string>app.stasis.mac</string>
    <key>CFBundleExecutable</key><string>Stasis</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$SHORT_VERSION</string>
    <key>CFBundleVersion</key><string>$VERSION</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSHumanReadableCopyright</key><string>Copyright © $YEAR Stasis</string>
    <key>CFBundleDocumentTypes</key>
    <array>
        <dict>
            <key>CFBundleTypeName</key><string>Stasis Setup</string>
            <key>CFBundleTypeRole</key><string>Editor</string>
            <key>LSHandlerRank</key><string>Owner</string>
            <key>LSItemContentTypes</key>
            <array>
                <string>app.stasis.config</string>
            </array>
        </dict>
    </array>
    <key>UTExportedTypeDeclarations</key>
    <array>
        <dict>
            <key>UTTypeIdentifier</key><string>app.stasis.config</string>
            <key>UTTypeDescription</key><string>Stasis Setup</string>
            <key>UTTypeConformsTo</key>
            <array>
                <string>public.json</string>
            </array>
            <key>UTTypeTagSpecification</key>
            <dict>
                <key>public.filename-extension</key>
                <array>
                    <string>stasis</string>
                </array>
            </dict>
        </dict>
    </array>
</dict>
</plist>
EOF

IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null | grep -o '"Developer ID Application:[^"]*"' | head -1 | tr -d '"' || true)"
if [[ -n "$IDENTITY" ]]; then
    echo "==> Signing with $IDENTITY"
    codesign --force --options runtime --timestamp --sign "$IDENTITY" "$APP"
else
    echo "==> Ad-hoc signing (no Developer ID found)"
    codesign --force --sign - "$APP"
fi

mkdir -p "$ROOT/dist"
rm -rf "$ROOT/dist/Stasis.app"
ditto "$APP" "$ROOT/dist/Stasis.app"
rm -rf "$WORK"
touch "$ROOT/dist/Stasis.app"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$ROOT/dist/Stasis.app" >/dev/null 2>&1 || true
echo "==> dist/Stasis.app"
