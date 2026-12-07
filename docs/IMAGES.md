# Foxbat images

## What works today

`scripts/build-image.sh` makes `out/images/foxbat-26.12.0-aarch64.iso` from the running Foxbat. It starts from UEFI, as a disc or copied to a USB stick, asks for a disk and how to get apps, and installs in a few minutes without the internet. Try it in QEMU:

    scripts/try-image.sh out/images/foxbat-26.12.0-aarch64.iso test.qcow2

The ISO holds the whole system as one compressed file. A small program, `rootfs/usr/src/foxbat/iso-init.c`, finds the disc, opens that file and starts the installer.

It's copied from the running system, without accounts, keys or passwords. The rest of this page is the plan for building from nothing, and for x86-64.

# The plan

One build script, two machine types, the same steps. Each release is `foxbat-YY.M.PATCH-<arch>` (for example `foxbat-26.12.0-x86_64.qcow2`).

## What comes out

| File | For |
|---|---|
| `foxbat-26.12.0-aarch64.qcow2` | QEMU on Apple Silicon, and other ARM hosts |
| `foxbat-26.12.0-aarch64.utm.zip` | The same disk as a ready-to-open UTM machine |
| `foxbat-26.12.0-x86_64.qcow2` | QEMU/KVM, virt-manager, Proxmox |
| `foxbat-26.12.0-x86_64.vmdk` | VirtualBox and VMware (converted from the qcow2) |
| `SHA256SUMS` | Checking downloads |

All are UEFI disks. Estimated size: 4-5 GB compressed, growing to at most 64 GB as you use it.

## Inputs (pinned in `images.lock`, with checksums)

| Input | aarch64 | x86-64 |
|---|---|---|
| ChromiumOS R161-16913.0.0 test image | `arm64-generic-vm-public` (1.5 GB) | `amd64-generic-vm-public` (1.7 GB) |
| Gentoo stage3 (OpenRC, merged /usr) | `arm64` | `amd64` |
| Ready-made Gentoo packages | arm64 binhost | amd64 binhost (better stocked) |

Both ChromiumOS images exist **at the same build number**, so Chrome's code, resources and Foxbat's patches match on both.

## Steps (`scripts/build-image.sh <arch>`)

1. **Fetch** the inputs and check them against `images.lock`.
2. **Lay out the disk:** 512 MB EFI, 24 GB Foxbat root, 39 GB for accounts. That replaces ChromiumOS's twelve partitions. Its 8 GB account partition is too small for real use.
3. **Merge** ChromiumOS and Gentoo into the root (today's `merge-inside-vm.sh`, parameterised by arch).
4. **Install packages:** a Portage set, `@foxbat`, listed in `overlay/sets/foxbat`.
5. **Add Foxbat:** `rootfs/`, the `overlay/` packages, the branding and the Chrome patches.
6. **Kernel:** `build-kernel.sh`, with a config per arch. Install it with systemd-boot on the EFI partition.
7. **Clean:** remove all accounts, SSH keys, the wallpaper key, launcher secret, machine id, logs, and download caches. Every install makes its own keys at first boot.
8. **Pack:** trim free space, `qemu-img convert -c`, then make the UTM and VMDK versions.
9. **Test:** boot the packed image with no outside kernel, create an account, open Chromium and Poopterm, run `emerge --pretend`, compare screenshots. A failed test means no release.

## Where it runs

- **aarch64:** on this Mac, at full speed.
- **x86-64:** **not** on this Mac. An M-series chip has to emulate x86, which is 10-20 times slower. Use a GitHub Actions x86 runner with KVM, or any x86 PC. ARM runners exist too, so later both can build there on every release tag.

## What differs on x86-64

| Thing | Change needed |
|---|---|
| `arm64.nopauth`, PL011 serial, `virt` machine | x86 equivalents: none, `ttyS0`, `q35` |
| Kernel config | Start from the amd64-generic config; `bzImage` instead of `Image` |
| `allow-syscalls` (iptables filter) | x86-64 syscall numbers |
| `/lib64` loader and library paths | Already `lib64` on both; recheck the ChromiumOS/Gentoo library split |
| Launcher icon and wallpaper patches | They search for patterns, so they should work as is; the script fails loudly if not |
| Poopterm, pointer driver, sommelier | Plain recompile |
| Android (Waydroid) | x86-64 Android image; needs no changes in Foxbat |

## Order of work

1. Root-only boot: systemd-boot + EFI on aarch64 (removes the outside kernel).
2. Turn today's hand-run steps into `build-image.sh`, and rebuild aarch64 from nothing. This proves the result is repeatable.
3. Accounts partition, cleaning, packing, boot test. **First aarch64 release.**
4. x86-64 kernel config and syscall list, built on an x86 machine. **First x86-64 release.**
5. Installer for real hardware, reusing the same root.

## Risks

- **Repeatability.** The current disk was built step by step and fixed along the way. Step 2 will turn up fixes that were never written down.
- **Public ChromiumOS builds disappear** from Google's archive over time. Keep our own copies of the two images.
- **Redistribution.** Before publishing, check the licences of everything in the image. ChromiumOS and Gentoo are fine; the Chromium and Google names and logos need care.
