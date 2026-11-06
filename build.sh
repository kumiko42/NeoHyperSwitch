#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")"

CONFIG="${CONFIG:-release}"
APP_NAME="NeoHyperSwitch"
APP="dist/${APP_NAME}.app"

echo "==> Building ${APP_NAME} (${CONFIG})"
BIN_DIR="$(swift build -c "$CONFIG" --show-bin-path)"
swift build -c "$CONFIG"

echo "==> Assembling ${APP}"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/${APP_NAME}" "$APP/Contents/MacOS/${APP_NAME}"
cp Resources/Info.plist "$APP/Contents/Info.plist"
if [ -f "Resources/${APP_NAME}.icns" ]; then
    cp "Resources/${APP_NAME}.icns" "$APP/Contents/Resources/${APP_NAME}.icns"
fi

# Ad-hoc signing is enough for local use. TCC identifies the app by its bundle
# identifier and code requirement; every rebuild may require re-granting
# Accessibility / Screen Recording permissions.
codesign --force --deep --sign - --timestamp=none "$APP" >/dev/null 2>&1 || {
    echo "warning: ad-hoc codesign failed; the app may still run locally" >&2
}

echo "==> Built ${APP}"
echo "    open \"$(pwd)/${APP}\""
