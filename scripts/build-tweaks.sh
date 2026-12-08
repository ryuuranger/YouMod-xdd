#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
: "${THEOS:?Set THEOS to an installed Theos checkout}"
lock="${1:-upstream.lock}"
[[ -f "$lock" ]] || { echo "Missing upstream lock file"; exit 1; }
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
mkdir -p "$PWD/dist/packages" "$PWD/dist/source"
out="$PWD/dist"
while read -r name repo sha; do
  [[ "$name" =~ ^[A-Za-z0-9]+$ && "$repo" =~ ^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$ && "$sha" =~ ^[a-f0-9]{40}$ ]] || exit 1
  git init -q "$work/$name"
  git -C "$work/$name" remote add origin "https://github.com/$repo.git"
  git -C "$work/$name" fetch -q --depth=1 origin "$sha"
  git -C "$work/$name" checkout -q --detach FETCH_HEAD
done < "$lock"
mkdir -p "$THEOS/include"
for name in YouTubeHeader PSHeader; do
  if [[ -e "$THEOS/include/$name" ]]; then
    echo "Use a fresh Theos installation without existing $name"; exit 1
  fi
  cp -R "$work/$name" "$THEOS/include/$name"
done
python3 scripts/patch.py "$work"
for name in YTVideoOverlay YouSpeed VolumeBoostYT; do
  git -C "$work/$name" diff > "$out/source/$name.patch"
  git -C "$work/$name" archive HEAD | gzip > "$out/source/$name.tar.gz"
  (cd "$work/$name" && make clean package DEBUG=0 FINALPACKAGE=1 THEOS_PACKAGE_SCHEME= ARCHS=arm64)
  find "$work/$name/packages" -maxdepth 1 -name '*.deb' -exec cp {} "$out/packages/" \;
  compgen -G "$work/$name/packages/*.deb" > /dev/null || exit 1
done
for name in YouMod YouTubeHeader PSHeader; do
  git -C "$work/$name" archive HEAD | gzip > "$out/source/$name.tar.gz"
done
cp "$lock" "$out/upstream.lock"
echo "Open-source tweak packages only; no IPA built."
