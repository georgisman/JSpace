#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
# Recent SDKs ship the SwiftUI State macro with full Xcode.
if [[ -z "${DEVELOPER_DIR:-}" && -d /Applications/Xcode.app/Contents/Developer ]]; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
out="${1:-$PWD/build}"
mkdir -p "$out"
out="$(cd "$out" && pwd)"
temp="$(mktemp -d "${TMPDIR:-/tmp}/jspace-app.XXXXXXXX")"
trap 'rm -rf "$temp"' EXIT
target="arm64-apple-macos14.0"
flags=(-swift-version 5 -parse-as-library -target "$target" -O -whole-module-optimization)
bundle="$temp/JSpace.app"
mkdir -p "$bundle/Contents/"{MacOS,Resources}
cp Info.plist "$bundle/Contents/"
if [[ ! -s Resources/JSpace.icns || Design/icon.swift -nt Resources/JSpace.icns ]]; then
    bash Design/build-icon.sh
fi
cp -R Resources/JSpace.icns Resources/horizon-*.jpg Resources/*.lproj "$bundle/Contents/Resources/"
xcrun clang -O3 -Wall -target "$target" -c Sources/Walk.c -o "$temp/Walk.o"
xcrun swiftc -module-cache-path "${SWIFT_MODULE_CACHE_PATH:-$temp/cache}" "${flags[@]}" -import-objc-header Sources/Walk.h Sources/*.swift "$temp/Walk.o" -o "$bundle/Contents/MacOS/JSpace"
[[ "$(lipo -archs "$bundle/Contents/MacOS/JSpace")" == arm64 ]]
plutil -lint "$bundle/Contents/Info.plist"
if [[ -n "${APP_SIGN_IDENTITY:-}" ]]; then
    codesign --force --options runtime --sign "$APP_SIGN_IDENTITY" --timestamp "$bundle"
else
    codesign --force --sign - --timestamp=none "$bundle"
fi
codesign --verify --strict --verbose=2 "$bundle"
ditto "$bundle" "$out/JSpace.app"
codesign --verify --strict --verbose=2 "$out/JSpace.app"
echo "$out/JSpace.app"
