#!/bin/bash
# Release artifacts are copied out only after Apple has accepted both submissions.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${APP_SIGN_IDENTITY:?Set the full Developer ID Application identity}"
: "${NOTARY_PROFILE:?Set the name of a notarytool keychain profile}"
[[ "$APP_SIGN_IDENTITY" == "Developer ID Application: "* ]] || { echo 'Developer ID Application required' >&2; exit 65; }
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
xcrun --find notarytool
xcrun --find stapler
stage="$(mktemp -d "${TMPDIR:-/tmp}/jspace-release.XXXXXXXX")"
trap 'rm -rf "$stage"' EXIT
version="$(plutil -extract JSpaceVersion raw -o - Info.plist)"
name="JSpace-$version-arm64"
out="${1:-build/release}"
app="$stage/JSpace.app"
image="$stage/$name.dmg"
notarize() {
    xcrun notarytool submit "$1" --keychain-profile "$NOTARY_PROFILE" --wait --output-format json > "$stage/status.json" || {
        cat "$stage/status.json" >&2; exit 1;
    }
    cat "$stage/status.json"
    [[ "$(plutil -extract status raw -o - "$stage/status.json")" == Accepted ]]
    xcrun stapler staple "$2"
    xcrun stapler validate "$2"
}
bash build.sh "$stage"
codesign --verify --deep --strict -R='anchor apple generic and certificate leaf[field.1.2.840.113635.100.6.1.13] exists' "$app"
ditto -c -k --keepParent "$app" "$stage/submission.zip"
notarize "$stage/submission.zip" "$app"
spctl --assess --type execute --verbose=4 "$app"
# Preserve the app ticket in the ZIP and use a signed, stapled outer DMG.
ditto -c -k --keepParent "$app" "$stage/$name.zip"
bash Packaging/dmg.sh "$app" "$image"
codesign --force --timestamp --sign "$APP_SIGN_IDENTITY" "$image"
notarize "$image" "$image"
spctl --assess --type open --context context:primary-signature --verbose=4 "$image"
hdiutil verify "$image"
bash Tests/dmg.sh "$app" "$image"
mkdir -p "$out"
cp "$image" "$stage/$name.zip" "$out/"
shasum -a 256 "$out/$name."{dmg,zip}
