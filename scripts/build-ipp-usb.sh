#!/usr/bin/env bash
#
# Build and install a current ipp-usb from source on a Raspberry Pi (Debian),
# fixing the Canon SELPHY CP1500 USB-printing bug present in the distro's 0.9.23.
#
# Safe to re-run. Backs up the existing /sbin/ipp-usb before replacing it.
#
set -euo pipefail

SRC_DIR="${SRC_DIR:-$HOME/ipp-usb-src}"
REPO="https://github.com/OpenPrinting/ipp-usb.git"

echo "==> Installing build dependencies (Go + libusb/avahi dev headers)"
sudo apt-get update
sudo apt-get install -y golang-go libusb-1.0-0-dev libavahi-client-dev git build-essential

echo "==> Fetching ipp-usb source into $SRC_DIR"
if [ -d "$SRC_DIR/.git" ]; then
  git -C "$SRC_DIR" fetch --tags --quiet
else
  rm -rf "$SRC_DIR"
  git clone --quiet "$REPO" "$SRC_DIR"
fi

# Build the latest release tag
cd "$SRC_DIR"
LATEST_TAG="$(git tag --sort=-v:refname | head -1)"
echo "==> Checking out latest tag: $LATEST_TAG"
git checkout --quiet "$LATEST_TAG"

echo "==> Building (the 'ctags: not found' warning is harmless and ignored)"
make

if [ ! -x ./ipp-usb ]; then
  echo "!! Build did not produce ./ipp-usb" >&2
  exit 1
fi

echo "==> Installing /sbin/ipp-usb (backing up the existing binary)"
sudo systemctl stop ipp-usb || true
if [ -f /sbin/ipp-usb ] && [ ! -f /sbin/ipp-usb.0.9.23.bak ]; then
  sudo cp -a /sbin/ipp-usb /sbin/ipp-usb.0.9.23.bak
  echo "    old binary saved to /sbin/ipp-usb.0.9.23.bak"
fi
sudo install -o root -g root -m 0755 ./ipp-usb /sbin/ipp-usb
sudo systemctl restart ipp-usb
sleep 8

echo "==> Verifying ipp-usb can reach the printer at localhost:60000"
ipptool -tv ipp://localhost:60000/ipp/print get-printer-attributes.test \
  | grep -iE "make-and-model|printer-state|media-ready" || {
    echo "!! No response — is the CP1500 powered on, awake, and plugged in?" >&2
    exit 1
  }

echo
echo "Done. If that printed make-and-model / idle / media-ready, you're set."
echo "Next: scripts/setup-queue.sh to create the CUPS queue."
echo "Consider 'sudo apt-mark hold ipp-usb' so apt doesn't revert this build."
