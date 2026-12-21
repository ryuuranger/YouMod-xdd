set -euo pipefail
export THEOS="$RUNNER_TEMP/theos"
export DEVELOPER_DIR=/Applications/Xcode_16.4.app/Contents/Developer
export HOMEBREW_NO_AUTO_UPDATE=1
brew install ldid dpkg make
git clone --depth 1 --recursive --shallow-submodules https://github.com/theos/theos "$THEOS"
git clone --depth 1 --filter=blob:none --sparse https://github.com/theos/sdks "$RUNNER_TEMP/sdk"
git -C "$RUNNER_TEMP/sdk" sparse-checkout set iPhoneOS10.3.sdk
mkdir -p "$THEOS/sdks"
ln -s "$RUNNER_TEMP/sdk/iPhoneOS10.3.sdk" "$THEOS/sdks/"
mkdir output
git clone https://github.com/JunesiPhone/XenInfo "$RUNNER_TEMP/xi"
cd "$RUNNER_TEMP/xi"
git checkout --detach 3768b3f5ce21436437b06d32e9e55c52333bd21e
python3 "$GITHUB_WORKSPACE/XI9/patch.py"
gmake -j3 package FINALPACKAGE=1 THEOS_PACKAGE_COMPRESSION_TYPE=gzip
lib=$(find .theos/_ -name XenInfo.dylib | head -1)
test -n "$lib"
xcrun lipo "$lib" -verify_arch armv7
xcrun otool -l "$lib" | grep -A4 LC_VERSION_MIN_IPHONEOS | grep -E 'version 9\.0'
xcrun otool -L "$lib"
dpkg-deb -c packages/*.deb
dpkg-deb -I packages/*.deb
cp packages/*.deb "$GITHUB_WORKSPACE/output/XenInfo9_2.0.8-1_iphoneos-arm.deb"
