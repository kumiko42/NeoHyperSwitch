#!/bin/bash
# Builds dist/NeoHyperSwitch.app.
#
#   ./build.sh             build and sign
#   ./build.sh --install   also replace /Applications/NeoHyperSwitch.app in
#                          place (quit, copy, relaunch)
#
# Environment:
#   CONFIG=debug|release   (default release)
#   SIGN_IDENTITY="…"      sign with this identity from your keychains
#                          (e.g. an Apple Development certificate) instead
#                          of the local one made by Scripts/setup-signing.sh
#   ADHOC=1                force an ad-hoc signature (permissions reset)
#   INSTALL_DIR=…          install location (default /Applications)
set -euo pipefail

cd "$(dirname "$0")"

CONFIG="${CONFIG:-release}"
APP_NAME="NeoHyperSwitch"
APP="dist/${APP_NAME}.app"
INSTALL_DIR="${INSTALL_DIR:-/Applications}"

echo "==> Building ${APP_NAME} (${CONFIG})"
swift build -c "$CONFIG"
BIN_DIR="$(swift build -c "$CONFIG" --show-bin-path)"

echo "==> Assembling ${APP}"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/${APP_NAME}" "$APP/Contents/MacOS/${APP_NAME}"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp "Resources/${APP_NAME}.icns" "$APP/Contents/Resources/${APP_NAME}.icns"

# Permissions (Accessibility, Screen Recording) are bound to the signature's
# designated requirement. A stable certificate keeps them across rebuilds and
# updates; an ad-hoc signature changes on every build and loses them.
BUNDLE_ID="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' Resources/Info.plist)"
if [[ -n "${SIGN_IDENTITY:-}" ]]; then
    echo "==> Signing with \"${SIGN_IDENTITY}\""
    codesign --force --sign "$SIGN_IDENTITY" --identifier "$BUNDLE_ID" --timestamp=none "$APP"
elif [[ "${ADHOC:-0}" != "1" ]] && KEYCHAIN="$(Scripts/setup-signing.sh)"; then
    echo "==> Signing with the local \"NeoHyperSwitch Local Signing\" identity"
    codesign --force --keychain "$KEYCHAIN" --sign "NeoHyperSwitch Local Signing" \
        --identifier "$BUNDLE_ID" --timestamp=none "$APP"
else
    echo "warning: using an ad-hoc signature; macOS will ask for permissions again after every build." >&2
    codesign --force --sign - --timestamp=none "$APP"
fi
codesign --verify --strict "$APP"
echo "    designated requirement: $(codesign -d -r- "$APP" 2>&1 | sed -n 's/^designated => //p')"

echo "==> Built ${APP}"

if [[ "${1:-}" == "--install" ]]; then
    TARGET="${INSTALL_DIR}/${APP_NAME}.app"
    echo "==> Installing to ${TARGET}"
    if pgrep -x "$APP_NAME" >/dev/null; then
        osascript -e "tell application id \"${BUNDLE_ID}\" to quit" >/dev/null 2>&1 || true
        for _ in 1 2 3 4 5 6 7 8 9 10; do
            pgrep -x "$APP_NAME" >/dev/null || break
            sleep 0.2
        done
        pkill -x "$APP_NAME" 2>/dev/null || true
    fi
    # Replace the bundle contents in place so the path stays identical.
    mkdir -p "$TARGET"
    rsync -a --delete "$APP/" "$TARGET/"
    open "$TARGET"
    echo "==> Installed and relaunched ${TARGET}"
else
    echo "    open \"$(pwd)/${APP}\""
fi
