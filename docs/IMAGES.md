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

## Graphics on PCs

Foxbat uses Intel and AMD graphics chips, through Gentoo's Mesa. ChromiumOS's own can't. **It hasn't been tried on a real chip yet.** NVIDIA chips, very old Radeons and Intel chips that need the `xe` driver aren't used: the processor draws, on the screen the firmware set up. The installer always works that way.

If the chip doesn't work, Foxbat stops using it by itself:

- Before the desktop starts, `gpu-test` has the chip draw a picture, and looks whether it's right.
- If the desktop doesn't come up in two minutes, the computer restarts without the chip.
- If nobody signs in the first time, the screen may have stayed black, so turning the computer off and on starts it without the chip.

To choose yourself, hold Esc while the computer starts, and pick **without the graphics chip** or **trying the graphics chip again**. In a terminal, it's `sudo /usr/libexec/foxbat/graphics off`, or `on`.

## Graphics in UTM

UTM's usual display, `virtio-gpu-gl-pci`, can draw. Chrome refuses it, because it has one sample per pixel and OpenGL ES 3 needs four. So Foxbat loads `vm-graphics.c` into Chrome, which says it has four and has it use one. `gpu-test` tries this before the desktop starts, and the processor draws if it fails, if the desktop doesn't come up, or if nobody signed in the first time. To choose yourself: `sudo /usr/libexec/foxbat/graphics on`, or `off`, and restart.

## Testing an image

`scripts/test-image.py` installs an ISO in QEMU with nobody watching, starts what it installed, and waits for the sign-in screen. It types into the installer's debugging shell, so it works with older ISOs too.

    scripts/test-image.py foxbat-26.12.0-x86_64.iso test-out

`test-out` gets the serial logs, a picture of the screen every minute, and what was running at the end. The **Test** workflow does the same on GitHub for both kinds of computer, with the newest release or an Image run's ISO. On GitHub, x86-64 reaches the sign-in screen in a few minutes; ARM has to be emulated there, which takes much longer.

## What's missing

You can't build the ARM system from nothing: the first one was put together by hand. To make it repeatable:

- **Pin what goes in**, with checksums: the ChromiumOS image, Gentoo's stage3 and the list of packages. `x86-inside-vm.sh` already works this way, so ARM can follow it.
- **Keep copies.** Google deletes old public ChromiumOS builds.
- **Test more without a person:** `test-image.py` stops at the sign-in screen. Making an account, opening Chromium and Poopterm, and comparing pictures of the screen are next.
- **Check the licences** of everything in an image before publishing it.
