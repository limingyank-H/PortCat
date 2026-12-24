#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
out="$PWD/build"
contents="$out/PortLamp.app/Contents"
cache="${PORTLAMP_MODULE_CACHE:-$out/modules}"
mkdir -p "$cache" "$out/PortLamp.iconset" "$contents/MacOS" "$contents/Resources"
for arch in x86_64 arm64; do
    /usr/bin/swiftc -module-cache-path "$cache" -target "$arch-apple-macosx14.0" -whole-module-optimization -O macos/Sources/*.swift -o "$out/portlamp-$arch"
done
/usr/bin/lipo -create "$out/portlamp-x86_64" "$out/portlamp-arm64" -output "$contents/MacOS/PortLamp"
/usr/bin/lipo "$contents/MacOS/PortLamp" -verify_arch x86_64 arm64
/usr/bin/swiftc -module-cache-path "$cache" -target "$(uname -m)-apple-macosx14.0" -O macos/Tools/Icon.swift -o "$out/icon"
"$out/icon" "$PWD/assets/PortLamp.png" "$out/PortLamp.iconset"
/usr/bin/iconutil -c icns "$out/PortLamp.iconset" -o "$contents/Resources/PortLamp.icns"
/usr/bin/plutil -lint macos/Info.plist
/bin/cp macos/Info.plist "$contents/Info.plist"
/bin/cp LICENSE "$contents/Resources/LICENSE"
/usr/bin/codesign --force --sign - --timestamp=none "$out/PortLamp.app"
/usr/bin/codesign --verify --strict --verbose=2 "$out/PortLamp.app"
/usr/bin/ditto -c -k --norsrc --keepParent "$out/PortLamp.app" "$out/PortLamp-macOS-Universal.zip"
printf 'Built %s\n' "$out/PortLamp-macOS-Universal.zip"
