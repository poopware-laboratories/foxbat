#!/bin/bash
# Runs inside Foxbat. Makes an install disk from the running system, without anything personal.
# Usage: image-inside-vm.sh VERSION KERNEL     Output: /usr/foxbat/tmp/image/foxbat.img
set -euo pipefail
version=$1 kernel=$2
W=/usr/foxbat/tmp/image
for m in "$W/all" "$W/low"; do umount -l "$m" 2>/dev/null || true; done
rm -rf "$W"; mkdir -p $W/{low,all}
mount --bind / $W/low                                # the root alone, without what is mounted on it
T=/mnt/stateful_partition/image-work; rm -rf $T; mkdir -p $T/{up,work}    # not inside the part being copied
mount -t overlay overlay -o "lowerdir=$W/low,upperdir=$T/up,workdir=$T/work" $W/all
trap 'umount -l $W/all $W/low; rm -rf /mnt/stateful_partition/image-work' EXIT
R=$W/all
echo "== removing what belongs to this computer"
rm -rf $R/root/{.ssh,.bash_history,.cargo,.config,.local,.cache,old-login-state,*.log,*.txt,ssh_host*} $R/usr/share/chromeos-ssh-config/keys
rm -rf $R/usr/foxbat/update $R/vendorfw
rm -rf $R/usr/foxbat/{log,bkm.sh,image-inside-vm.sh,mac-inside-vm.sh,log-*,*.log,em.sh,launch-secret,hangar-secret,wallpaper-tls.*,src,replaced,apps} $R/usr/foxbat/tmp/* $R/etc/skel/{Preferences,crostini.icons}
rm -rf $R/usr/foxbat/var/cache/{distfiles,binpkgs,binhost,edb}/* $R/usr/foxbat/var/lib/flatpak/* $R/usr/src/linux-* $R/usr/foxbat/waydroid/{data,waydroid.log,session.cfg}
rm -rf $R/var/{log,tmp,cache,spool}/* $R/tmp/* $R/home/* $R/mnt/stateful_partition/* $R/usr/local/* $R/etc/ssh/ssh_host* $R/etc/machine-id $R/boot/*
rm -f $R/etc/sudoers.d/*test* $R/etc/init/*.conf.new
find $R/usr $R/etc -xdev -name '._*' -type f -delete
sed -i '/^--\(ignore-certificate-errors-spki-list\|remote-debugging\|load-extension\)/d' $R/etc/chrome_dev.conf
mkdir -p $R/root/.config $R/usr/local $R/mnt/stateful_partition $R/mnt/target $R/boot/efi $R/usr/foxbat/tmp $R/var/{log,tmp,cache,spool}; chmod 1777 $R/usr/foxbat/tmp $R/var/tmp
# The kernel's source code goes; Portage should know.
rm -rf $R/usr/foxbat/var/db/pkg/sys-kernel/gentoo-sources-*; sed -i '/^sys-kernel\/gentoo-sources/d' $R/usr/foxbat/var/lib/portage/world
# Nobody signs in to this computer over the network. (Terminals use a local connection.)
cat > $R/etc/ssh/sshd_config.d/00-foxbat-local.conf <<'C'
ListenAddress 127.0.0.1
PermitRootLogin no
C
sed -i '/^[[:space:]]*\(ListenAddress\|PermitRootLogin\)/d' $R/etc/ssh/sshd_config
chmod 644 $R/etc/ssh/sshd_config.d/00-foxbat-local.conf
grep -qE '^(root|chronos):[^!*:]' $R/etc/shadow && { echo "an account has a password"; exit 1; }
rel=${kernel#*vmlinuz-}
for d in $R/lib/modules/*; do [ "${d##*/}" = "$rel" ] || rm -rf "$d"; done
echo "== boot files"
B=$R/usr/share/foxbat/boot; mkdir -p "$B"
cp "$kernel" "$B/vmlinuz"
mods="part_gpt part_msdos fat ext2 normal linux configfile echo test search search_label all_video efi_gop gfxterm font ls cat reboot halt sleep true"
grub-mkimage -O arm64-efi -p /foxbat -o "$B/BOOTAA64.EFI" $mods
echo "== compressing"
rm -f $W/root.squashfs
# SELinux labels are dropped: they are not right yet, and Foxbat does not enforce them.
mksquashfs $R $W/root.squashfs -noappend -comp zstd -Xcompression-level 15 -b 1M -xattrs-exclude '^security.selinux' -no-progress 2>&1 | grep -E "Filesystem size|Number of inodes|^FATAL" || true
test -s $W/root.squashfs
[ -n "${ONLY_SYSTEM:-}" ] && exit
echo "== disk"
esp=160 root=$(( ($(stat -c %s $W/root.squashfs) + 1048575) / 1048576 ))
truncate -s $(( esp + root + 4 ))M $W/foxbat.img
uuid=$(cat /proc/sys/kernel/random/uuid) start=$(( 1 + esp ))       # in MB
sgdisk -a 2048 -n 1:2048:+${esp}M -t 1:ef00 -c 1:FOXBAT-EFI -n 2:$(( start * 2048 )):+${root}M -t 2:8300 -c 2:FOXBAT-INSTALL -u 2:$uuid $W/foxbat.img
sgdisk -p $W/foxbat.img | tail -n 3
rm -f $W/esp.img; truncate -s ${esp}M $W/esp.img; mkfs.vfat -F 32 -n FOXBAT-EFI $W/esp.img >/dev/null
mkdir -p $W/esp; mount -o loop $W/esp.img $W/esp
mkdir -p $W/esp/EFI/BOOT $W/esp/foxbat
cp "$B/BOOTAA64.EFI" $W/esp/EFI/BOOT/; cp "$B/vmlinuz" $W/esp/foxbat/
cat > $W/esp/foxbat/grub.cfg <<C
set timeout_style=hidden
set timeout=1
menuentry "Install Foxbat $version" {
	linux /foxbat/vmlinuz root=PARTUUID=$uuid rootfstype=squashfs ro rootwait init=/usr/libexec/foxbat/installer/init console=ttyAMA0,115200 console=tty1 quiet loglevel=3 arm64.nopauth enforcing=0
}
C
umount $W/esp
dd if=$W/esp.img of=$W/foxbat.img bs=1M seek=1 conv=notrunc status=none
dd if=$W/root.squashfs of=$W/foxbat.img bs=1M seek=$start conv=notrunc status=none
ls -lh $W/foxbat.img
