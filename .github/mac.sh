#!/bin/bash
# Runs on GitHub, as root, on an ARM computer. Makes Foxbat's package for Macs out of the last ISO for ARM and what's in this repository.
#   mac.sh mesa  FOXBAT.iso OUT                      builds OpenGL for Macs' graphics chips
#   mac.sh image FOXBAT.iso OUT.zip PARTS            PARTS: what the workflow's other jobs made (boot/, lib/modules/, mesa/, extra/)
set -euo pipefail
what=$1 old=$(realpath "$2") new=$(realpath -m "$3") here=$(cd "$(dirname "$0")/.." && pwd) parts=$(realpath -m "${4:-.}")
. "$here/.github/unpack.sh"
if [ "$what" = mesa ]; then
	in_ emaint sync -r gentoo >/dev/null
	cp "$here/scripts/build-mesa-mac.sh" "$R/usr/foxbat/"
	in_ bash /usr/foxbat/build-mesa-mac.sh
	mkdir -p "$new/media-libs"
	cp -r "$R"/usr/foxbat/tmp/mesa-mac/media-libs/{mesa,vulkan-loader} "$new/media-libs/"
	cp "$R/usr/foxbat/tmp/mesa-mac/package.use" "$new/"
	chmod -R a+rX "$new"
	exit
fi
rel=$(basename "$(echo "$parts"/lib/modules/*)"); base=$(ls "$R/usr/lib/modules"); [ "$(wc -w <<<"$base")" = 1 ]
echo "== Linux $rel"
cp -r "$parts/lib/modules/$rel" "$R/usr/lib/modules/"; mkdir -p "$R/boot" "$R/mnt/stateful_partition"
cp "$parts/boot/vmlinuz-$rel" "$R/boot/"; cp "$R/usr/share/foxbat/boot/vmlinuz" "$R/boot/vmlinuz-$base"
for d in $V; do umount "$R/var/$d"; done
mkdir -p "$W/state"; mount --bind "$W/state" "$R/mnt/stateful_partition"        # where changes go; it can't be inside what's copied
cp "$here"/scripts/{image,mac}-inside-vm.sh "$R/usr/foxbat/"
in_ env ONLY_SYSTEM=1 bash /usr/foxbat/image-inside-vm.sh "$version" "/boot/vmlinuz-$base" /
mkdir -p "$R/usr/foxbat/tmp/mesa-mac" "$R/usr/foxbat/tmp/extra"
cp -r "$parts/mesa/." "$R/usr/foxbat/tmp/mesa-mac/"; cp -r "$parts/extra/." "$R/usr/foxbat/tmp/extra/"
in_ bash /usr/foxbat/mac-inside-vm.sh "$rel"
M=$R/usr/foxbat/tmp/image/mac
# U-Boot as Gravity makes it often never starts on an M4 Mac, waiting for the built-in keyboard (see docs/MAC.md), so for now it leaves that keyboard alone.
for d in esp esp-source; do mkdir -p "$M/$d/m1n1"; cp "$here/mac/stage2-no-internal-keyboard.bin" "$M/$d/m1n1/boot.bin"; done
echo "== package"
for i in "$M"/*.img; do e2fsck -fn "$i"; done
stat -c '%n %s' "$M"/*.img
(cd "$M" && python3 -I - "$new" <<'P'
import os, sys, zipfile
with zipfile.ZipFile(sys.argv[1], "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
    for top, dirs, files in os.walk("."):
        dirs.sort()
        for f in sorted(files):
            p = os.path.join(top, f)
            i = zipfile.ZipInfo.from_file(p, os.path.normpath(p)); i.compress_type = zipfile.ZIP_DEFLATED
            with open(p, "rb") as src, z.open(i, "w", force_zip64=True) as dst:
                while b := src.read(1 << 20): dst.write(b)
P
)
ls -l "$new"
[ "$(stat -c %s "$new")" -lt 2147483648 ] || { echo "GitHub doesn't take files this big"; exit 1; }
