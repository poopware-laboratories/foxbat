#!/bin/bash
# Runs on GitHub, as root. Makes a new Foxbat ISO out of the last one and what's in this repository.
# Usage: image.sh OLD.iso NEW.iso     UPDATE=true also installs Gentoo's updates
set -euo pipefail
old=$(realpath "$1") new=$(realpath -m "$2") here=$(cd "$(dirname "$0")/.." && pwd)
. "$here/.github/unpack.sh"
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
