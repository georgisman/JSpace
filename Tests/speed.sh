#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
temp="$(mktemp -d "${TMPDIR:-/tmp}/jspace-speed.XXXXXXXX")"
trap 'rm -rf "$temp"' EXIT
xcrun swiftc -module-cache-path "${SWIFT_MODULE_CACHE_PATH:-$temp/cache}" \
    -target "$(uname -m)-apple-macos14.0" -swift-version 5 -parse-as-library \
    -O -D JSPACE_SPEED_TESTS Sources/{Language,SpeedTest}.swift Tests/SpeedTests.swift -o "$temp/SpeedTests"
"$temp/SpeedTests" "$temp"
