#!/bin/bash
# Runs inside Foxbat, after image-inside-vm.sh. Makes what Gravity Linux's installer puts on a Mac.
# Usage: mac-inside-vm.sh KERNEL-RELEASE     Output: /usr/foxbat/tmp/image/mac/{root,state,oem}.img, esp/, esp-source/
set -euo pipefail
rel=$1 W=/usr/foxbat/tmp/image; M=$W/mac
test -s $W/root.squashfs
umount -l $W/sq $M/mnt 2>/dev/null || true
rm -rf $M; mkdir -p $M/{mnt,esp/EFI/BOOT,esp/foxbat} $W/sq
mount -o ro,loop $W/root.squashfs $W/sq
trap 'umount -Rl $M/mnt 2>/dev/null || true; umount -l $W/sq 2>/dev/null || true' EXIT
echo "== system"
used=$(du -sxm --apparent-size $W/sq | cut -f1); inodes=$(find $W/sq -xdev | wc -l)
truncate -s $(( used + inodes / 256 + 1400 ))M $M/root.img
mkfs.ext4 -qF -m 1 -N $(( inodes + 100000 )) -L FOXBAT $M/root.img
mount -o loop $M/root.img $M/mnt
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
echo "== graphics"
# Mesa that can use the graphics chips of Macs, from build-mesa-mac.sh. Portage keeps it, as Gentoo's can't.
P=/usr/foxbat/tmp/mesa-mac
test -n "$(ls $P/media-libs/mesa/*.gpkg.tar)"
for d in db/pkg db/repos cache/binpkgs cache/edb lib/portage lib/gentoo; do mkdir -p $R/var/$d $R/usr/foxbat/var/$d; mount --bind $R/usr/foxbat/var/$d $R/var/$d; done
for d in dev proc; do mount --rbind /$d $R/$d; mount --make-rslave $R/$d; done
mkdir -p $R/mnt/mesa; mount --bind $P $R/mnt/mesa
echo 'media-libs/mesa::foxbat **' > $R/etc/portage/package.accept_keywords/mesa-mac
mkdir -p $R/etc/portage/package.mask; echo 'media-libs/mesa::gentoo' > $R/etc/portage/package.mask/mesa-mac
cp $P/package.use $R/etc/portage/package.use/mesa-mac
portage() { chroot $R /usr/bin/env -i PATH=/usr/bin:/usr/sbin:/bin:/sbin HOME=/root PKGDIR=/mnt/mesa PORTAGE_TMPDIR=/usr/foxbat/tmp BINPKG_FORMAT=gpkg FEATURES="binpkg-multi-instance -mount-sandbox -sandbox -usersandbox -pid-sandbox -network-sandbox -ipc-sandbox" "$@"; }
portage emaint binhost --fix        # writes the list of what's there
portage emerge --color=n --oneshot --nodeps --usepkgonly --getbinpkg=n media-libs/vulkan-loader "media-libs/mesa::foxbat"
umount $R/mnt/mesa; rmdir $R/mnt/mesa
for d in db/pkg db/repos cache/binpkgs cache/edb lib/portage lib/gentoo; do umount $R/var/$d; done
umount -l $R/dev $R/proc
rm -rf $R/var/{cache,lib,db,tmp}/* $R/usr/foxbat/tmp/portage
# Chrome and the boot screen need ChromiumOS's libgbm, and installing Mesa put its own there.
ln -sfn libminigbm.so.1.0.0 $R/usr/lib64/libgbm.so.1; ln -sfn ../libminigbm.so.1.0.0 $R/usr/lib64/chromeos/libgbm.so.1
test -e $R/usr/lib64/libgbm.so.1; test -e $R/usr/lib64/chromeos/libgbm.so.1
# Chrome with that Mesa: see mac-graphics.
mkdir -p $R/usr/lib64/chromeos-gpu
for l in libEGL.so.1 libGLESv2.so.2 libdrm.so.2; do t=$(chroot $R readlink -f /usr/lib64/$l); test -e "$R$t"; ln -sfn "$t" $R/usr/lib64/chromeos-gpu/$l; done
missing=$(for l in $R/usr/lib64/{libEGL_mesa,libgallium,libvulkan_gravity,libvulkan_asahi,libvulkan}*.so*; do chroot $R ldd "${l#"$R"}"; done | grep 'not found' || true)
[ -z "$missing" ] || { echo "$missing"; exit 1; }
gcc -O2 -Wall -Wl,-z,max-page-size=65536 -o $R/usr/libexec/foxbat/gpu-test $R/usr/src/foxbat/gpu-test.c
test -x $R/usr/libexec/foxbat/mac-graphics; ls $R/lib/modules/$rel/kernel/drivers/gpu/drm/gravity/gravity.ko* >/dev/null
echo "== sound"
X=/usr/foxbat/tmp/extra
install -m 755 $X/beatdropd $R/usr/libexec/foxbat/beatdropd; chroot $R /usr/libexec/foxbat/beatdropd --help >/dev/null 2>&1
mkdir -p $R/usr/share/foxbat/mac; cp -r $X/share/. $R/usr/share/foxbat/mac/; chown -R 0:0 $R/usr/share/foxbat/mac $R/usr/libexec/foxbat/beatdropd
ls $R/lib/modules/$rel/kernel/sound/drivers/snd-aloop.ko* $R/lib/modules/$rel/kernel/sound/soc/apple/ >/dev/null
echo "== other"
files=$(for f in $R/usr/bin/cras $R/usr/bin/cras_test_client $R/usr/lib64/libcras.so* $R/usr/lib64/alsa-lib/*cras*; do [ -f "$f" ] && [ ! -L "$f" ] && echo "$f"; done)
/usr/libexec/foxbat/any-page-size $files
test -x $R/usr/libexec/foxbat/pages-4k; test -x $R/usr/libexec/foxbat/mac-init; test -x $R/usr/libexec/foxbat/mac-start-log; test -s $R/etc/init/foxbat-mac-start-log.conf; test -x $R/usr/libexec/foxbat/mac-profile; rm -f $R/etc/foxbat/{mac,device}; grep -q pages-4k $R/etc/init/ui.override
df -h $R | tail -n 1
fstrim $R || true
# A program that's still running in there, such as one Portage started, would keep writing to the picture after it's unmounted.
for p in /proc/[0-9]*; do case "$(readlink $p/root || true)" in $R|$R/*) echo "still running: $(tr '\0' ' ' < $p/cmdline)"; kill "${p#/proc/}" || true ;; esac; done
sync; umount $R; umount $W/sq; rm $W/root.squashfs
for _ in $(seq 30); do [ -n "$(losetup -j $M/root.img)" ] || break; sleep 1; done
[ -z "$(losetup -j $M/root.img)" ] || { echo "The picture of the system is still in use:"; losetup -j $M/root.img; grep -l loop /proc/[0-9]*/mounts | while read -r m; do grep -q "$(losetup -nO NAME -j $M/root.img)" "$m" && tr '\0' ' ' < "${m%/mounts}/cmdline" && echo; done; exit 1; }
e2fsck -fn $M/root.img
echo "== the rest"
truncate -s 16M $M/oem.img; mkfs.ext4 -qFL OEM $M/oem.img
truncate -s 64M $M/state.img; mkfs.ext4 -qFL FOXBAT-NEW $M/state.img        # the first start replaces it with one that fills its space
mods="part_gpt fat ext2 normal linux configfile echo test search search_label probe all_video efi_gop gfxterm font ls cat reboot halt sleep true"
grub-mkimage -O arm64-efi -p /foxbat -o $M/esp/EFI/BOOT/BOOTAA64.EFI $mods
cp /boot/vmlinuz-$rel $M/esp/foxbat/vmlinuz
cat > $M/esp/foxbat/grub.cfg <<'C'
# Shown at every start for now, as Foxbat on Macs is new: no key needs holding. (Holding Esc while the Mac starts stops U-Boot instead; "boot" carries on.)
set timeout_style=menu
set timeout=5
search --no-floppy --label FOXBAT --set=system
probe --set=id --part-uuid ($system)
# What happens while starting is written on the screen, over the logo, until the desktop draws. If Linux stops with an error, it stays there
# to be read, instead of the Mac restarting. It's also in foxbat/start-log.txt on this partition (see mac-start-log).
talk="ignore_loglevel earlycon=efifb keep_bootcon panic=0"
export talk
function start {
	linux /foxbat/vmlinuz root=PARTUUID=$id rw rootwait noresume init=/usr/libexec/foxbat/mac-init cros_efi cros_debug console=tty1 loglevel=4 enforcing=0 arm64.nopauth firmware_class.path=/vendorfw initramfs_async=0 $1
	if [ -f /vendorfw/firmware.cpio ]; then
		initrd /vendorfw/firmware.cpio
	fi
}
menuentry "Foxbat, showing what happens while it starts" {
	start "$talk"
}
menuentry "Foxbat, without the graphics chip" {
	start "$talk module_blacklist=gravity foxbat.graphics=off"
}
menuentry "Foxbat, quietly (restarts if Linux stops)" {
	start
}
# Which entry starts, without a keyboard: foxbat/choice.cfg on this partition, such as "set default=1" (counting from 0). macOS can write it.
if [ -f /foxbat/choice.cfg ]; then
	source /foxbat/choice.cfg
fi
C
echo ready > $M/esp/foxbat/apps
cp -r $M/esp $M/esp-source; echo source > $M/esp-source/foxbat/apps
du -h --apparent-size $M/*.img
