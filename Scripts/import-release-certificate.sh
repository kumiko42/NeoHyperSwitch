#!/bin/bash
# Puts the release signing certificate into a keychain of its own, for the
# GitHub build. Prints the keychain path; everything else goes to stderr.
#
# Why a fixed certificate: macOS ties Accessibility and Screen Recording to
# the signature. Every download signed with the same certificate is the same
# app to macOS, so an update does not ask for permissions again.
#
# Reads RELEASE_CERT_P12 (base64) and RELEASE_CERT_PASSWORD from the
# environment; on GitHub both are encrypted repository secrets.
#
# usage: import-release-certificate.sh <new keychain file>
set -euo pipefail

KEYCHAIN="$1"
: "${RELEASE_CERT_P12:?}" "${RELEASE_CERT_PASSWORD:?}"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
KEYCHAIN_PASSWORD="$(uuidgen)"

base64 --decode <<<"$RELEASE_CERT_P12" >"$WORK/release.p12"
security create-keychain -p "$KEYCHAIN_PASSWORD" "$KEYCHAIN" >&2
security set-keychain-settings "$KEYCHAIN" >&2
security unlock-keychain -p "$KEYCHAIN_PASSWORD" "$KEYCHAIN" >&2
security import "$WORK/release.p12" -k "$KEYCHAIN" -P "$RELEASE_CERT_PASSWORD" -T /usr/bin/codesign >&2
# Let codesign use the key without a confirmation dialog.
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$KEYCHAIN_PASSWORD" "$KEYCHAIN" >/dev/null

echo "$KEYCHAIN"
