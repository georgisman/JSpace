#!/bin/bash
# Usage: bash Packaging/package.sh /path/to/JSpace.app /path/to/output
# Set INSTALLER_SIGN_IDENTITY to a Developer ID Installer identity to sign the archive.
set -euo pipefail

if [[ $# != 2 || ! -d "$1/Contents" || "${1##*/}" != "JSpace.app" ]]; then
    echo "Usage: $0 /path/to/JSpace.app /path/to/output-directory" >&2
    exit 64
fi
app="$(cd "$1" && pwd -P)"
base="$(cd "$(dirname "$0")" && pwd -P)"
mkdir -p "$2"
out="$(cd "$2" && pwd -P)"
tmp="$(mktemp -d "${TMPDIR:-/tmp}/jspace-package.XXXXXXXX")"
trap 'rm -rf "$tmp"' EXIT
plist="$app/Contents/Info.plist"
identifier="$(plutil -extract CFBundleIdentifier raw -o - "$plist")"
binary="$(plutil -extract CFBundleExecutable raw -o - "$plist")"
if [[ "$identifier" != "studio.nesmeyanov.JSpace" || "$binary" != "JSpace" ]]; then
    echo "Unexpected bundle identifier or executable: $identifier / $binary" >&2
    exit 65
fi
version="$(plutil -extract CFBundleShortVersionString raw -o - "$plist")"
filename="JSpace-${version}-beta.1.pkg"
codesign --verify --deep --strict "$app"
case "$(lipo -archs "$app/Contents/MacOS/$binary")" in
    arm64) arch="arm64" ;;
    x86_64) arch="x86_64" ;;
    "arm64 x86_64"|"x86_64 arm64") arch="arm64,x86_64" ;;
    *) echo "Unsupported app architecture" >&2; exit 65 ;;
esac
mkdir "$tmp/root"
ditto --noextattr --noqtn "$app" "$tmp/root/JSpace.app"
pkgbuild --analyze --root "$tmp/root" "$tmp/components.plist"
# A copy elsewhere on the system must not redirect an upgrade outside /Applications.
plutil -replace 0.BundleIsRelocatable -bool NO "$tmp/components.plist"
pkgbuild --root "$tmp/root" --component-plist "$tmp/components.plist" \
    --identifier "$identifier" --version "$version" --install-location /Applications \
    --ownership recommended "$tmp/Application.pkg"

sed -e "s/@ARCH@/$arch/g" -e "s/@VERSION@/$version/g" "$base/Distribution.xml" > "$tmp/Distribution.xml"
sign=()
if [[ -n "${INSTALLER_SIGN_IDENTITY:-}" ]]; then
    sign=(--sign "$INSTALLER_SIGN_IDENTITY" --timestamp)
fi
productbuild --distribution "$tmp/Distribution.xml" --resources "$base/Resources" \
    --package-path "$tmp" ${sign[@]+"${sign[@]}"} "$tmp/$filename"

# Inspect the actual installer payload. Never mount, install or launch the app here.
pkgutil --expand-full "$tmp/$filename" "$tmp/check"
component="$tmp/check/Application.pkg"
payload="$component/Payload/JSpace.app"
test -x "$payload/Contents/MacOS/$binary"
test ! -e "$component/Scripts"
test -s "$tmp/check/Resources/Welcome.html"
test -s "$tmp/check/Resources/Conclusion.html"
grep -q 'install-location="/Applications"' "$component/PackageInfo"
codesign --verify --deep --strict "$payload"
diff -qr "$app" "$payload"
if [[ -n "${INSTALLER_SIGN_IDENTITY:-}" ]]; then
    pkgutil --check-signature "$tmp/$filename"
else
    echo "Local unsigned installer. Distribution requires Developer ID signing and notarization." >&2
fi
mv -f "$tmp/$filename" "$out/$filename"
echo "$out/$filename"
