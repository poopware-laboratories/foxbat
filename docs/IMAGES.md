# Foxbat images

`scripts/build-image.sh` makes `out/images/foxbat-VERSION-ARCH.iso` from a running Foxbat, without its accounts, keys or passwords. It starts from UEFI, as a disc or copied to a USB stick, asks for a disk and how to get apps, and installs in a few minutes without the internet.

    scripts/try-image.sh out/images/foxbat-26.12.0-aarch64.iso test.qcow2

The ISO holds the whole system as one compressed file. A small program, `rootfs/usr/src/foxbat/iso-init.c`, finds the disc, opens that file and starts the installer. Android isn't on it: that downloads when you first open it.

## The one for PCs

It's put together on an ARM Foxbat, with the same build of ChromiumOS for x86-64 and Gentoo's ready-made packages. QEMU runs the few x86-64 programs that have to run.

1. Build QEMU's `qemu-x86_64`, and put it and its libraries in `/usr/foxbat/x86/qemu-arm`, on a disk with 30 GB of space.
2. Put the other things `scripts/x86-inside-vm.sh` lists at its top there too.
3. Build the kernel with `scripts/build-kernel-x86.sh`.
4. Run `x86-inside-vm.sh base packages chromiumos finish` inside Foxbat.
5. Run `scripts/build-image.sh x86_64`.

ChromiumOS's public build has no drivers for PCs' graphics chips, so the processor draws on the screen the firmware set up. Another choice in the start-up menu uses the chip.

## What's missing

You can't build the ARM system from nothing: the first one was put together by hand. To make it repeatable:

- **Pin what goes in**, with checksums: the ChromiumOS image, Gentoo's stage3 and the list of packages. `x86-inside-vm.sh` already works this way, so ARM can follow it.
- **Keep copies.** Google deletes old public ChromiumOS builds.
- **Test each image without a person:** install it, make an account, open Chromium and Poopterm, and compare pictures of the screen.
- **Check the licences** of everything in an image before publishing it.
