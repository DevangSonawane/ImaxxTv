#!/usr/bin/env bash
# Copies the shared catalogue, design tokens and media from the Flutter app into
# each non-Flutter TV app. The copies are git-ignored; run this before building
# or packaging a TV app.
#
#   flutter test tool/export_shared_test.dart && tool/sync_tv_assets.sh
set -euo pipefail
cd "$(dirname "$0")/.."

copy() { # $1 = destination root
  mkdir -p "$1/images" "$1/videos" "$1/brand"
  cp shared/catalog.json shared/design-tokens.json "$1/"
  rsync -a --delete assets/images/ "$1/images/"
  rsync -a --delete assets/videos/ "$1/videos/"
  rsync -a --delete assets/brand/ "$1/brand/"
}

copy tv/web/media                          # Samsung Tizen, LG webOS, VIDAA
# TV browsers can't always fetch() local JSON, so the web app loads it as JS.
{ printf 'window.IMAXX_CATALOG = '; cat shared/catalog.json; printf ';\nwindow.IMAXX_TOKENS = '; cat shared/design-tokens.json; printf ';\n'; } > tv/web/media/catalog.js
copy tv/apple/ImaxxTV/Media                # Apple TV (folder reference in Xcode)

# Roku: only the catalogue goes in the package; images + videos stream from
# MEDIA_BASE (Roku packages must stay small). See tv/roku/README.md.
mkdir -p tv/roku/source
cp shared/catalog.json tv/roku/source/catalog.json

echo "TV assets synced."
