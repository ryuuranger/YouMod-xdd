set -eu
export DEVELOPER_DIR=/Applications/Xcode_16.4.app/Contents/Developer
export HOMEBREW_NO_AUTO_UPDATE=1
brew install ldid dpkg
git clone --depth 1 --filter=blob:none --sparse https://github.com/theos/sdks.git "$RUNNER_TEMP/sdk"
git -C "$RUNNER_TEMP/sdk" sparse-checkout set iPhoneOS10.3.sdk
cd Remote
bin=stage/usr/libexec/harry-remote
w="stage/var/mobile/Library/LockHTML/Harry Media Remote"
mkdir -p "$bin" "$w" stage/DEBIAN ../out
xcrun --sdk iphoneos clang -target armv7-apple-ios9.0 -isysroot "$RUNNER_TEMP/sdk/iPhoneOS10.3.sdk" -fblocks -Os -Wl,-ld_classic -framework CoreFoundation -framework Foundation remote.c -o "$bin/timing"
ldid -S "$bin/timing"
xcrun lipo "$bin/timing" -verify_arch armv7
xcrun otool -l "$bin/timing" |grep -A4 LC_VERSION_MIN_IPHONEOS |grep 'version 9.0'
xcrun otool -L "$bin/timing"
plutil -lint remote.plist timing.plist
xcrun --sdk iphoneos clang -target armv7-apple-ios9.0 -isysroot "$RUNNER_TEMP/sdk/iPhoneOS10.3.sdk" -fblocks -Os -Wl,-ld_classic -framework CoreFoundation -framework Foundation buttons.c -o "$bin/control"
ldid -S "$bin/control"
xcrun lipo "$bin/control" -verify_arch armv7
cp timing.plist "$bin/"
cp remote.plist "$bin/"
cp LockBackground.html config.js "$w/"
ln -s /var/mobile/Documents/Artwork.jpg "$w/cover.png"
cp control postinst prerm stage/DEBIAN/
chmod 755 stage/DEBIAN/postinst stage/DEBIAN/prerm "$bin/timing"
dpkg-deb --root-owner-group -Zgzip -b stage ../out/HarryMediaRemote_1.0.11_iphoneos-arm.deb
dpkg-deb -c ../out/*.deb
