#!/bin/bash
# Runs on GitHub, as root. Makes a new Foxbat ISO out of the last one and what's in this repository.
# Usage: image.sh OLD.iso NEW.iso     UPDATE=true also installs Gentoo's updates
set -euo pipefail
old=$(realpath "$1") new=$(realpath -m "$2") here=$(cd "$(dirname "$0")/.." && pwd)
W=${WORK:-/mnt/foxbat} R=$W/root
version=$(sed -n 's/^VERSION = "\([^"]*\)".*/\1/p' "$here/brand/build.py" | head -n 1)
echo "== unpacking"
mkdir -p "$W/iso"
mount -o loop,ro "$old" "$W/iso"
unsquashfs -no-progress -d "$R" "$W/iso/foxbat/root.squashfs" >/dev/null
umount "$W/iso"; rm -f "$old"                                # it's downloaded, and space is tight
for d in proc sys dev; do mount --rbind /$d "$R/$d"; mount --make-rslave "$R/$d"; done
mount -t tmpfs tmpfs "$R/run"; mount -t tmpfs tmpfs "$R/tmp"
V="db/pkg db/repos cache/distfiles cache/binpkgs cache/binhost cache/edb lib/portage lib/gentoo"
for d in $V; do mkdir -p "$R/var/$d" "$R/usr/foxbat/var/$d"; mount --bind "$R/usr/foxbat/var/$d" "$R/var/$d"; done
# The image has a link to a file that only a running Foxbat has.
mkdir -p "$R/run/shill"; cp -L /etc/resolv.conf "$R/run/shill/resolv.conf"
in_() { chroot "$R" /usr/bin/env -i HOME=/root TERM=dumb LANG=C.UTF-8 PATH=/usr/bin:/usr/sbin:/bin:/sbin "$@"; }
echo "== Foxbat's files"
tar -C "$here/rootfs" -cf - . | tar -C "$R" --no-same-owner --keep-directory-symlink --no-overwrite-dir -xf -
cp -r "$here/overlay/." "$R/var/db/repos/foxbat/"
mkdir -p "$R/usr/share/foxbat"; cp -r "$here/brand" "$R/usr/share/foxbat/"; echo "$version" > "$R/usr/share/foxbat/version"
chown -R 0:0 "$R/usr/share/foxbat" "$R/var/db/repos/foxbat"
mkdir -p "$R/usr/foxbat/update"; in_ bash /usr/libexec/foxbat/setup
if [ "${UPDATE:-}" = true ]; then
	echo "== Gentoo's updates"
	in_ emaint sync -r gentoo >/dev/null
	in_ env FEATURES="-sandbox -usersandbox -pid-sandbox -network-sandbox -ipc-sandbox" emerge --color=n --quiet-build=y --update --deep --changed-use --getbinpkg --with-bdeps=n \
		--keep-going --usepkg-exclude=sys-libs/glibc --getbinpkg-exclude=sys-libs/glibc @world
	in_ python3 -I /usr/libexec/foxbat/fix-libs; in_ ldconfig
fi
echo "== image"
rel=$(ls "$R/usr/lib/modules"); [ "$(wc -w <<<"$rel")" = 1 ]
mkdir -p "$R/boot" "$R/mnt/stateful_partition"; cp "$R/usr/share/foxbat/boot/vmlinuz" "$R/boot/vmlinuz-$rel"
for d in $V; do umount "$R/var/$d"; done
mkdir -p "$W/state"; mount --bind "$W/state" "$R/mnt/stateful_partition"        # where changes go; it can't be inside what's copied
cp "$here/scripts/image-inside-vm.sh" "$R/usr/foxbat/"
in_ bash /usr/foxbat/image-inside-vm.sh "$version" "/boot/vmlinuz-$rel" /
mv "$R/usr/foxbat/tmp/image/foxbat.iso" "$new"
umount -l "$R/mnt/stateful_partition" "$R/run" "$R/tmp" "$R/dev" "$R/sys" "$R/proc"
ls -lh "$new"
