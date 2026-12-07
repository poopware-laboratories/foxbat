# Foxbat on a Mac

**Experimental, and not yet tried on a Mac.** The M4 kernel starts in QEMU with 16 KB pages, a firmware-only screen and a Mac-like disk. QEMU can't test Apple's keyboard, trackpad, SSD or Wi-Fi.

## Which Macs

| Macs | Through | Installer list |
|---|---|---|
| M4: MacBook Air, 14-inch MacBook Pro, Mac mini, iMac | Gravity Linux | `installer_data.json` |
| M1 and M2: all of them | Asahi Linux | `installer_data-asahi.json` |

M3, and the M4 Pro and Max, aren't listed yet. The M4 MacBook Air comes first; the M1 and M2 ones share its kernel and boot loader, which has their descriptions too.

## Profiles

[`rootfs/usr/share/foxbat/macs`](../rootfs/usr/share/foxbat/macs) has a line for each Mac. At the start, `mac-profile` asks the boot loader which one it's on, and sets:

- how many things to build at once, from the Mac's cores and memory
- whether there's a lid to close

It writes what it found to `/etc/foxbat/mac`. Moving the disk to another Mac sets it up again. A Mac without a profile still starts.

## What's ready

`out/mac/gravity-repository` is a package source for both installers:

| File | What it is |
|---|---|
| `installer_data*.json` | Two choices: ready-made apps with Hangar, or built from source |
| `os/foxbat-26.12.0-mac.zip` | Foxbat, its kernel and Gravity's second-stage boot loader |
| `boot/m1n1.bin` | Gravity's first-stage boot loader |

Rebuild it with `scripts/build-kernel-mac.sh` (inside Foxbat), then `scripts/build-mac-image.sh`.

## Before trying it

- Gravity calls the M4 Air (J713) alpha and untested. Its installer with Air support isn't released, so it has to be built from source.
- Pairing Asahi's installer with Gravity's boot loader is untested.
- It needs about 40 GB beside macOS, plus the installer's own free space. Root gets 28 GB; accounts get the rest, at least 8 GB.
- Back up first. The installer resizes macOS's partition and changes start-up security.

## Expected to be missing

- Graphics acceleration: the processor draws everything, even on an M1 or M2, where Asahi has a driver
- Speakers: left out until they can be protected from too much power
- Probably the camera, Touch ID and external screens

## How it differs from other Foxbats

- Chrome only works with 4 KB memory pages. `pages-4k` uses a Gravity kernel feature to give it those.
- ChromiumOS's sound server can't do that, so `any-page-size` changes its files.
- `mac-init` runs first. It finds the partitions, makes them full size on the first start, and unpacks Apple's firmware.
- The firmware's screen has no cursor, so the kernel draws one (`rootfs/usr/src/foxbat/simpledrm-cursor.h`).
