set -eu
echo "60b7c4a1362d8edf0931ea68ee99e51f03f1e18067dae41ede110f3e8785ae2c  $1" | sha256sum -c -
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
dpkg-deb -R "$1" "$stage"
widget="$stage/var/mobile/Library/LockHTML/Harry Media Remote"
for script in postinst prerm; do cmp "Remote/$script" "$stage/DEBIAN/$script"; done
cmp Remote/config.js "$widget/config.js"
cp Remote/LockBackground.html "$widget/"
cp Remote/control "$stage/DEBIAN/"
mkdir -p out
dpkg-deb --root-owner-group -Zgzip -b "$stage" out/HarryMediaRemote_1.0.11_iphoneos-arm.deb
