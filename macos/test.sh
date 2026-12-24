#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
cache="${PORTLAMP_MODULE_CACHE:-$PWD/build/modules}"
mkdir -p "$cache" build
compiler=(/usr/bin/swiftc -module-cache-path "$cache" -target "$(uname -m)-apple-macosx14.0" -whole-module-optimization)
case "${1:-}" in
    --menu) "${compiler[@]}" -D MENU_TEST macos/Sources/*.swift macos/Tests/MenuSmoke.swift -o build/menu-tests
            exec ./build/menu-tests ;;
    --screenshots) "${compiler[@]}" -D VISUAL_CHECK macos/Sources/*.swift macos/Tests/DemoCapture.swift -o build/render
            exec ./build/render ;;
    *) "${compiler[@]}" macos/Sources/{Model,Run,Discovery,Catalog,Stop,State}.swift macos/Tests/main.swift -o build/tests
       exec ./build/tests "$@" ;;
esac
