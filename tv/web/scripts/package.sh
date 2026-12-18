#!/usr/bin/env bash
# Builds a store package of the web TV app for one platform.
#   tv/web/scripts/package.sh tizen   → dist/tizen/IMAXXTV.wgt   (needs Tizen Studio `tizen` CLI)
#   tv/web/scripts/package.sh webos   → dist/webos/*.ipk         (needs LG `ares-package` CLI)
#   tv/web/scripts/package.sh vidaa   → dist/vidaa/imaxx-tv.zip  (hosted web app, see vidaa/README.md)
#   tv/web/scripts/package.sh staging → dist/staging/            (plain folder for a browser / emulator)
set -euo pipefail
cd "$(dirname "$0")/.."
target="${1:-staging}"
root="$(cd ../.. && pwd)"

[ -f media/catalog.js ] || { echo "Run tool/sync_tv_assets.sh first."; exit 1; }

out="dist/$target"
rm -rf "$out" && mkdir -p "$out"
cp -R index.html css js media "$out/"

# App icons from the brand logo (sips ships with macOS).
icon() { sips -s format png -Z "$2" "$root/assets/brand/logo.png" --out "$out/$1" >/dev/null; }

case "$target" in
  tizen)
    cp tizen/config.xml "$out/" && icon icon.png 512
    command -v tizen >/dev/null || { echo "Staged in $out. Install Tizen Studio CLI to sign + package (.wgt)."; exit 0; }
    tizen package -t wgt -s "${TIZEN_PROFILE:-imaxx}" -- "$out" ;;
  webos)
    cp webos/appinfo.json "$out/" && icon icon.png 80 && icon largeIcon.png 130
    cp "$root/assets/brand/splash_frame.png" "$out/splash.png"
    command -v ares-package >/dev/null || { echo "Staged in $out. Install the webOS CLI (ares-package) to build the .ipk."; exit 0; }
    ares-package "$out" -o dist/webos ;;
  vidaa)
    (cd "$out" && zip -qr ../imaxx-tv.zip .) && echo "Built dist/vidaa/imaxx-tv.zip" ;;
  staging) echo "Staged in $out" ;;
  *) echo "Unknown target: $target"; exit 1 ;;
esac
