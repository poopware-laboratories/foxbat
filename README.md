<div align="center">

<img src="docs/images/logo.svg" width="140" alt="Foxbat's logo: an orange jet seen from above">

# Foxbat

**Easy on top. Gentoo underneath.**

The ChromiumOS desktop and a full Gentoo system, as one operating system.<br>
No containers, no Google account.

[Try it](#try-it) · [What it runs on](#what-it-runs-on) · [Installing apps](#installing-apps) · [Building it](#building-it) · [Docs](#docs)

<img src="docs/images/desktop.png" width="820" alt="Foxbat's desktop, with its pixel-art wallpaper of a jet over mountains at dusk">

</div>

ChromeOS is the easiest desktop to live with, until you want to change something. Gentoo lets you change anything, if you can spare the weekend. Foxbat is both: you sign in to the desktop you already know how to use, open a terminal, and it's Gentoo.

## Why Foxbat

| | |
|---|---|
| **One system** | ChromeOS runs Linux in a virtual machine. Foxbat doesn't: Chromium and your Linux apps share one kernel, one set of files and one taskbar. |
| **Your computer, your account** | Accounts live on the computer, and each one's files are encrypted with its password. Nothing asks for a Google account. DuckDuckGo is the search engine. |
| **All of Portage** | `emerge` anything. Most packages come ready-made from Gentoo, so you rarely wait for a compiler, unless you want to. |
| **Hangar, the app store** | Thousands of Flatpaks and Gentoo packages behind one search box, and every update on one page. |
| **Android too** | Waydroid runs Android apps in a window. |
| **Hard to break** | A ChromiumOS update is tried at the next restart. If the desktop doesn't come up, the old version comes back by itself. |

<table>
<tr>
<td width="50%"><img src="docs/images/hangar.png" alt="Hangar, the app store"><br><b>Hangar.</b> Flathub and Gentoo in one place.</td>
<td width="50%"><img src="docs/images/terminal.png" alt="Poopterm showing Foxbat's logo and system information"><br><b>Poopterm.</b> Our terminal. Fastfetch says hello.</td>
</tr>
<tr>
<td><img src="docs/images/launcher.png" alt="The launcher, showing Linux and Chromium apps together"><br><b>The launcher.</b> Linux apps, next to everything else.</td>
<td><img src="docs/images/files.png" alt="The Files app, showing the home folder"><br><b>Files.</b> Your home folder, the same one the terminal sees.</td>
</tr>
</table>

## Try it

> [!IMPORTANT]
> Foxbat is young. Use it in a virtual machine, or on a computer with nothing on it you'd miss. The installer erases the disk you choose.

There are no downloads yet, so [build the ISO](#building-it) first. Then, on a Mac with Apple silicon and QEMU (`brew install qemu`):

```bash
scripts/try-image.sh out/images/foxbat-26.12.0-aarch64.iso foxbat.qcow2
```

1. Pick a disk, and how you want your apps: ready-made, or built from source.
2. Wait a few minutes. It doesn't need the internet.
3. Restart, choose a name and a password, and you're in.

To start it again later:

```bash
scripts/try-image.sh foxbat.qcow2
```

<div align="center"><img src="docs/images/installer.png" width="620" alt="Foxbat's installer"></div>

The ISO works as a disc or copied to a USB stick. It needs a 64-bit ARM machine that starts with UEFI, and a disk of at least 24 GB.

## What it runs on

| Machine | State |
|---|---|
| ARM virtual machine (QEMU) | **Works.** This is where Foxbat is made. |
| Other ARM computers with UEFI | Should start; nobody has tried |
| Macs with M4 | Experimental, through [Gravity Linux](https://github.com/GravityLinux). Not yet tried on a Mac. |
| Macs with M1 or M2 | Experimental, through [Asahi Linux](https://asahilinux.org). Not yet tried on a Mac. |
| Intel and AMD PCs | Not yet |

On a Mac, Foxbat finds out which model it's on and uses that model's [profile](rootfs/usr/share/foxbat/macs). See [Foxbat on a Mac](docs/MAC.md).

## Installing apps

Search in **Hangar**, or use the terminal:

```bash
sudo emerge --ask media-gfx/krita
```

Either way the app shows up in the launcher on its own, without restarting. If a package needs different USE flags, Foxbat sets them and carries on.

| To | Run |
|---|---|
| Update everything | Hangar's Updates page, or `sudo foxbat-update` |
| Undo a ChromiumOS update | `sudo foxbat-update undo chromiumos` |
| Open a terminal | <kbd>Ctrl</kbd> <kbd>Alt</kbd> <kbd>T</kbd> |
| Stop fastfetch saying hello | `touch ~/.hushlogin` |

## How it works

```mermaid
flowchart TB
    A["<b>Desktop</b><br>Ash and Chromium, from ChromiumOS"] --> S
    B["<b>Linux apps</b><br>from Portage and Flathub"] -->|sommelier| A
    S["<b>System</b><br>Gentoo's libraries and tools, ChromiumOS's start-up and encryption"] --> K["<b>Kernel</b><br>Gentoo's"]
```

- **ChromiumOS is a Gentoo package**, `chromeos-base/chromiumos`. Portage knows every file in it.
- **Linux apps are ordinary windows.** They draw straight to the desktop, through a small proxy called sommelier.
- **The Google parts are gone or switched off**: accounts, enrolment, phones, usage reports.

## What doesn't work yet

- Graphics acceleration: the processor draws everything.
- "Apps & games" and Screencast are still in the launcher. They need Google, so they do nothing useful.
- Signing in to Google, Nearby Share and Phone Hub. They depend on Google's private keys and services.
- Removing an app leaves its icon until you right-click it and choose Uninstall.

The rest is on the [to-do list](TODO.md).

## Building it

The ISO is made from a running Foxbat, which `scripts/run-foxbat.sh` starts:

| Command | What it does |
|---|---|
| `scripts/install-foxbat.sh` | Puts the files in this repository into the running Foxbat |
| `scripts/apply-branding.sh` | Puts in the name, logo and wallpapers |
| `scripts/build-image.sh` | Makes the ISO |
| `scripts/build-mac-image.sh` | Makes the package for Macs |

> [!NOTE]
> You can't yet build Foxbat from this repository alone. The first one was put together by hand; [making that repeatable](docs/IMAGES.md) is the plan.

| Folder | What's in it |
|---|---|
| [`rootfs`](rootfs) | Foxbat's own files, laid out as on the disk |
| [`overlay`](overlay) | Its Gentoo packages, including ChromiumOS as one |
| [`brand`](brand) | The name, logo, wallpapers and setup pages |
| [`scripts`](scripts) | Building kernels and images, and running them |

### Publishing an update

Change `VERSION` in `brand/build.py`, commit, then push a tag of the same number, such as `v26.12.1`. Foxbat computers offer it in Hangar. This needs the repository to be public.

## Docs

- [How Foxbat updates](docs/UPDATES.md)
- [Images, and the plan for them](docs/IMAGES.md)
- [Foxbat on a Mac](docs/MAC.md)
- [To-do list](TODO.md)

## Thanks

Foxbat stands on [ChromiumOS](https://www.chromium.org/chromium-os/), [Gentoo](https://www.gentoo.org), [Asahi Linux](https://asahilinux.org), [Gravity Linux](https://github.com/GravityLinux), [Flathub](https://flathub.org) and [Waydroid](https://waydro.id). It isn't affiliated with any of them, or with Google.

Foxbat's own code doesn't have a licence yet. What it's built from keeps its own.

<div align="center"><sub>Made by Poopware Laboratories. Named after the MiG-25, which was also fast, heavy and put together in a hurry.</sub></div>
