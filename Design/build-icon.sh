#!/bin/sh
set -eu
cd "$(dirname "$0")"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/jspace-icon.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT
mkdir -p ../Resources
xcrun swiftc -module-cache-path "${SWIFT_MODULE_CACHE_PATH:-$tmp/cache}" icon.swift -o "$tmp/draw-icon"
"$tmp/draw-icon" ../Resources/JSpace.icns
