#!/usr/bin/env bash
#
# Create a driverless (IPP Everywhere) CUPS queue for the Canon SELPHY CP1500
# over IPP-over-USB (via the local ipp-usb daemon on port 60000).
#
# Run scripts/build-ipp-usb.sh first so ipp-usb 0.9.34+ is installed and the
# endpoint at localhost:60000 responds.
#
set -euo pipefail

QUEUE="${QUEUE:-Canon_SELPHY_CP1500_USB}"
ENDPOINT="ipp://localhost:60000/ipp/print"

echo "==> Checking ipp-usb endpoint responds"
if ! ipptool -t "$ENDPOINT" get-printer-attributes.test >/dev/null 2>&1; then
  echo "!! $ENDPOINT did not respond." >&2
  echo "   Make sure ipp-usb is running and the printer is on/awake/plugged in." >&2
  exit 1
fi

echo "==> Creating driverless queue: $QUEUE"
sudo lpadmin -p "$QUEUE" -E -v "$ENDPOINT" -m everywhere -D "Canon SELPHY CP1500 (USB)"

echo "==> Setting $QUEUE as system default and forcing color"
sudo lpadmin -d "$QUEUE"
lpoptions -d "$QUEUE" -o print-color-mode=color >/dev/null

echo "==> Queue status"
lpstat -v "$QUEUE"
lpstat -p "$QUEUE"

echo
echo "Done. Test with: scripts/print-photo.sh <image>"
