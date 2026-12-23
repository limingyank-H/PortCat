#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
out="$PWD/build"
contents="$out/PortCat.app/Contents"
cache="${PORTCAT_MODULE_CACHE:-$out/modules}"
mkdir -p "$cache" "$out/PortCat.iconset" "$contents/MacOS" "$contents/Resources"
for arch in x86_64 arm64; do
    /usr/bin/swiftc -module-cache-path "$cache" -target "$arch-apple-macosx14.0" -whole-module-optimization -O macos/Sources/*.swift -o "$out/portcat-$arch"
done
/usr/bin/lipo -create "$out/portcat-x86_64" "$out/portcat-arm64" -output "$contents/MacOS/PortCat"
/usr/bin/lipo "$contents/MacOS/PortCat" -verify_arch x86_64 arm64
/usr/bin/swiftc -module-cache-path "$cache" -target "$(uname -m)-apple-macosx14.0" -O macos/Tools/Icon.swift -o "$out/icon"
"$out/icon" "$PWD/assets/PortCat.png" "$out/PortCat.iconset"
/usr/bin/iconutil -c icns "$out/PortCat.iconset" -o "$contents/Resources/PortCat.icns"
/usr/bin/plutil -lint macos/Info.plist
/bin/cp macos/Info.plist "$contents/Info.plist"
/bin/cp LICENSE "$contents/Resources/LICENSE"
/usr/bin/codesign --force --sign - --timestamp=none "$out/PortCat.app"
/usr/bin/codesign --verify --strict --verbose=2 "$out/PortCat.app"
/usr/bin/ditto -c -k --norsrc --keepParent "$out/PortCat.app" "$out/PortCat-macOS-Universal.zip"
printf 'Built %s\n' "$out/PortCat-macOS-Universal.zip"
