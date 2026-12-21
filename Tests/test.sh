#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
temp="$(mktemp -d "${TMPDIR:-/tmp}/jspace-build.XXXXXXXX")"
trap 'rm -rf "$temp"' EXIT
target="arm64-apple-macos14.0"
flags=(-target "$target" -swift-version 5 -parse-as-library -O)
if [[ -f Sources/Walk.c && -f Sources/Walk.h ]]; then
    xcrun clang -target "$target" -O3 -c Sources/Walk.c -o "$temp/Walk.o"
    flags+=(-import-objc-header Sources/Walk.h "$temp/Walk.o")
fi
xcrun swiftc -module-cache-path "${SWIFT_MODULE_CACHE_PATH:-$temp/cache}" "${flags[@]}" Sources/Scanner.swift Tests/ScannerTests.swift -o "$temp/ScannerTests"
"$temp/ScannerTests"
xcrun swiftc -module-cache-path "${SWIFT_MODULE_CACHE_PATH:-$temp/cache}" "${flags[@]}" Sources/{Scanner,Model,SpeedTest,History,DiskInfo,Language,Updates}.swift Tests/ModelTests.swift -o "$temp/ModelTests"
"$temp/ModelTests"
xcrun swiftc -module-cache-path "${SWIFT_MODULE_CACHE_PATH:-$temp/cache}" "${flags[@]}" Sources/{Scanner,Model,SpeedTest,History,DiskInfo,Language,Updates}.swift Tests/HistoryTests.swift -o "$temp/HistoryTests"
"$temp/HistoryTests"
xcrun swiftc -module-cache-path "${SWIFT_MODULE_CACHE_PATH:-$temp/cache}" -target "$target" -swift-version 5 -parse-as-library -O Sources/{Language,Updates}.swift Tests/UpdateTests.swift -o "$temp/UpdateTests"
"$temp/UpdateTests"
bash Tests/speed.sh
xcrun swiftc -module-cache-path "${SWIFT_MODULE_CACHE_PATH:-$temp/cache}" "${flags[@]}" Sources/{Scanner,Language,Uninstaller,Statistics,LocalInsights,PathGuide}.swift Tests/CleanupTests.swift -o "$temp/CleanupTests"
"$temp/CleanupTests"
python3 -B -m unittest discover -s Service
