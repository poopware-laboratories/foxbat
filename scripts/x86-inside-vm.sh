#!/bin/bash
# Runs inside an ARM Foxbat. Puts an x86-64 Foxbat together from what this one has, Gentoo's packages for x86-64 and the same ChromiumOS for x86-64.
# Usage: x86-inside-vm.sh STEP...     Steps, in order: base packages chromiumos finish
# Needs, in /usr/foxbat/x86 (a disk with 30 GB of space):
#   stage3.tar.xz     Gentoo's stage3 for amd64, with OpenRC
#   cros/             the system partition of ChromiumOS's amd64-generic-vm-public image of the same build, mounted
#   kroot/            what build-kernel-x86.sh made
#   qemu-arm/         QEMU's qemu-x86_64, with the libraries it needs, and /qemu-arm as the place to look for them
#   files/            this repository's rootfs, overlay and brand folders
set -euo pipefail
readonly X=/usr/foxbat/x86 R=/usr/foxbat/x86/root
V="db/pkg db/repos cache/distfiles cache/binpkgs cache/binhost cache/edb lib/portage lib/gentoo lib/flatpak"
in_() { chroot $R /usr/bin/env -i HOME=/root TERM=dumb PATH=/usr/bin:/usr/sbin LANG=C.UTF-8 /bin/bash -c "source /etc/profile; export FEATURES='-sandbox -usersandbox -userpriv -userfetch -collision-protect -protect-owned -xattr -merge-wait' EMERGE_DEFAULT_OPTS= NOCOLOR=true; $*"; }
get() { in_ emerge --color=n --getbinpkg --jobs=6 --autounmask=y --autounmask-continue=y --autounmask-use=y --backtrack=50 "$@"; }

hold() {
	for d in proc sys dev; do mountpoint -q $R/$d || mount --rbind /$d $R/$d; mount --make-rslave $R/$d; done
	# Where Foxbat keeps Portage's data: see foxbat-portage.conf.
	for d in $V; do
		mkdir -p $R/var/$d $R/usr/foxbat/var/$d
		mountpoint -q $R/var/$d && continue
		[ -n "$(ls -A $R/usr/foxbat/var/$d)" ] || cp -a $R/var/$d/. $R/usr/foxbat/var/$d/
		mount --bind $R/usr/foxbat/var/$d $R/var/$d
	done
	rm -f $R/etc/resolv.conf; cp -L /etc/resolv.conf $R/etc/resolv.conf
	# QEMU may not know about extended attributes, and then Python mustn't try them.
	for d in $R/usr/lib/python3.*/site-packages; do echo "import os; [delattr(os, n) for n in ('listxattr', 'getxattr', 'setxattr', 'removexattr') if hasattr(os, n)]" > $d/zz-emulated.pth; done
	# Register QEMU for x86-64 programs. It's found inside the new system.
	mountpoint -q /proc/sys/fs/binfmt_misc || mount -t binfmt_misc binfmt_misc /proc/sys/fs/binfmt_misc
	[ -e /proc/sys/fs/binfmt_misc/qx86 ] || printf '%s' ':qx86:M::\x7fELF\x02\x01\x01\x00\x00\x00\x00\x00\x00\x00\x00\x00\x02\x00\x3e\x00:\xff\xff\xff\xff\xff\xfe\xfe\xfc\xff\xff\xff\xff\xff\xff\xff\xff\xfe\xff\xff\xff:/qemu-arm/qemu-x86_64:OC' > /proc/sys/fs/binfmt_misc/register
}
letgo() { for d in $V; do umount -l $R/var/$d 2>/dev/null || true; done; for d in dev sys proc; do umount -l $R/$d 2>/dev/null || true; done; }

files() {
	tar -C $X/files/rootfs -cf - . | tar -C $R --no-same-owner --keep-directory-symlink --no-overwrite-dir -xf -
	mkdir -p $R/usr/share/foxbat $R/var/db/repos/foxbat
	cp -r $X/files/brand $R/usr/share/foxbat/; sed -n 's/^VERSION = "\(.*\)"/\1/p' $X/files/brand/build.py | head -1 > $R/usr/share/foxbat/version
	cp -r $X/files/overlay/. $R/var/db/repos/foxbat/; chown -R 0:0 $R/usr/share/foxbat $R/var/db/repos/foxbat
}

base() {
	mkdir -p $R; tar -C $R --numeric-owner --xattrs -xJpf $X/stage3.tar.xz
	cp -a $X/qemu-arm $R/
	hold
	cp -a /var/db/repos/gentoo $R/var/db/repos/
	mkdir -p $R/usr/foxbat/tmp; chmod 1777 $R/usr/foxbat/tmp
	cp -a /etc/portage/{package.accept_keywords,package.mask,package.use,patches,repos.conf} $R/etc/portage/
	rm -f $R/etc/portage/package.accept_keywords/{foxbat-kernel,zz-autounmask} $R/etc/portage/package.use/zz-autounmask
	sed -i 's/~arm64$/~amd64/' $R/etc/portage/package.accept_keywords/*; echo '*/*::foxbat ~arm64 ~amd64' > $R/etc/portage/package.accept_keywords/foxbat-repo
	echo 'sys-boot/grub grub_platforms_efi-64' > $R/etc/portage/package.use/foxbat-grub
	echo 'sys-kernel/linux-firmware compress-zstd -initramfs' > $R/etc/portage/package.use/foxbat-firmware
	# ChromiumOS plays the sound.
	printf '%s\n' 'media-video/pipewire -sound-server -pulseaudio -echo-cancel -bluetooth -system-service' 'media-sound/pulseaudio-daemon -alsa-plugin -webrtc-aec -bluetooth' > $R/etc/portage/package.use/foxbat-sound
	sed -i '/pulseaudio-daemon/d' $R/etc/portage/package.use/foxbat-apps
	ln -sfn ../../var/db/repos/gentoo/profiles/default/linux/amd64/23.0/desktop $R/etc/portage/make.profile
	sed -e 's/aarch64-unknown-linux-gnu/x86_64-pc-linux-gnu/' -e '/^# Foxbat tuner: begin/,/^# Foxbat tuner: end/d' /etc/portage/make.conf > $R/etc/portage/make.conf
	sed 's#arm64/binpackages/23.0/arm64#amd64/binpackages/23.0/x86-64#' /etc/portage/binrepos.conf/gentoo.conf > $R/etc/portage/binrepos.conf/gentoo.conf; rm -f $R/etc/portage/binrepos.conf/gentoobinhost.conf
	files
	in_ getuto
}

packages() {
	hold; files
	get --update --deep --newuse --keep-going $(grep -vE "chromiumos|cowsay|xeyes|media-libs/mesa|gentoo-sources|poopterm|waydroid|sommelier|pahole|dev-lang/rust$" /var/lib/portage/world) sys-boot/grub dev-python/pillow gnome-base/librsvg dev-libs/libisoburn sys-kernel/linux-firmware
	# With Foxbat's patch. It needs a real x86-64 processor, so GitHub builds it: see .github/workflows/packages.yml. Put what comes out in glibc/.
	rm -rf $R/usr/foxbat/glibc; cp -r $X/glibc $R/usr/foxbat/; in_ "PKGDIR=/usr/foxbat/glibc emaint binhost --fix; PKGDIR=/usr/foxbat/glibc emerge --color=n --oneshot --nodeps --usepkgonly --getbinpkg=n --binpkg-respect-user-patches=n sys-libs/glibc"; rm -rf $R/usr/foxbat/glibc
	get dev-lang/rust-bin gui-wm/sommelier app-containers/waydroid x11-terms/poopterm
}

# Files of no package, that putting the first Foxbat together left in its settings.
OWN="etc/environment etc/fstab etc/hostname etc/init/openssh-server.conf etc/localtime etc/master.passwd etc/pam.d/sudo etc/pam.d/sudo-i etc/profile.d/cursor.sh etc/ssh etc/sudoers etc/sudoers.d etc/subuid etc/subgid etc/systemd/network/99-default.link
	etc/udev/rules.d/80-net-name-slot.rules etc/udev/rules.d/80-net-setup-link.rules etc/bash/bashrc.d/dev-install.sh etc/chromium etc/opt etc/daemon-store etc/hosts etc/nsswitch.conf"

# The same accounts as here. What belongs to one of Gentoo's accounts gets the number it has here.
accounts() {
	python3 -I - $R <<'P'
import os, sys
R = sys.argv[1]
read = lambda p: {l.split(":")[0]: l.rstrip("\n").split(":") for l in open(p) if ":" in l}
maps = []
for f in ("passwd", "group"):
    here, there = read(f"/etc/{f}"), read(f"{R}/etc/{f}")
    maps.append({int(v[2]): int(here[n][2]) for n, v in there.items() if n in here and v[2] != here[n][2]})
    extra = [":".join(v) for n, v in there.items() if n not in here and v[2] not in [h[2] for h in here.values()]]
    print(f, "moved:", maps[-1], "only there:", [n for n in there if n not in here])
    with open(f"{R}/etc/{f}.new", "w") as out:
        out.write("".join(":".join(v) + "\n" for v in here.values()) + "".join(e + "\n" for e in extra))
for top, dirs, files in os.walk(R):
    if os.path.ismount(top) and top != R:
        dirs[:] = []
        continue
    for n in dirs + files:
        p = os.path.join(top, n)
        st = os.lstat(p)
        u, g = maps[0].get(st.st_uid, st.st_uid), maps[1].get(st.st_gid, st.st_gid)
        if (u, g) != (st.st_uid, st.st_gid):
            os.chown(p, u, g, follow_symlinks=False)
            if not os.path.islink(p):
                os.chmod(p, st.st_mode & 0o7777)
for f in ("passwd", "group"):
    os.replace(f"{R}/etc/{f}.new", f"{R}/etc/{f}")
P
	cp -a /etc/shadow /etc/gshadow $R/etc/
}

chromiumos() {
	hold; files
	[ -e $X/accounts-done ] || { accounts; touch $X/accounts-done; }
	mkdir -p $R/usr/foxbat/chromiumos-system; mountpoint -q $R/usr/foxbat/chromiumos-system || mount --bind $X/cros $R/usr/foxbat/chromiumos-system
	for d in mnt/stateful_partition usr/local home media; do mkdir -p $R/$d; done
	e=$(ls $R/var/db/repos/foxbat/chromeos-base/chromiumos/*.ebuild | tail -n 1)
	sed -i '/MY_URI}\//d' "$e"; in_ ebuild "${e#"$R"}" manifest
	in_ "CONFIG_PROTECT='-*' emerge --color=n --usepkg=n --getbinpkg=n --nodeps chromeos-base/chromiumos"
	umount $R/usr/foxbat/chromiumos-system; rmdir $R/usr/foxbat/chromiumos-system
	cp $X/files/overlay/chromeos-base/chromiumos/*.ebuild $R/var/db/repos/foxbat/chromeos-base/chromiumos/; rm -f $R/var/db/repos/foxbat/chromeos-base/chromiumos/Manifest
}

finish() {
	hold; files
	for p in $OWN; do if [ -e /$p ] || [ -L /$p ]; then mkdir -p $R/"$(dirname $p)"; rsync -a --exclude 'ssh_host*' --exclude '._*' /$p $R/"$(dirname $p)"/; fi; done
	ln -sfn dash $R/usr/bin/sh
	for d in media mnt/stateful_partition usr/local usr/share/oem home/chronos home/root home/user home/.shadow; do mkdir -p $R/$d; done
	chown --reference=/home/chronos $R/home/chronos
	[ ! -L /postinst ] || cp -a /postinst $R/
	in_ /usr/bin/env-update --no-ldconfig >/dev/null
	in_ python3 -I /usr/libexec/foxbat/fix-libs; in_ ldconfig
	mkdir -p $R/usr/foxbat/update; in_ bash /usr/libexec/foxbat/setup
	in_ eselect news read --quiet all >/dev/null 2>&1 || true
	# Only English, as on ARM: all languages take 200 MB.
	cp /usr/lib/locale/locale-archive $R/usr/lib/locale/; echo 'en_US.UTF-8 UTF-8' > $R/etc/locale.gen
	# What programs may do without being root. It's kept in extended attributes.
	getcap -r /usr/bin /usr/libexec /usr/lib64 2>/dev/null | while read -r p caps; do [ ! -f $R$p ] || setcap "$caps" $R$p; done
	rsync -a --delete $X/kroot/lib/modules/ $R/usr/lib/modules/
	# Firmware for what no PC with a screen has
	(cd $R/lib/firmware && rm -rf netronome mellanox liquidio qcom qed cxgb4 dpaa2 mrvl/prestera ti ti-connectivity arm imx amlogic rockchip cavium myri10ge bnx2x libertas vpu)
	rm -f $R/etc/resolv.conf; ln -s /run/shill/resolv.conf $R/etc/resolv.conf
	echo "Programs that don't find their libraries:"
	in_ 'for f in /usr/bin/* /opt/google/chrome/chrome; do [ -f "$f" ] && [ ! -L "$f" ] || continue; m=$(LD_LIBRARY_PATH=/usr/lib64/chromeos ldd "$f" 2>&1 | grep "not found"); [ -z "$m" ] || echo "$f: $m"; done' | head -n 30
	letgo
	rm -rf $R/do.sh $R/usr/lib/python3.*/site-packages/zz-emulated.pth
	du -xsh $R
}

for step; do echo "== $step"; $step; done
echo "== done"
