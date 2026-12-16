#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
temp="$(mktemp -d "${TMPDIR:-/tmp}/jspace-build.XXXXXXXX")"
trap 'rm -rf "$temp"' EXIT
target="$(uname -m)"-apple-macos14.0
flags=(-target "$target" -swift-version 5 -parse-as-library -O)
if [[ -f Sources/Walk.c && -f Sources/Walk.h ]]; then
    xcrun clang -target "$target" -O3 -c Sources/Walk.c -o "$temp/Walk.o"
    flags+=(-import-objc-header Sources/Walk.h "$temp/Walk.o")
fi
xcrun swiftc -module-cache-path "${SWIFT_MODULE_CACHE_PATH:-$temp/cache}" "${flags[@]}" Sources/Scanner.swift Tests/ScannerTests.swift -o "$temp/ScannerTests"
"$temp/ScannerTests"
xcrun swiftc -module-cache-path "${SWIFT_MODULE_CACHE_PATH:-$temp/cache}" "${flags[@]}" Sources/{Scanner,Model,SpeedTest}.swift Tests/ModelTests.swift -o "$temp/ModelTests"
"$temp/ModelTests"
bash Tests/speed.sh
