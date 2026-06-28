#!/usr/bin/env bash
#
# Pre-process an image to SELPHY postcard size (100x148mm @ 300dpi = 1800x1200px)
# and print it to the CP1500 USB queue.
#
# Usage: scripts/print-photo.sh path/to/image.jpg
#
set -euo pipefail

QUEUE="${QUEUE:-Canon_SELPHY_CP1500_USB}"

if [ $# -lt 1 ]; then
  echo "Usage: $0 <image>" >&2
  exit 1
fi
SRC="$1"
if [ ! -f "$SRC" ]; then
  echo "!! No such file: $SRC" >&2
  exit 1
fi

OUT="$(mktemp /tmp/selphy-XXXXXX).jpg"

echo "==> Pre-processing $SRC -> postcard (1800x1200, fill+center)"
# -resize ...^  scales to cover; -extent crops to exact size, centered.
convert "$SRC" -colorspace sRGB -type TrueColor \
  -resize 1800x1200^ -gravity center -extent 1800x1200 "$OUT"

echo "==> Printing to $QUEUE"
lp -d "$QUEUE" -o print-color-mode=color "$OUT"

echo "==> Job queued. A postcard takes ~55-60s (dye-sub passes). Watch with:"
echo "    lpstat -o $QUEUE"
