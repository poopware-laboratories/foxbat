# Helping out

Bug reports from real computers are the most useful thing right now, above all from PCs and Macs. [Open an issue](../../issues/new/choose).

## Changing something

1. Start a Foxbat (see [How to install](README.md#how-to-install)).
2. Change the files here. `rootfs` is laid out as on the disk.
3. Put them in with `scripts/install-foxbat.sh`, and see that it works.
4. Open a pull request that says what changed and how you tried it.

## House style

- **Words on screen:** short, plain sentences. Say what happened and what to do about it.
- **Code:** small. Python and Bash, with only what comes with Gentoo.
- **Nothing personal:** no keys, passwords, or paths from your own computer.
- **Breaking things:** an update or a kernel that doesn't work must undo itself.

## What's where

| Folder | What's in it |
|---|---|
| [`rootfs`](rootfs) | Foxbat's own files, laid out as on the disk |
| [`overlay`](overlay) | Its Gentoo packages, including ChromiumOS as one |
| [`brand`](brand) | The name, logo, wallpapers and setup pages |
| [`scripts`](scripts) | Building kernels and images, and running them |

Desktop, Linux apps and system share one kernel: there's no virtual machine or container in between. Linux apps draw on the desktop through a small program called sommelier. ChromiumOS is a Gentoo package, so Portage knows every file in it.

## Building images

`scripts/build-image.sh` makes an ISO from a running Foxbat, and `scripts/build-mac-image.sh` makes the package for Macs. See [Images](docs/IMAGES.md), [Updates](docs/UPDATES.md) and [Foxbat on a Mac](docs/MAC.md).

To publish an update, change `VERSION` in `brand/build.py`, commit, then push a tag of the same number, such as `v26.12.1`. Foxbat computers offer it in Hangar.
