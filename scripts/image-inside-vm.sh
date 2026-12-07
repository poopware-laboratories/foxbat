#!/bin/bash
# Runs inside Foxbat. Makes an install disc from the running system, without anything personal.
# Usage: image-inside-vm.sh VERSION KERNEL     Output: /usr/foxbat/tmp/image/foxbat.iso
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
echo "== ISO"
# Starts from a disc, a virtual disc, or a USB stick it was copied to as is.
I=$W/iso; rm -rf $I $W/ird; mkdir -p $I/foxbat $W/ird
mv $W/root.squashfs $I/foxbat/
cp "$B/vmlinuz" $I/foxbat/
gcc -static -O2 -Wall -o $W/ird/init $R/usr/src/foxbat/iso-init.c; strip $W/ird/init
cp /lib/modules/$rel/kernel/drivers/{cdrom/cdrom,scsi/sr_mod}.ko $W/ird/
mkdir $W/ird/dev; mknod $W/ird/dev/console c 5 1
(cd $W/ird && find . | cpio -o -H newc --quiet | gzip -9) > $I/foxbat/initrd
cat > $I/foxbat/grub.cfg <<C
set timeout_style=hidden
set timeout=1
menuentry "Install Foxbat $version" {
	linux /foxbat/vmlinuz console=ttyAMA0,115200 console=tty1 quiet loglevel=3 arm64.nopauth enforcing=0
	initrd /foxbat/initrd
}
C
printf 'search --no-floppy --file /foxbat/root.squashfs --set=root\nset prefix=($root)/foxbat\n' > $W/early.cfg
rm -f $W/esp.img; truncate -s 16M $W/esp.img; mkfs.vfat -n FOXBAT-EFI $W/esp.img >/dev/null
grub-mkimage -O arm64-efi -p /foxbat -c $W/early.cfg -o $W/BOOTAA64.EFI $mods iso9660
mkdir -p $W/esp; mount -o loop $W/esp.img $W/esp; mkdir -p $W/esp/EFI/BOOT; cp $W/BOOTAA64.EFI $W/esp/EFI/BOOT/; umount $W/esp
xorriso -as mkisofs -quiet -o $W/foxbat.iso -V FOXBAT -R -J -iso-level 3 -partition_offset 16 \
	-append_partition 2 C12A7328-F81F-11D2-BA4B-00A0C93EC93B $W/esp.img -appended_part_as_gpt \
	-e --interval:appended_partition_2:all:: -no-emul-boot $I
rm -rf $I
ls -lh $W/foxbat.iso
