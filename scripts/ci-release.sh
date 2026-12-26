#!/bin/bash
# The release workflow runs this only on a version tag, on a disposable macOS runner.
set -euo pipefail
cd "$(dirname "$0")/.."
test "${GITHUB_ACTIONS:-}" = true
test "${GITHUB_REF_TYPE:-}" = tag
[[ "$GITHUB_REF_NAME" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]
umask 077

if [[ -z "${DEVELOPER_ID_P12_BASE64:-}${DEVELOPER_ID_PASSWORD:-}${MACCHECK_SIGN_IDENTITY:-}${ASC_KEY_BASE64:-}${ASC_KEY_ID:-}${ASC_ISSUER_ID:-}" ]]; then
    printf '%s\n' 'No signing credentials configured. Building with local ad hoc signatures only.'
    scripts/package.sh
    echo 'signing=ad-hoc' >> "$GITHUB_OUTPUT"
    exit 0
fi

# Do not quietly downgrade a partially configured official release.
: "${DEVELOPER_ID_P12_BASE64:?Missing Developer ID certificate}"
: "${DEVELOPER_ID_PASSWORD:?Missing certificate password}"
: "${MACCHECK_SIGN_IDENTITY:?Missing Developer ID Application identity}"
: "${ASC_KEY_BASE64:?Missing App Store Connect team API key}"
: "${ASC_KEY_ID:?Missing API key ID}"
: "${ASC_ISSUER_ID:?Missing issuer ID}"

private=$(mktemp -d "$RUNNER_TEMP/maccheck-signing.XXXXXXXX")
keychain="$private/identity.keychain-db"
password=$(openssl rand -hex 24)
cleanup() {
    security delete-keychain "$keychain" >/dev/null 2>&1 || :
    if [[ "$private" = "$RUNNER_TEMP"/maccheck-signing.???????? ]]; then rm -rf -- "$private"; fi
}
trap cleanup EXIT
trap 'exit 130' HUP INT TERM
printf '%s' "$DEVELOPER_ID_P12_BASE64" | base64 -D > "$private/developer.p12"
printf '%s' "$ASC_KEY_BASE64" | base64 -D > "$private/key.p8"
security create-keychain -p "$password" "$keychain"
security set-keychain-settings -lut 3600 "$keychain"
security unlock-keychain -p "$password" "$keychain"
security import "$private/developer.p12" -k "$keychain" -P "$DEVELOPER_ID_PASSWORD" -T /usr/bin/codesign >/dev/null
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$password" "$keychain" >/dev/null
security list-keychains -d user -s "$keychain" "$HOME/Library/Keychains/login.keychain-db"
export MACCHECK_NOTARY_PROFILE="maccheck-build-$GITHUB_RUN_ID"
xcrun notarytool store-credentials "$MACCHECK_NOTARY_PROFILE" --key "$private/key.p8" \
    --key-id "$ASC_KEY_ID" --issuer "$ASC_ISSUER_ID" --keychain "$keychain"
export MACCHECK_NOTARY_KEYCHAIN="$keychain"
unset DEVELOPER_ID_P12_BASE64 DEVELOPER_ID_PASSWORD ASC_KEY_BASE64 ASC_KEY_ID ASC_ISSUER_ID
scripts/package.sh
echo 'signing=notarized' >> "$GITHUB_OUTPUT"
