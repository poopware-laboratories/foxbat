# Foxbat on the M4 MacBook Air

**Not yet tried on a Mac.** It starts in QEMU with the Mac kernel, 16 KB pages, a firmware-only screen and a Mac-like disk. QEMU can't test Apple's keyboard, trackpad, SSD or Wi-Fi.

## What's ready

`out/mac/gravity-repository` is a package source for Gravity Linux's installer:

| File | What it is |
|---|---|
| `installer_data.json` | Two choices: ready-made apps with Hangar, or built from source |
| `os/foxbat-26.12.0-mac.zip` | Foxbat, its kernel and Gravity's second-stage boot loader |
| `boot/m1n1.bin` | Gravity's first-stage boot loader |

Rebuild it with `scripts/build-kernel-mac.sh` (inside Foxbat), then `scripts/build-mac-image.sh`.

## Before trying it

- Gravity calls the Air (J713) alpha and untested. Its installer with Air support isn't released, so it has to be built from source.
- It needs about 40 GB beside macOS, plus the installer's own free space. Root gets 28 GB; accounts get the rest, at least 8 GB.
- Back up first. The installer resizes macOS's partition and changes start-up security.

## Expected to be missing

- Graphics acceleration: the processor draws everything
- Speakers: left out until they can be protected from too much power
- Probably the camera, Touch ID and external screens

## How it differs from other Foxbats

- Chrome only works with 4 KB memory pages. `pages-4k` uses a Gravity kernel feature to give it those.
- ChromiumOS's sound server can't do that, so `any-page-size` changes its files.
- `mac-init` runs first. It finds the partitions, makes them full size on the first start, and unpacks Apple's firmware.
- The firmware's screen has no cursor, so the kernel draws one (`rootfs/usr/src/foxbat/simpledrm-cursor.h`).
