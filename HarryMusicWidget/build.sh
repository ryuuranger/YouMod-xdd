#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p out stage/DEBIAN "stage/var/mobile/Library/LockHTML/Harry Music Widget"
cp control stage/DEBIAN/
cp Widget.html style.css player.js "stage/var/mobile/Library/LockHTML/Harry Music Widget/"
cp Widget.html "stage/var/mobile/Library/LockHTML/Harry Music Widget/LockBackground.html"
dpkg-deb --root-owner-group -Zgzip --build stage out/HarryMusicWidget_1.0.0_iphoneos-arm.deb
dpkg-deb -c out/*.deb
