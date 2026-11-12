#!/usr/bin/env bash
# Build the launcher spike and install it on the connected iPhone.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
cd "$ROOT"
xcodegen generate --quiet
xcodebuild -project LauncherSpike.xcodeproj -scheme LauncherSpike -configuration Debug \
  -destination 'generic/platform=iOS' -derivedDataPath build -allowProvisioningUpdates -quiet \
  -authenticationKeyPath ~/.appstoreconnect/private_keys/AuthKey_N248Y4V4XP.p8 \
  -authenticationKeyID N248Y4V4XP -authenticationKeyIssuerID 88ec1b14-b125-4c7f-943d-f377e70e2e2a build
xcrun devicectl device install app --device "${UDID:-00008140-00011CEC0CD1801C}" \
  build/Build/Products/Debug-iphoneos/LauncherSpike.app
