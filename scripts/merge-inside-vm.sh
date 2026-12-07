#!/bin/bash
# Runs inside the VM, booted from slot A. Builds the single merged Foxbat root:
#   $1 = Gentoo stage3 filesystem (block device), $2 = destination partition
set -euo pipefail
SRC=$1 DST=$2
B=/mnt/stateful_partition/mg; mkdir -p $B/g $B/r $B/c
umount -R $B/r $B/g $B/c 2>/dev/null || true
mkfs.ext4 -qF -L FOXBAT "$DST"
mount -o ro "$SRC" $B/g; mount -o exec,suid,dev "$DST" $B/r
mount --bind / $B/c                       # ChromiumOS root without its mounts
R=$B/r C=$B/c

echo "== Gentoo base"
cp -a --no-preserve=context $B/g/. $R/ 2>/dev/null || cp -a $B/g/. $R/
rm -rf "$R/lost+found"; test -x $R/usr/bin/emerge; du -xsh $R | cut -f1

echo "== ChromiumOS on top, Gentoo wins on overlap"
# ChromiumOS has split /usr, Gentoo merged /usr. Real files go first so that
# compatibility symlinks such as /usr/bin/x -> /bin/x cannot shadow them.
put() { # src dst
  [ -d "$C$1" ] || return 0
  mkdir -p "$R$2"
  rsync -aH --numeric-ids --ignore-existing --no-links --keep-dirlinks "${@:3}" "$C$1/" "$R$2/" >/dev/null 2>$B/err || { grep -v 'skipping non-regular' $B/err | tail -3; true; }
}
putl() {
  [ -d "$C$1" ] || return 0
  rsync -a --numeric-ids --ignore-existing --keep-dirlinks "${@:3}" "$C$1/" "$R$2/" >/dev/null 2>&1 || true
}
for fn in put putl; do
  for d in /bin /sbin /usr/sbin /usr/bin; do $fn $d /usr/bin; done
  $fn /lib64 /usr/lib64; $fn /usr/lib64 /usr/lib64
  $fn /lib /usr/lib;     $fn /usr/lib /usr/lib
  $fn /usr /usr --exclude=/bin --exclude=/sbin --exclude=/lib --exclude=/lib64 --exclude=/local
  for d in /etc /opt /root /home /media /mnt /var; do $fn $d $d; done
done
# top-level directories ChromiumOS expects
for d in $(cd $C && ls -A); do
  case $d in bin|sbin|lib|lib64|usr|lost+found) continue;; esac
  [ -e "$R/$d" ] || [ -L "$R/$d" ] || cp -a --no-preserve=context "$C/$d" "$R/$d" 2>/dev/null || cp -a "$C/$d" "$R/$d"
done
mkdir -p $R/usr/local $R/home $R/mnt/stateful_partition

echo "== ChromiumOS wins for startup and login"
win() { for f in "$@"; do s=$C$f; [ -e "$s" ] || [ -L "$s" ] || continue
  t=$(echo "$f" | sed -E 's#^/(usr/)?s?bin/#/usr/bin/#'); rm -rf "$R$t"; cp -a "$s" "$R$t"; done; }
win /sbin/init /sbin/telinit /sbin/reboot /sbin/shutdown /sbin/poweroff /sbin/halt /sbin/runlevel
win /etc/pam.d /etc/ssh /etc/nsswitch.conf /etc/lsb-release /etc/issue /etc/hosts /etc/localtime /etc/resolv.conf /etc/mtab /etc/fstab

echo "== accounts"
python3 - $C $R <<'P'
import sys
C,R=sys.argv[1:]
for f in ('passwd','group'):
    c=[l for l in open(f'{C}/etc/{f}').read().splitlines() if l]
    g=[l for l in open(f'{R}/etc/{f}').read().splitlines() if l]
    names={l.split(':')[0] for l in c}; ids={l.split(':')[2] for l in c}
    out=list(c)
    for l in g:
        n,i=l.split(':')[0],l.split(':')[2]
        if n in names:
            old=[x for x in c if x.split(':')[0]==n][0].split(':')[2]
            if old!=i: print(f'  {f}: {n} Gentoo id {i}, using ChromiumOS id {old}')
            continue
        if i in ids: print(f'  {f}: id {i} of {n} already taken')
        out.append(l)
    open(f'{R}/etc/{f}','w').write('\n'.join(out)+'\n')
s=[l for l in open(f'{C}/etc/shadow').read().splitlines() if l] ; sn={l.split(':')[0] for l in s}
for l in open(f'{R}/etc/shadow').read().splitlines():
    if l and l.split(':')[0] not in sn: s.append(l)
open(f'{R}/etc/shadow','w').write('\n'.join(s)+'\n')
P

echo "== Portage state"
# ChromiumOS mounts its own encrypted, noexec /var at boot, so Portage's data
# lives in /usr/foxbat and a boot job binds it into /var.
mkdir -p $R/usr/foxbat/var/{db,cache,lib} $R/usr/foxbat/tmp
for d in db/pkg db/repos cache/distfiles cache/binpkgs cache/edb lib/portage lib/gentoo; do
  mkdir -p "$R/usr/foxbat/var/$(dirname $d)"
  if [ -e "$R/var/$d" ] && [ ! -e "$R/usr/foxbat/var/$d" ]; then mv "$R/var/$d" "$R/usr/foxbat/var/$d"; fi
  mkdir -p "$R/usr/foxbat/var/$d" "$R/var/$d"
done
chmod 1777 $R/usr/foxbat/tmp
grep -q '^PORTAGE_TMPDIR' $R/etc/portage/make.conf || echo 'PORTAGE_TMPDIR="/usr/foxbat/tmp"' >> $R/etc/portage/make.conf
cat > $R/etc/init/foxbat-portage.conf <<'J'
description "Bind Portage's data into /var"
start on started boot-services
task
script
  for d in db/pkg db/repos cache/distfiles cache/binpkgs cache/edb lib/portage lib/gentoo lib/flatpak; do
    mkdir -p "/var/$d" "/usr/foxbat/var/$d"
    mount --bind "/usr/foxbat/var/$d" "/var/$d"
  done
end script
J
cat > $R/etc/os-release <<'J'
NAME=Foxbat
PRETTY_NAME="Foxbat 0.1"
ID=foxbat
ID_LIKE="gentoo chromiumos"
VERSION=0.1
VERSION_ID=0.1
J

echo "== make both halves agree"
# ChromiumOS boot scripts are written for dash; bash breaks trunksd and login.
ln -sfn dash $R/usr/bin/sh
# Gentoo must not rename eth0 while shill is using it.
mkdir -p $R/etc/udev/rules.d $R/etc/systemd/network
for f in 80-net-setup-link.rules 80-net-name-slot.rules; do ln -sfn /dev/null $R/etc/udev/rules.d/$f; done
ln -sfn /dev/null $R/etc/systemd/network/99-default.link
ln -sfn /run/shill/resolv.conf $R/etc/resolv.conf
# Gentoo's Portage, not the old copy in /usr/local.
rm -f $R/etc/env.d/99devinstall
sed -i 's#^PATH=.*#PATH=/usr/bin:/usr/sbin:/bin:/sbin:/usr/local/bin:/usr/local/sbin#' $R/etc/environment
# Gentoo's sshd needs /var/empty, which is hidden by ChromiumOS's /var.
sed -i 's#exec "${path}" -D ${SSHD_ARGS}#mkdir -p /var/empty; chown 0:0 /var/empty; chmod 755 /var/empty; exec "${path}" -D ${SSHD_ARGS}#' $R/etc/init/openssh-server.conf
cat > $R/etc/init/foxbat-portage-stop.conf <<'J'
description "Release Portage's /var mounts so shutdown can unmount /var"
start on starting halt or starting reboot
task
script
  for d in lib/flatpak lib/gentoo lib/portage cache/edb cache/binpkgs cache/distfiles db/repos db/pkg; do
    umount -l "/var/$d" || true
  done
end script
J
chroot $R /usr/bin/env -i PATH=/usr/bin /usr/bin/env-update --no-ldconfig || true
chroot $R /usr/bin/ldconfig 2>&1 | tail -3
sync
echo "== unresolved libraries in ChromiumOS programs"
chroot $R /usr/bin/env -i PATH=/usr/bin /bin/bash -c 'for f in /usr/bin/* /opt/google/chrome/chrome /usr/lib64/*.so.*; do [ -f "$f" ] && [ ! -L "$f" ] || continue; m=$(ldd "$f" 2>&1 | grep -E "not found" | sed "s/^[[:space:]]*//" | cut -c1-110); [ -n "$m" ] && echo "$f: $m"; done' | head -40 || true
df -h $R | tail -1
