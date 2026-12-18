#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
SDK="$1"
# The legacy SDK stub omits the ARM32 struct-return entry point present in libobjc on iOS 9.
python3 - "$SDK/usr/lib/libobjc.tbd" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()
if "_objc_msgSend_stret" not in s:
    assert "_objc_msgSend," in s
    p.write_text(s.replace("_objc_msgSend,", "_objc_msgSend, _objc_msgSend_stret,", 1))
PY
out="$PWD/out"
stage="$PWD/stage"
rm -rf "$stage" "$out"
mkdir -p "$stage/DEBIAN" "$stage/Library/MobileSubstrate/DynamicLibraries" "$out"
dir="$stage/Library/MobileSubstrate/DynamicLibraries"
xcrun --sdk iphoneos clang -target armv7-apple-ios9.0 -isysroot "$SDK" -fobjc-arc -fblocks -Os -dynamiclib -Wl,-ld_classic -Wl,-install_name,/Library/MobileSubstrate/DynamicLibraries/HarryMusicFix.dylib -framework Foundation -framework UIKit -framework CoreGraphics HarryMusicFix.m -o "$dir/HarryMusicFix.dylib"
ldid -S "$dir/HarryMusicFix.dylib"
xcrun lipo "$dir/HarryMusicFix.dylib" -verify_arch armv7
xcrun lipo "$dir/HarryMusicFix.dylib" -info
cp HarryMusicFix.plist "$dir/"
cp control "$stage/DEBIAN/"
dpkg-deb --root-owner-group -Zgzip --build "$stage" "$out/HarryMusicFix_0.2.3_iphoneos-arm.deb"
test "$(dpkg-deb -f "$out/HarryMusicFix_0.2.3_iphoneos-arm.deb" Architecture)" = iphoneos-arm
dpkg-deb -I "$out/HarryMusicFix_0.2.3_iphoneos-arm.deb"
