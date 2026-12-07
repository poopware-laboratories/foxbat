# Sourced inside the VM: prepare the merged root for chroot work.
R=/mnt/stateful_partition/mg/r
mountpoint -q $R || { mkdir -p $R; mount -o exec,suid,dev /dev/vda5 $R; }
mountpoint -q $R/proc || mount -t proc proc $R/proc
mountpoint -q $R/sys || mount --bind /sys $R/sys
mountpoint -q $R/dev || mount --rbind /dev $R/dev
mountpoint -q $R/run || mount -t tmpfs tmpfs $R/run
rm -f $R/etc/resolv.conf; cat /etc/resolv.conf > $R/etc/resolv.conf
for d in db/pkg db/repos cache/distfiles cache/binpkgs cache/edb lib/portage lib/gentoo; do
  mountpoint -q $R/var/$d || { mkdir -p $R/var/$d; mount --bind $R/usr/foxbat/var/$d $R/var/$d; }
done
