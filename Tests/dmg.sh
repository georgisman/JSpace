#!/bin/bash
# Test the installed copy, including Finder attributes created by the filesystem.
set -euo pipefail
[[ $# == 2 && -d "$1/Contents" && -f "$2" ]] || { echo "Usage: $0 JSpace.app JSpace.dmg" >&2; exit 64; }
stage="$(mktemp -d "${TMPDIR:-/tmp}/jspace-copy.XXXXXXXX")"
mkdir "$stage/volume"
cleanup() {
    hdiutil detach "$stage/volume" || return 1
    rm -rf "$stage"
}
hdiutil attach -nobrowse -readonly -noautoopen -mountpoint "$stage/volume" "$2"
trap cleanup EXIT
ditto "$stage/volume/JSpace.app" "$stage/JSpace.app"
codesign --verify --deep --strict --verbose=2 "$stage/JSpace.app"
diff -qr "$1" "$stage/JSpace.app"
[[ "$(lipo -archs "$stage/JSpace.app/Contents/MacOS/JSpace")" == arm64 ]]
echo 'PASS  mounted DMG, copied application, strict code signature, original payload and architecture'
