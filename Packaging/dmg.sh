#!/bin/bash
# bash Packaging/dmg.sh path/to/JSpace.app path/to/JSpace-0.3.0-beta.1.dmg
# Build, bind Finder artwork and verify the image without mounting a volume.
set -euo pipefail

if [[ $# != 2 || ! -d "$1/Contents" || "${1##*/}" != "JSpace.app" || "$2" != *.dmg ]]; then
    echo "Usage: $0 /path/to/JSpace.app /path/to/output.dmg" >&2
    exit 64
fi
app="$(cd "$1" && pwd -P)"
base="$(cd "$(dirname "$0")" && pwd -P)"
mkdir -p "$(dirname "$2")"
out="$(cd "$(dirname "$2")" && pwd -P)/$(basename "$2")"
if [[ -d "$out" || -L "$out" || "$out" == "$app/"* ]]; then
    echo "Invalid output path" >&2
    exit 65
fi
plist="$app/Contents/Info.plist"
test "$(plutil -extract CFBundleIdentifier raw -o - "$plist")" = studio.nesmeyanov.JSpace
test "$(plutil -extract CFBundleExecutable raw -o - "$plist")" = JSpace
[[ "$(lipo -archs "$app/Contents/MacOS/JSpace")" == arm64 ]] || { echo "Apple silicon only" >&2; exit 65; }
codesign --verify --deep --strict "$app"

tmp="$(mktemp -d "${TMPDIR:-/tmp}/jspace-dmg.XXXXXXXX")"
trap 'rm -rf "$tmp"' EXIT
stage="$tmp/JSpace"
mkdir "$stage"
ditto "$app" "$stage/JSpace.app"
codesign --verify --deep --strict "$stage/JSpace.app"
ln -s /Applications "$stage/Applications"
cp "$app/Contents/Resources/JSpace.icns" "$stage/.VolumeIcon.icns"
cp "$base/FinderLayout.bin" "$stage/.DS_Store"

xcrun swiftc -module-cache-path "${SWIFT_MODULE_CACHE_PATH:-$tmp/cache}" \
    "$base/background.swift" -o "$tmp/draw"
"$tmp/draw" "$base/../Resources/horizon-dark.jpg" "$tmp"
/usr/bin/tiffutil -cathidpicheck "$tmp/Artwork-1x.tiff" "$tmp/Artwork-2x.tiff" \
    -out "$stage/.background.tiff"
hdiutil makehybrid -quiet -hfs -hfs-volume-name JSpace -hfs-openfolder "$stage" \
    -o "$tmp/uncompressed.dmg" "$stage"
/usr/bin/python3 -I "$base/layout.py" "$tmp/uncompressed.dmg" "$stage"
hdiutil convert -quiet "$tmp/uncompressed.dmg" -format UDZO -o "$tmp/dist.dmg"
hdiutil verify "$tmp/dist.dmg"
hdiutil convert -quiet "$tmp/dist.dmg" -format UDTO -o "$tmp/check.cdr"
cmp "$tmp/uncompressed.dmg" "$tmp/check.cdr"
mv -f "$tmp/dist.dmg" "$out"
shasum -a 256 "$out"
