#!/bin/bash
# Build the Foxbat branding and install it into the running VM.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
vm() { ssh -q -i "$root/.vm/vmkey" -p "${VM_PORT:-9222}" -o IdentitiesOnly=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=5 root@127.0.0.1 "$@"; }
python3 "$root/brand/build.py"
vm 'mkdir -p /tmp/brand'
COPYFILE_DISABLE=1 tar --no-xattrs -C "$root/out/branding" -cf - . | vm 'tar -C /tmp/brand --no-same-owner --warning=no-timestamp -xf -'
vm bash -s <<'R'
set -eu
# Chrome maps its packs into memory, so stop the desktop before changing them.
initctl stop ui >/dev/null 2>&1 || true
# Signed-in accounts cache the browser icon.
rm -rf /home/chronos/u-*/app_service/icons/mgndgikekgjfcpckkfioiadnlibdjbkf
ro=0; findmnt -no OPTIONS / | grep -qE '(^|,)ro(,|$)' && ro=1
mount -o remount,rw /
cd /tmp/brand
find . -type f | while read -r f; do
  d="/${f#./}"
  mkdir -p "$(dirname "$d")"
  cat "$f" > "$d"          # keep the existing owner and SELinux label
  chmod 644 "$d"
done
chmod 755 /usr/share/chromeos-assets/wallpaper
chcon -R --reference=/usr/share/chromeos-assets/images_100_percent /usr/share/chromeos-assets/wallpaper /usr/share/chromeos-assets/splash_background
bad=0
while read -r f; do cmp -s "$f" "/${f#./}" || { echo "MISMATCH $f"; bad=1; }; done < <(find . -type f)
/usr/libexec/foxbat/launcher-icon
/usr/libexec/foxbat/wallpaper-source
sync
[ $ro = 0 ] || mount -o remount,ro / || true
[ $bad = 0 ] && echo "installed $(find . -type f | wc -l) files"
cd /; rm -r /tmp/brand
initctl start ui >/dev/null 2>&1 || true
exit $bad
R
