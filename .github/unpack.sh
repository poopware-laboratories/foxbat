# Sourced by image.sh and mac.sh, on GitHub, as root. Unpacks a Foxbat ISO ($old) into $R, and puts what's in this repository into it.
# in_ COMMAND...    run something inside it
# Mount things where Ubuntu's services don't see them. They'd hold on to them, so that a picture of a disk keeps changing after it's unmounted.
[ -n "${FOXBAT_ALONE:-}" ] || FOXBAT_ALONE=1 exec unshare --mount --propagation private bash "$0" "$@"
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
