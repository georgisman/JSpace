#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
out="${1:-$PWD/build}"
mkdir -p "$out"
out="$(cd "$out" && pwd)"
temp="$(mktemp -d "${TMPDIR:-/tmp}/jspace-app.XXXXXXXX")"
trap 'rm -rf "$temp"' EXIT
target="$(uname -m)-apple-macos14.0"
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
