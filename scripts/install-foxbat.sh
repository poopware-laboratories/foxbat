#!/bin/bash
# Install Foxbat's own files (rootfs/ and overlay/) into the running system.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
export COPYFILE_DISABLE=1
tar --no-xattrs -C "$root/rootfs" -cf - . | "$root/scripts/ssh.sh" 'tar -C / --no-same-owner --keep-directory-symlink --no-overwrite-dir --warning=no-timestamp -xf -'
tar --no-xattrs -C "$root/overlay" -cf - . | "$root/scripts/ssh.sh" 'mkdir -p /var/db/repos/foxbat; tar -C /var/db/repos/foxbat --no-same-owner --warning=no-timestamp -xf -'
# The updater puts Foxbat's look into new versions of ChromiumOS with these.
tar --no-xattrs --exclude __pycache__ -C "$root" -cf - brand | "$root/scripts/ssh.sh" 'mkdir -p /usr/share/foxbat; tar -C /usr/share/foxbat --no-same-owner --warning=no-timestamp -xf -'
"$root/scripts/ssh.sh" 'cat > /etc/portage/bashrc' < "$root/portage/bashrc"
"$root/scripts/ssh.sh" "mkdir -p /usr/share/foxbat; echo $(sed -n 's/^VERSION = "\(.*\)"/\1/p' "$root/brand/build.py" | head -1) > /usr/share/foxbat/version; bash /usr/libexec/foxbat/setup" </dev/null
