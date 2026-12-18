#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
SDK="$1"
out="$PWD/out"
stage="$PWD/stage"
rm -rf "$stage" "$out"
mkdir -p "$stage/DEBIAN" "$stage/Library/MobileSubstrate/DynamicLibraries" "$out"
dir="$stage/Library/MobileSubstrate/DynamicLibraries"
xcrun --sdk iphoneos clang -target armv7-apple-ios9.0 -isysroot "$SDK" -fobjc-arc -fblocks -Os -dynamiclib -Wl,-ld_classic -Wl,-install_name,/Library/MobileSubstrate/DynamicLibraries/HarryAlwaysOn.dylib -framework Foundation -framework UIKit HarryAlwaysOn.m -o "$dir/HarryAlwaysOn.dylib"
ldid -S "$dir/HarryAlwaysOn.dylib"
xcrun lipo "$dir/HarryAlwaysOn.dylib" -verify_arch armv7
xcrun lipo "$dir/HarryAlwaysOn.dylib" -info
cp HarryAlwaysOn.plist "$dir/"
cp control "$stage/DEBIAN/"
dpkg-deb --root-owner-group -Zgzip --build "$stage" "$out/HarryAlwaysOn_0.1.0_iphoneos-arm.deb"
test "$(dpkg-deb -f "$out/HarryAlwaysOn_0.1.0_iphoneos-arm.deb" Architecture)" = iphoneos-arm
dpkg-deb -I "$out/HarryAlwaysOn_0.1.0_iphoneos-arm.deb"
