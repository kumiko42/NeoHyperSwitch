#!/bin/bash
# Creates (once) and unlocks a local, self-signed code-signing identity for
# NeoHyperSwitch. build.sh calls this automatically.
#
# Why: macOS privacy permissions (Accessibility, Screen Recording, Input
# Monitoring) are tied to the app's *designated requirement*. An ad-hoc
# signature ("codesign -s -") has no certificate, so its requirement is the
# exact code hash, which changes on every build: each update looked like a
# brand-new app and permissions had to be granted again. Signing every build
# with the same certificate gives a stable requirement (bundle ID +
# certificate), so permissions survive rebuilds and updates.
#
# The identity lives in its own keychain file, not in your login keychain:
#   ~/Library/Application Support/NeoHyperSwitch/Signing/signing.keychain-db
# Its random password is stored next to it (mode 600). That lets the build
# unlock the keychain and allow codesign without any password prompt. The
# certificate is not trusted system-wide and nothing in your trust settings or
# keychain search list is changed. Delete that folder to remove it.
#
# Prints the keychain path on stdout (everything else goes to stderr).
set -euo pipefail

IDENTITY="${SIGN_IDENTITY:-NeoHyperSwitch Local Signing}"
DIR="${HOME}/Library/Application Support/NeoHyperSwitch/Signing"
KEYCHAIN="${DIR}/signing.keychain-db"
PASSWORD_FILE="${DIR}/keychain-password"

has_identity() {
    security find-identity -p codesigning "$KEYCHAIN" 2>/dev/null | grep -q "\"${IDENTITY}\""
}

mkdir -p "$DIR"
chmod 700 "$DIR"

if [[ ! -f "$KEYCHAIN" ]]; then
    uuidgen >"$PASSWORD_FILE"
    chmod 600 "$PASSWORD_FILE"
    security create-keychain -p "$(cat "$PASSWORD_FILE")" "$KEYCHAIN" >&2
    # Never auto-lock on a timer; the keychain is unlocked only by this script.
    security set-keychain-settings "$KEYCHAIN" >&2
fi

security unlock-keychain -p "$(cat "$PASSWORD_FILE")" "$KEYCHAIN" >&2

if ! has_identity; then
    echo "==> Creating self-signed code-signing certificate \"${IDENTITY}\" (valid 10 years)" >&2
    WORK="$(mktemp -d)"
    trap 'rm -rf "$WORK"' EXIT
    P12_PASSWORD="$(uuidgen)"
    cat >"$WORK/cert.cnf" <<EOF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = ${IDENTITY}
[ext]
basicConstraints = critical, CA:false
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
subjectKeyIdentifier = hash
EOF
    # /usr/bin/openssl (LibreSSL) writes PKCS#12 files that `security import`
    # understands; Homebrew OpenSSL 3 would need -legacy.
    /usr/bin/openssl req -x509 -newkey rsa:2048 -sha256 -days 3650 -nodes \
        -config "$WORK/cert.cnf" -keyout "$WORK/key.pem" -out "$WORK/cert.pem" 2>/dev/null
    /usr/bin/openssl pkcs12 -export -inkey "$WORK/key.pem" -in "$WORK/cert.pem" \
        -name "$IDENTITY" -out "$WORK/identity.p12" -passout "pass:${P12_PASSWORD}"
    security import "$WORK/identity.p12" -k "$KEYCHAIN" -P "$P12_PASSWORD" \
        -T /usr/bin/codesign >&2
    # Allow Apple tools (codesign) to use the key without a confirmation
    # dialog. This needs the keychain password, which we own.
    security set-key-partition-list -S apple-tool:,apple:,codesign: -s \
        -k "$(cat "$PASSWORD_FILE")" "$KEYCHAIN" >/dev/null
    has_identity || { echo "error: identity import failed" >&2; exit 1; }
    echo "==> Created. Grant permissions once after the next install; later updates keep them." >&2
fi

echo "$KEYCHAIN"
