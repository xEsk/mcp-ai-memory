#!/bin/bash
# Run only in the protected release job on a disposable macOS runner.
set -euo pipefail
umask 077

# The signing job replaces the user keychain search list on its disposable VM.
if [[ ${RUNNER_ENVIRONMENT:-} != github-hosted ]]; then
    echo "Signing requires a GitHub-hosted runner" >&2
    exit 1
fi

: "${APPLE_CERTIFICATE_BASE64:?}" "${APPLE_CERTIFICATE_PASSWORD:?}" "${APPLE_TEAM_ID:?}"
: "${APPLE_API_KEY_BASE64:?}" "${APPLE_API_KEY_ID:?}" "${APPLE_API_ISSUER:?}"
binary=${1:?expected a macOS executable}
file -b "$binary" | grep -q '^Mach-O 64-bit executable arm64'
work=$(mktemp -d "${RUNNER_TEMP:?}/sign.XXXXXXXX")
keychain="$work/release.keychain-db"
cleanup() {
    if [[ -f "$keychain" ]]; then security delete-keychain "$keychain"; fi
    for name in identity.p12 AuthKey.p8 candidate.zip response.json signed.sha256; do
        if [[ -f "$work/$name" ]]; then unlink "$work/$name"; fi
    done
    rmdir "$work"
}
trap cleanup EXIT

printf '%s' "$APPLE_CERTIFICATE_BASE64" | base64 -D > "$work/identity.p12"
printf '%s' "$APPLE_API_KEY_BASE64" | base64 -D > "$work/AuthKey.p8"
password=$(openssl rand -hex 32)
security create-keychain -p "$password" "$keychain"
security list-keychains -d user -s "$keychain"
security unlock-keychain -p "$password" "$keychain"
security import "$work/identity.p12" -k "$keychain" -P "$APPLE_CERTIFICATE_PASSWORD" -T /usr/bin/codesign
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$password" "$keychain" >/dev/null
identity=$(security find-identity -v -p codesigning "$keychain" |
    awk '/"Developer ID Application: / {print $2}')
[[ "$identity" =~ ^[[:xdigit:]]{40}$ ]] || { echo "Expected one Developer ID Application identity" >&2; exit 1; }

# Check discovery through the same search list that codesign will use.
security find-identity -v -p codesigning | grep -F "$identity" >/dev/null || {
    echo "Imported signing identity is missing from the runner search list" >&2
    exit 1
}
codesign --force --sign "$identity" --options runtime --timestamp "$binary"
codesign --verify --strict --verbose "$binary"
metadata=$(codesign --display --verbose=4 "$binary" 2>&1)
grep -Fx "TeamIdentifier=$APPLE_TEAM_ID" <<< "$metadata"
grep '^Authority=Developer ID Application: ' <<< "$metadata"
grep 'flags=.*(runtime)' <<< "$metadata"
grep '^Timestamp=' <<< "$metadata"

# Only the accepted submission ID goes into the artifact.
shasum -a 256 "$binary" > "$work/signed.sha256"
ditto -c -k --keepParent "$binary" "$work/candidate.zip"
xcrun notarytool submit "$work/candidate.zip" --wait --timeout 30m --output-format json \
    --key "$work/AuthKey.p8" --key-id "$APPLE_API_KEY_ID" --issuer "$APPLE_API_ISSUER" > "$work/response.json"
jq -e '.status == "Accepted" and (.id | type == "string" and length > 0)' "$work/response.json" >/dev/null
shasum -a 256 -c "$work/signed.sha256"
jq -r '.id' "$work/response.json" > "$(dirname "$binary")/submission-id"
