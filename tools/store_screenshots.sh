#!/usr/bin/env bash
# Render the Play screenshots from the real screens and the fictional sample
# data (test/support/screenshot_sample.dart), then add the captions.
# Needs Flutter, Python with Pillow and a font with Traditional Chinese, e.g.
#   bash tools/store_screenshots.sh /usr/share/fonts/truetype/wqy/wqy-zenhei.ttc
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
FONT="${1:?Pass a font file that covers Traditional Chinese}"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
bash "$ROOT/tools/prepare.sh" "$WORK/app"
ICONS="$(dirname "$(command -v flutter)")/cache/artifacts/material_fonts/MaterialIcons-Regular.otf"
(cd "$WORK/app" && STORE_SCREENSHOTS_FONT="$FONT" STORE_SCREENSHOTS_ICONS="$ICONS" \
    flutter test test/store_screenshots_test.dart --update-goldens)
python3 "$ROOT/tools/frame_screenshots.py" "$WORK/app/test/store_screenshots" \
    "$ROOT/docs/store-assets/screenshots/zh-TW" "$FONT"
