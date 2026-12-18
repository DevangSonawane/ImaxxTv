#!/usr/bin/env bash
# Zips the Roku channel for side-loading (dev) or the Roku Channel Store.
#   MEDIA_BASE=http://<your-computer-ip>:8766/media/ tv/roku/scripts/package.sh
#   API_BASE=<catalogue API base URL> (defaults to staging)
# Dev media server: tool/sync_tv_assets.sh && (cd tv/web && python3 -m http.server 8766)
#
# Side-load: enable Developer Mode on the Roku (Home ×3, Up ×2, Right, Left, Right, Left, Right),
# open http://<roku-ip> in a browser and upload out/imaxx-roku.zip.
set -euo pipefail
cd "$(dirname "$0")/.."

[ -f source/catalog.json ] || { echo "Run tool/sync_tv_assets.sh first."; exit 1; }

base="${MEDIA_BASE:-}"
if [ -z "$base" ]; then
  ip="$(ipconfig getifaddr en0 2>/dev/null || hostname -I 2>/dev/null | awk '{print $1}')"
  base="http://${ip:-127.0.0.1}:8766/media/"
fi
api="${API_BASE:-https://imaxx-api-746079734000.asia-south1.run.app/api/v1}"
sed -e "/function MediaBase/,/end function/ s#return \".*\"#return \"$base\"#" \
    -e "/function ApiBase/,/end function/ s#return \".*\"#return \"$api\"#" \
    source/config.example.brs > source/config.brs
echo "MediaBase = $base"
echo "ApiBase   = $api"

mkdir -p out
rm -f out/imaxx-roku.zip
zip -qr out/imaxx-roku.zip manifest source components images -x "source/config.example.brs" "*.DS_Store"
echo "Built tv/roku/out/imaxx-roku.zip ($(du -h out/imaxx-roku.zip | cut -f1))"
