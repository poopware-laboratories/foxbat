#!/bin/bash
# Runs inside Foxbat. Makes an install disc from the running system, without anything personal.
# Usage: image-inside-vm.sh VERSION KERNEL [ROOT]     ROOT: another Foxbat's folder, such as the x86-64 one. Output: /usr/foxbat/tmp/image/foxbat.iso
set -euo pipefail
version=$1 kernel=$2 from=${3:-/}
W=/usr/foxbat/tmp/image
for m in "$W/all" "$W/low"; do umount -l "$m" 2>/dev/null || true; done
rm -rf "$W"; mkdir -p $W/{low,all}
mount --bind "$from" $W/low                                # the root alone, without what is mounted on it
T=/mnt/stateful_partition/image-work; rm -rf $T; mkdir -p $T/{up,work}    # not inside the part being copied
mount -t overlay overlay -o "lowerdir=$W/low,upperdir=$T/up,workdir=$T/work" $W/all
trap 'umount -l $W/all $W/low; rm -rf /mnt/stateful_partition/image-work' EXIT
R=$W/all
echo "== removing what belongs to this computer"
rm -rf $R/root/{.ssh,.bash_history,.cargo,.config,.local,.cache,old-login-state,*.log,*.txt,ssh_host*} $R/usr/share/chromeos-ssh-config/keys
rm -rf $R/usr/foxbat/update $R/vendorfw $R/qemu-arm
rm -rf $R/usr/foxbat/{log,*.sh,log-*,*.log,config-*,pkgs-before,launch-secret,hangar-secret,wallpaper-tls.*,src,replaced,apps,build,gpu,x86} $R/usr/foxbat/tmp/* $R/etc/skel/{Preferences,crostini.icons}
rm -rf $R/usr/foxbat/var/cache/{distfiles,binpkgs,binhost,edb}/* $R/usr/foxbat/var/lib/flatpak/* $R/usr/src/linux-* $R/usr/foxbat/waydroid/*
rm -rf $R/var/{log,tmp,cache,spool}/* $R/tmp/* $R/home/* $R/mnt/stateful_partition/* $R/usr/local/* $R/etc/ssh/ssh_host* $R/etc/machine-id $R/boot/*
rm -f $R/etc/sudoers.d/*test* $R/etc/init/*.conf.new
find $R/usr $R/etc -xdev -name '._*' -type f -delete
sed -i '/^--\(ignore-certificate-errors-spki-list\|remote-debugging\|load-extension\)/d' $R/etc/chrome_dev.conf
mkdir -p $R/root/.config $R/usr/local $R/mnt/stateful_partition $R/mnt/target $R/boot/efi $R/usr/foxbat/tmp $R/var/{log,tmp,cache,spool}; chmod 1777 $R/usr/foxbat/tmp $R/var/tmp
# Packages that only building needed
if [ -n "${DROP:-}" ]; then
	for d in proc dev; do mount --rbind /$d $R/$d; mount --make-rslave $R/$d; done
	for d in db/pkg lib/portage db/repos; do mkdir -p $R/var/$d; mount --bind $R/usr/foxbat/var/$d $R/var/$d; done
	chroot $R /usr/bin/env -i PATH=/usr/bin:/usr/sbin HOME=/root PORTAGE_TMPDIR=/usr/foxbat/tmp FEATURES="-sandbox -usersandbox -preserve-libs" CLEAN_DELAY=0 emerge --color=n -q --rage-clean $DROP
	umount -l $R/var/{db/pkg,lib/portage,db/repos} $R/{dev,proc}
	rm -rf $R/usr/foxbat/tmp/* $R/var/{log,tmp,cache}/*
fi
# GitHub takes files up to 2 GB. Without what few people need, and Portage can get again:
if [ "$from" != / ]; then
	rm -rf $R/usr/lib/go $R/usr/foxbat/var/db/pkg/dev-lang/go-* $R/opt/rust-bin-* $R/usr/foxbat/var/db/pkg/dev-lang/rust-bin-* $R/usr/share/doc/* $R/usr/share/sgml $R/usr/lib64/libQt6*.a
	sed -i '/^dev-lang\/rust/d' $R/usr/foxbat/var/lib/portage/world
	(cd $R/usr/lib/firmware && rm -rf nvidia intel/vpu intel/ipu intel/ish qcom qca/*.old mediatek/mt8* mediatek/mt798[168]* mediatek/mt799* mediatek/vpu* mediatek/sof* ath11k/{IPQ,QCN}* ath12k/{IPQ,QCN}* ath10k/QCA{99X0,9984,9888,4019}* mrvl liquidio dpaa2 ueagle-atm s5p* sdw* cnm ivsc amphion nxp airoha inside-secure powervr tiinit* a300* a[456]30* vsc mtk*)
fi
# The kernel's source code goes; Portage should know.
rm -rf $R/usr/foxbat/var/db/pkg/sys-kernel/gentoo-sources-*; sed -i '/^\(sys-kernel\/gentoo-sources\|games-misc\/cowsay\)/d' $R/usr/foxbat/var/lib/portage/world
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
case "$(file -bL "$R/usr/bin/bash")" in
	*x86-64*) target=x86_64-efi efi=BOOTX64.EFI args="console=tty1" safe=" $(grep -o 'modprobe.blacklist=[^"]*' $R/usr/libexec/foxbat/installer/install)" ;;
	*) target=arm64-efi efi=BOOTAA64.EFI args="console=ttyAMA0,115200 console=tty1 arm64.nopauth" safe='' ;;
esac
grub=$(dirname "$(ls $R/usr/lib*/grub/$target/moddep.lst)")
mods="part_gpt part_msdos fat ext2 normal linux configfile echo test search search_label all_video efi_gop gfxterm font ls cat reboot halt sleep true loadenv"
grub-mkimage -O $target -d "$grub" -p /foxbat -o "$B/$efi" $mods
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
if [ "$from" = / ]; then gcc -static -O2 -o $W/ird/init $R/usr/src/foxbat/iso-init.c
else
	cp $R/usr/src/foxbat/iso-init.c "$from/usr/foxbat/tmp/"
	chroot "$from" /usr/bin/env -i PATH=/usr/bin:/usr/sbin TMPDIR=/usr/foxbat/tmp gcc -static -O2 -o /usr/foxbat/tmp/iso-init /usr/foxbat/tmp/iso-init.c
	mv "$from/usr/foxbat/tmp/iso-init" $W/ird/init; rm "$from/usr/foxbat/tmp/iso-init.c"
fi
test -s $W/ird/init
chmod 755 $W/ird/init
for m in cdrom/cdrom scsi/sr_mod; do cp $R/lib/modules/$rel/kernel/drivers/$m.ko $W/ird/ 2>/dev/null || true; done        # built in, on x86-64
mkdir $W/ird/dev; mknod $W/ird/dev/console c 5 1
(cd $W/ird && find . | cpio -o -H newc --quiet | gzip -9) > $I/foxbat/initrd
entry() { printf 'menuentry "%s" {\n\tlinux /foxbat/vmlinuz %s enforcing=0\n\tinitrd /foxbat/initrd\n}\n' "$1" "$2"; }
{
	if [ -n "$safe" ]; then printf 'set timeout=5\n'; else printf 'set timeout_style=hidden\nset timeout=1\n'; fi
	entry "Install Foxbat $version" "$args quiet loglevel=3$safe"
	[ -z "$safe" ] || entry "Install Foxbat $version, using the graphics chip (experimental)" "$args quiet loglevel=3"
	entry "Install Foxbat $version, showing what happens" "$args loglevel=7$safe"
} > $I/foxbat/grub.cfg
printf 'search --no-floppy --file /foxbat/root.squashfs --set=root\nset prefix=($root)/foxbat\n' > $W/early.cfg
rm -f $W/esp.img; truncate -s 16M $W/esp.img; mkfs.vfat -n FOXBAT-EFI $W/esp.img >/dev/null
grub-mkimage -O $target -d "$grub" -p /foxbat -c $W/early.cfg -o $W/$efi $mods iso9660
mkdir -p $W/esp; mount -o loop $W/esp.img $W/esp; mkdir -p $W/esp/EFI/BOOT; cp $W/$efi $W/esp/EFI/BOOT/; umount $W/esp
xorriso -as mkisofs -quiet -o $W/foxbat.iso -V FOXBAT -R -J -iso-level 3 -partition_offset 16 \
	-append_partition 2 C12A7328-F81F-11D2-BA4B-00A0C93EC93B $W/esp.img -appended_part_as_gpt \
	-e --interval:appended_partition_2:all:: -no-emul-boot $I
rm -rf $I
ls -lh $W/foxbat.iso
