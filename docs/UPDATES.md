# How Foxbat updates

Hangar's Updates page and `foxbat-update` do the same things.

| Part | Where from | When |
|---|---|---|
| Gentoo packages | Gentoo, ready-made or built here | Straight away |
| Flatpaks | Flathub | Straight away (Hangar only) |
| Poopterm | The newest version tag on its GitHub | Built straight away; the old one stays if it fails |
| ChromiumOS | Google's public builds | Prepared while you work, installed at the next restart |
| Foxbat's own files | The newest version tag of its GitHub repository, once that's public | Straight away; some need a restart |
| Kernel | Nowhere yet | With a new image |

## ChromiumOS

It's one Portage package, `chromeos-base/chromiumos`:

1. Download Google's newest public build (1.5 GB; needs 7 GB free).
2. Take its system. Where Gentoo has the same file, Gentoo's stays.
3. Make Foxbat's changes: name, icons, terminal, wallpapers. If one doesn't fit, or a library is missing, stop. Nothing has changed yet.
4. At the next restart, install it before the desktop starts, then restart again.
5. If the desktop doesn't come up, the next start but one puts the old version back.

`foxbat-update undo chromiumos` goes back by hand. `foxbat-update repair chromiumos` installs the same version again.

## Tested

- Reinstalling the current ChromiumOS this way, on two machines. Accounts and apps survived.
- The automatic fallback and `undo`, between two versions with the same contents.
- Building and installing Poopterm from its newest tag.
- Updating Foxbat's own files from a folder, forwards and back.
- Not yet: a ChromiumOS that's really newer, or Foxbat's files from GitHub.
