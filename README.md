<div align="center">

<img src="docs/images/logo.svg" width="140" alt="Foxbat's logo: an orange jet seen from above">

# Foxbat

**As easy as a Chromebook. As open as Linux.**

Foxbat is a free operating system for your computer. It looks and works like ChromeOS, but it runs any Linux app, and it doesn't need a Google account.

**[Download](https://github.com/poopware-laboratories/foxbat/releases)** · [How to install](#how-to-install) · [Which computers?](#which-computers) · [Questions](#questions)

<img src="docs/images/desktop.png" width="820" alt="Foxbat's desktop, with its pixel-art wallpaper of a jet over mountains at dusk">

</div>

## What you get

- **A simple desktop.** A taskbar, a launcher, a browser and your files, like on a Chromebook.
- **An app store.** Hangar has thousands of free apps, such as Firefox, LibreOffice and VLC.
- **Privacy.** Your account stays on your computer, and your files are encrypted with your password.
- **Android apps.** Open the Android app, and it sets itself up.
- **Room to tinker.** Underneath is [Gentoo](https://www.gentoo.org), a Linux system you can change completely. You never have to.

<table>
<tr>
<td width="50%"><img src="docs/images/hangar.png" alt="An app in Hangar, with buttons to install it from Flathub or compile it"><br><b>Hangar.</b> Flathub and Gentoo in one place.</td>
<td width="50%"><img src="docs/images/terminal.png" alt="Poopterm showing Foxbat's logo and system information"><br><b>Poopterm.</b> Our terminal. Fastfetch says hello.</td>
</tr>
<tr>
<td><img src="docs/images/launcher.png" alt="The launcher, showing Linux and Chromium apps together"><br><b>The launcher.</b> Linux apps, next to everything else.</td>
<td><img src="docs/images/files.png" alt="The Files app, showing the home folder"><br><b>Files.</b> Your home folder, the same one the terminal sees.</td>
</tr>
<tr>
<td><img src="docs/images/maintenance.png" alt="Maintenance, listing updates and kernels"><br><b>Maintenance.</b> Updates, kernels and check-ups.</td>
<td><img src="docs/images/installer.png" alt="Foxbat's installer"><br><b>The installer.</b> Four screens, and no internet needed.</td>
</tr>
</table>

## How to install

> [!WARNING]
> Foxbat is new, and **installing it erases the whole disk you choose**. Use a spare computer or a virtual machine.

1. **[Download](https://github.com/poopware-laboratories/foxbat/releases)** the file for your computer: `x86_64` for most PCs, `aarch64` for ARM.
2. **Copy it to a USB stick** with [balenaEtcher](https://etcher.balena.io).
3. **Turn off Secure Boot** in your computer's start-up settings, then start from the USB stick.
4. **Follow the installer.** Pick a disk and wait a few minutes.
5. **Restart**, choose a name and password, and you're in.

Just want to look around on a Mac with Apple silicon? Download the `aarch64` file and this repository, then:

```bash
brew install qemu
```

```bash
scripts/try-image.sh ~/Downloads/foxbat-26.12.0-aarch64.iso foxbat.qcow2
```

## Which computers?

| Computer | Does it work? |
|---|---|
| Virtual machine on an Apple silicon Mac | Yes. In UTM, Foxbat 26.12.0 needs **Display** set to `virtio-gpu-pci`; newer ones don't |
| PC with Intel or AMD | Experimental |
| Mac with M1, M2 or M4 | Experimental: see [Foxbat on a Mac](docs/MAC.md) |
| Other ARM computers | Maybe. Nobody has tried |

You need at least 24 GB of disk space.

## Getting around

| To | Do this |
|---|---|
| Get an app | Open **Hangar** |
| Update, or fix a problem | Open **Maintenance** |
| Open a terminal | Press <kbd>Ctrl</kbd> <kbd>Alt</kbd> <kbd>T</kbd> |

<details>
<summary><b>For people who like terminals</b></summary>

| Command | What it does |
|---|---|
| `foxbat install krita` | Installs an app, ready-made if possible |
| `foxbat compile krita` | Builds it on your computer instead |
| `foxbat update` | Updates everything except ChromiumOS |
| `foxbat doctor` | Finds and fixes problems |
| `foxbat kernel` | Shows and changes kernels |
| `foxbat tune` | Sets the compiler up for your processor (experimental) |
| `foxbat list` | Shows the apps you picked, from Gentoo and Flathub |
| `foxbat info` | Shows what your computer is and what it runs |
| `foxbat report` | Saves that and the logs to Downloads, to attach to a bug report |

<kbd>Tab</kbd> completes commands and app names. `emerge` works too, as on any Gentoo.

</details>

## Questions

**Is it ChromeOS?** It uses the same desktop, from the open-source ChromiumOS. Google doesn't make it or support it.

**Do I need to know Linux?** No.

**What doesn't work?** Signing in to Google, the camera, and a few leftover Google apps that do nothing. The [to-do list](TODO.md) has the rest.

**What if an update breaks it?** If the desktop doesn't start after a ChromiumOS update, the old version comes back by itself.

**Is it safe?** It's less locked down than ChromeOS. [Security](SECURITY.md) explains.

**How can I help?** Try it, and [tell us what broke](https://github.com/poopware-laboratories/foxbat/issues/new/choose). Developers, start with [Helping out](CONTRIBUTING.md).

## Thanks

Foxbat is built on [ChromiumOS](https://www.chromium.org/chromium-os/), [Gentoo](https://www.gentoo.org), [Asahi Linux](https://asahilinux.org), [Gravity Linux](https://github.com/GravityLinux), [Flathub](https://flathub.org) and [Waydroid](https://waydro.id), but isn't affiliated with any of them.

<div align="center"><sub>Made by Poopware Laboratories. Named after the MiG-25, which was also fast, heavy and put together in a hurry.</sub></div>
