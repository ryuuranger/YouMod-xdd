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
git -C "$GITHUB_WORKSPACE" fetch --depth=1 origin 93172c9c343bbff45481a845470a182393b3eaee
git -C "$GITHUB_WORKSPACE" show 93172c9c343bbff45481a845470a182393b3eaee:debs/HarryMediaRemote_1.0.3_iphoneos-arm.deb > "$RUNNER_TEMP/base.deb"
dpkg-deb -x "$RUNNER_TEMP/base.deb" "$RUNNER_TEMP/base"
cp "$RUNNER_TEMP/base/usr/libexec/harry-remote/control" "$bin/control"
echo "747e52e9af25d749c8dda838b6e419450fa56ed245421136f70461acb4adae2d  $bin/control" | shasum -a 256 -c -
cp timing.plist "$bin/"
cp remote.plist "$bin/"
cp LockBackground.html config.js "$w/"
ln -s /var/mobile/Documents/Artwork.jpg "$w/cover.png"
cp control postinst prerm stage/DEBIAN/
chmod 755 stage/DEBIAN/postinst stage/DEBIAN/prerm "$bin/timing"
dpkg-deb --root-owner-group -Zgzip -b stage ../out/HarryMediaRemote_1.0.6_iphoneos-arm.deb
dpkg-deb -c ../out/*.deb
