#!/bin/bash
# Runs inside Foxbat, after image-inside-vm.sh. Makes what Gravity Linux's installer puts on a Mac.
# Usage: mac-inside-vm.sh KERNEL-RELEASE     Output: /usr/foxbat/tmp/image/mac/{root,state,oem}.img, esp/, esp-source/
set -euo pipefail
rel=$1 W=/usr/foxbat/tmp/image; M=$W/mac
test -s $W/root.squashfs
umount -l $W/sq $M/mnt 2>/dev/null || true
rm -rf $M; mkdir -p $M/{mnt,esp/EFI/BOOT,esp/foxbat} $W/sq
mount -o ro,loop $W/root.squashfs $W/sq
trap 'umount -l $M/mnt $W/sq 2>/dev/null || true' EXIT
echo "== system"
used=$(du -sxm --apparent-size $W/sq | cut -f1); inodes=$(find $W/sq -xdev | wc -l)
truncate -s $(( used + inodes / 256 + 1400 ))M $M/root.img
mkfs.ext4 -qF -m 1 -N $(( inodes + 100000 )) -L FOXBAT $M/root.img
mount -o loop,discard $M/root.img $M/mnt
R=$M/mnt
cp -a $W/sq/. $R/
rm -rf $R/lib/modules/*; cp -a /lib/modules/$rel $R/lib/modules/; rm -f $R/lib/modules/$rel/{build,source}
cp /boot/vmlinuz-$rel $R/usr/share/foxbat/boot/vmlinuz
mkdir -p $R/etc/foxbat; echo ready > $R/etc/foxbat/apps
TARGET=$R python3 - <<'P'
import importlib.machinery, importlib.util, os, sys
sys.dont_write_bytecode = True
l = importlib.machinery.SourceFileLoader("install", "/usr/libexec/foxbat/installer/install"); m = importlib.util.module_from_spec(importlib.util.spec_from_loader("install", l)); l.exec_module(m)
m.TARGET = os.environ["TARGET"]; m.choose_apps("ready")
P
sed -i 's/^MAKEOPTS=.*/MAKEOPTS="-j8"/' $R/etc/portage/make.conf
files=$(for f in $R/usr/bin/cras $R/usr/bin/cras_test_client $R/usr/lib64/libcras.so* $R/usr/lib64/alsa-lib/*cras*; do [ -f "$f" ] && [ ! -L "$f" ] && echo "$f"; done)
/usr/libexec/foxbat/any-page-size $files
test -x $R/usr/libexec/foxbat/pages-4k; test -x $R/usr/libexec/foxbat/mac-init; test -x $R/usr/libexec/foxbat/mac-profile; rm -f $R/etc/foxbat/mac; grep -q pages-4k $R/etc/init/ui.override
df -h $R | tail -n 1
umount $R; umount $W/sq; rm $W/root.squashfs
e2fsck -fy $M/root.img >/dev/null || [ $? -le 1 ]
echo "== the rest"
truncate -s 16M $M/oem.img; mkfs.ext4 -qFL OEM $M/oem.img
truncate -s 64M $M/state.img; mkfs.ext4 -qFL FOXBAT-NEW $M/state.img        # the first start replaces it with one that fills its space
mods="part_gpt fat ext2 normal linux configfile echo test search search_label probe all_video efi_gop gfxterm font ls cat reboot halt sleep true"
grub-mkimage -O arm64-efi -p /foxbat -o $M/esp/EFI/BOOT/BOOTAA64.EFI $mods
cp /boot/vmlinuz-$rel $M/esp/foxbat/vmlinuz
cat > $M/esp/foxbat/grub.cfg <<'C'
# Hold Esc while starting to see this menu.
set timeout_style=hidden
set timeout=1
search --no-floppy --label FOXBAT --set=system
probe --set=id --part-uuid ($system)
function start {
	linux /foxbat/vmlinuz root=PARTUUID=$id rw rootwait noresume init=/usr/libexec/foxbat/mac-init cros_efi cros_debug console=tty1 loglevel=4 enforcing=0 arm64.nopauth firmware_class.path=/vendorfw initramfs_async=0 $1
	if [ -f /vendorfw/firmware.cpio ]; then
		initrd /vendorfw/firmware.cpio
	fi
}
menuentry "Foxbat" {
	start
}
menuentry "Foxbat, showing what happens while it starts" {
	start "loglevel=7 ignore_loglevel"
}
C
echo ready > $M/esp/foxbat/apps
cp -r $M/esp $M/esp-source; echo source > $M/esp-source/foxbat/apps
du -h --apparent-size $M/*.img
