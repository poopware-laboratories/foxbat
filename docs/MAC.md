# Foxbat on a Mac

**Experimental, and not yet tried on a Mac.** QEMU can't test Apple's hardware. It uses [Gravity Linux](https://gravitylinux.org)'s kernel, graphics and speaker protection, which do work on M4 Macs, with Fedora.

## Install

For Macs with an M4 chip. **Back up first:** it makes macOS's part of the disk smaller, and if that goes wrong you can lose everything on the Mac. You need about 65 GB free (Foxbat takes at least 42 GB of it, and the installer works in the rest), power, and a second Mac in case this one stops starting.

In macOS's Terminal:

    curl -fsSL https://raw.githubusercontent.com/poopware-laboratories/foxbat/main/mac/install.sh | sh

It asks how much space Foxbat gets, shows what it will do, and starts only after you type `INSTALL`. Then shut down, hold the power button until **Loading startup options** appears, and choose **Foxbat** to finish. Run the command again to remove Foxbat.

Add `-s -- --demo` after `sh` for a pretend install that changes nothing.

It's a changed version of Gravity Linux's installer, made by `scripts/build-mac-installer.sh`. How it changes the disk is theirs, unchanged.

M1 and M2 Macs go through Asahi Linux's installer instead, with `scripts/install-mac.sh`. That's further from working. M3 isn't supported.

## Profiles

[`rootfs/usr/share/foxbat/macs`](../rootfs/usr/share/foxbat/macs) has a line for each Mac. At the start, `mac-profile` asks the boot loader which one it's on, and sets:

- how many things to build at once, from the Mac's cores and memory
- whether there's a lid to close

It writes what it found to `/etc/foxbat/mac`. Moving the disk to another Mac sets it up again. A Mac without a profile still starts.

## How it's made

The **Mac** workflow on GitHub builds the kernel, graphics and speaker protection, and puts them in the newest ARM release. Run it from the Actions page.

## What to expect

- Screen brightness can't be changed yet.
- Probably no camera, Touch ID or external screens.

## If it doesn't start

For now, Foxbat's menu shows for 5 seconds at every start, and Linux writes what it's doing over the logo until the desktop draws. If Linux stops with an error, the error stays on the screen instead of the Mac restarting: take a photo of it. **Foxbat, quietly** starts without the messages, and restarts if Linux stops.

- **No menu at all:** it stopped before Linux, in m1n1 or U-Boot. (Holding Esc while the Mac starts stops U-Boot at a `=>` prompt. Type `boot` to carry on.)
- **It stops with the graphics chip, but not without it:** the graphics driver is the problem.
- **Each start writes what happened to `foxbat/start-log.txt`** on Foxbat's EFI partition, for ten minutes; the start before it is in `previous-start-log.txt`. In macOS, `diskutil list` shows it as an `EFI` partition, probably named `EFI - FOXBA`, just before the Linux ones. Mount it with `sudo diskutil mount disk0sN` (N is its number there), and the log is in the `foxbat` folder of the volume that appears in `/Volumes`.

## If it stops on the logo before the menu

Sometimes U-Boot never starts: the logo stays, with no text over it. U-Boot starts the keyboard of an M4 Mac through a helper processor, and waits for it to say it's ready with no time limit, so this is the likely place. [`mac/stage2-no-internal-keyboard.bin`](../mac/stage2-no-internal-keyboard.bin) is `mac/stage2.bin` with one byte of U-Boot changed, so that it leaves that keyboard alone. Linux still uses it, but U-Boot and the menu don't: the menu starts the first entry on its own, and a USB keyboard works in it. To try it, put it in place of `m1n1/boot.bin` on Foxbat's EFI partition, after keeping the old one.

Without a keyboard in the menu, `foxbat/choice.cfg` on the EFI partition chooses the entry: `set default=1` for the second, without the graphics chip; delete the file for the first again.

## Trying a fix without installing again

At every start, Foxbat copies the files in `foxbat/overlay` on its EFI partition over the system, in the same folders: `foxbat/overlay/usr/libexec/foxbat/mac-start-log` replaces `/usr/libexec/foxbat/mac-start-log`. macOS can write there, so a fix can be tried by mounting the partition (as for the log, above) and copying it in. They're copied again at every start until they're deleted, and the start-up log lists them.

## Sound

The kernel keeps the speakers silent unless Gravity's `beatdropd` is watching how hot they get. ChromiumOS plays on a pretend sound card, and `beatdropd` plays that on the speakers, within the limits macOS has for them.

## Graphics

Foxbat has Gravity's driver for the graphics chip, and Gravity's version of Mesa, which draws with it. Both are **untested on a real Mac**.

Before the desktop starts, `mac-graphics` has the chip draw a picture in the screen's memory, and looks whether it's right. If not, the processor draws everything, as it would without the driver. The same happens if the desktop didn't come up the last time. To try again after that:

    sudo rm /etc/foxbat/graphics-off

If the Mac doesn't start, choose **Foxbat, without the graphics chip** from the menu.

The picture still goes through the firmware's basic screen, not Apple's display driver, which ChromiumOS can't draw on yet.

## How it differs from other Foxbats

- Chrome only works with 4 KB memory pages. `pages-4k` uses a Gravity kernel feature to give it those.
- ChromiumOS's sound server can't do that, so `any-page-size` changes its files.
- `mac-init` runs first. It finds the partitions, makes them full size on the first start, and unpacks Apple's firmware.
- The firmware's screen has no cursor, so the kernel draws one (`rootfs/usr/src/foxbat/simpledrm-cursor.h`).
- There's no `flashrom`: it looks for a Chromebook's firmware chip, and on an M4 Mac that stopped Linux as ChromiumOS started. The kernel doesn't let programs reach the hardware directly either (`/dev/mem`).
