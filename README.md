# Canon SELPHY CP1500 → Raspberry Pi (USB printing)

How to print to a **Canon SELPHY CP1500** dye-sublimation photo printer from a
**Raspberry Pi** over the **USB-C cable**, using IPP-over-USB.

> **TL;DR** — The CP1500 is an AirPrint printer. Over USB it speaks *IPP wrapped
> in USB*, not raw printer data. Linux needs the `ipp-usb` daemon to bridge that.
> **The version of `ipp-usb` in Debian 12 (0.9.23) has a bug that makes the
> CP1500 unusable** — every USB transfer times out. **Building a newer `ipp-usb`
> (0.9.34) from source fixes it.** After that, a normal driverless CUPS queue
> prints perfectly.

---

## The problem

Plug the CP1500 into a Pi and it enumerates fine:

```
$ lsusb
... ID 04a9:3302 Canon, Inc. SELPHY CP1500
```

But you can't print. Two dead ends people hit first:

1. **A raw CUPS queue (model PPD pointed at `usb://…`)** — the job *"completes"*
   but **nothing physically prints**. A SELPHY ignores raw bytes dumped on its
   USB endpoint; it only prints IPP-framed jobs. The fake "completed" is a trap.

2. **IPP-over-USB via the distro `ipp-usb` (0.9.23)** — the *correct* approach,
   but this version has a bug specific to the CP1500. Every write to the printer
   times out:

   ```
   USB[0]: write: wanted 586 sent 0 total 0
   ! send: libusb_bulk_transfer: Operation timed out
   ! ipp-usb is not ready for this device
   ```

   (The same 0.9.23 prints fine to a **CP1300** — which exposes one USB printer
   interface where the **CP1500 exposes two**, and that's what trips the old
   code. A Mac prints fine over the same cable because macOS has its own native
   IPP-over-USB implementation.)

`apt` has no newer `ipp-usb`, so the fix is to build a current one from source.

---

## The fix

### 1. Build a newer `ipp-usb`

```bash
# Build dependencies (Go + libusb/avahi dev headers)
sudo apt update
sudo apt install -y golang-go libusb-1.0-0-dev libavahi-client-dev

# Clone and build (uses vendored Go deps — no network needed during build;
# the "ctags: No such file or directory" warning is harmless and ignored)
git clone https://github.com/OpenPrinting/ipp-usb.git ~/ipp-usb-src
cd ~/ipp-usb-src
make

# Install over the distro binary (back up the old one first)
sudo systemctl stop ipp-usb
sudo cp -a /sbin/ipp-usb /sbin/ipp-usb.0.9.23.bak
sudo install -o root -g root -m 0755 ./ipp-usb /sbin/ipp-usb
sudo systemctl restart ipp-usb
```

Verify the daemon can now talk to the printer (this returned **0 bytes** with the
old version):

```bash
ipptool -tv ipp://localhost:60000/ipp/print get-printer-attributes.test \
  | grep -iE "make-and-model|printer-state|media-ready"
```

Expected:

```
printer-make-and-model = Canon SELPHY CP1500 HTTP
printer-state = idle
media-ready = jpn_hagaki_100x148mm
```

### 2. Create a driverless CUPS queue

`ipp-usb` exposes the printer as a local IPP endpoint on `localhost:60000`, so a
standard **driverless** (IPP Everywhere) queue just works — no PPD/driver needed:

```bash
sudo lpadmin -p Canon_SELPHY_CP1500_USB -E \
  -v ipp://localhost:60000/ipp/print -m everywhere \
  -D "Canon SELPHY CP1500 (USB)"

# make it the default + force color
sudo lpadmin -d Canon_SELPHY_CP1500_USB
lpoptions -d Canon_SELPHY_CP1500_USB -o print-color-mode=color
```

### 3. Print a photo

SELPHY postcard media is 100×148 mm at 300 dpi (1800×1200 px). Pre-process with
ImageMagick to fill the sheet, then print (see [`scripts/print-photo.sh`](scripts/print-photo.sh)):

```bash
convert input.jpg -colorspace sRGB -type TrueColor \
  -resize 1800x1200^ -gravity center -extent 1800x1200 /tmp/out.jpg
lp -d Canon_SELPHY_CP1500_USB -o print-color-mode=color /tmp/out.jpg
```

A postcard takes ~55–60 s (separate yellow / magenta / cyan / overcoat passes).

---

## Scripts

| Script | What it does |
|--------|--------------|
| [`scripts/build-ipp-usb.sh`](scripts/build-ipp-usb.sh) | Installs deps, builds `ipp-usb` from source, installs it (with backup) |
| [`scripts/setup-queue.sh`](scripts/setup-queue.sh) | Creates the driverless CUPS queue, sets it default + color |
| [`scripts/print-photo.sh`](scripts/print-photo.sh) | Pre-processes an image to postcard size and prints it |

---

## Notes & gotchas

- **The new `ipp-usb` is hand-installed.** A future `apt upgrade` could overwrite
  `/sbin/ipp-usb` back to the broken 0.9.23. To prevent that:
  ```bash
  sudo apt-mark hold ipp-usb     # ← TODO: not yet applied
  ```
  The old binary is preserved at `/sbin/ipp-usb.0.9.23.bak` if you ever need it.
- **No drivers exist for the CP1500** in Gutenprint 5.3.4 (its catalog stops at
  the CP1300). Driverless IPP-over-USB is the way.
- **If the printer sleeps/disconnects**, `ipp-usb` re-claims it automatically on
  reconnect (it's udev-activated).
- The CP1500 also supports **Wi-Fi/AirPrint** — the same driverless approach
  works over the network (`-v ipp://<printer>.local:631/ipp/print`) when the
  printer is on Wi-Fi. USB is just more reliable for an always-tethered setup.

## Environment this was verified on

- Raspberry Pi (aarch64), Raspberry Pi OS / Debian 12 (Bookworm), CUPS 2.4.2
- `ipp-usb` built from OpenPrinting tag **0.9.34**, Go 1.19.8
- Canon SELPHY CP1500, USB device id `04a9:3302`

## Credits

- [OpenPrinting/ipp-usb](https://github.com/OpenPrinting/ipp-usb) — the daemon that makes this possible.

## License

[MIT](LICENSE)
