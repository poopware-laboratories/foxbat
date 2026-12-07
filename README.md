# Foxbat

ChromiumOS's desktop and Gentoo as one operating system: Portage for packages, native Linux apps, and local accounts.

Early days. It runs in QEMU on Apple silicon. There's a package for the M4 MacBook Air, not yet tried on one.

| Folder | What's in it |
|---|---|
| `rootfs` | Foxbat's own files, laid out as on the disk |
| `overlay` | Its Gentoo packages, including ChromiumOS as one |
| `brand` | The name, logo, wallpaper and setup pages |
| `scripts` | Building kernels and images, and running them in QEMU |
| `docs` | [Updates](docs/UPDATES.md), [images](docs/IMAGES.md), [Mac](docs/MAC.md) |

## Publishing an update

Change `VERSION` in `brand/build.py`, commit, then push a tag of the same number, such as `v26.12.1`. Foxbat computers offer it in Hangar and `foxbat-update`. This needs the repository to be public.
