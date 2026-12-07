#!/bin/bash
# Make Foxbat's install disk from the running Foxbat.  Output: out/images/foxbat-VERSION-aarch64-installer.img
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
version=$(sed -n 's/^VERSION = "\([^"]*\)".*/\1/p' "$root/brand/build.py")
kernel=${KERNEL_RELEASE:-7.3.7-gentoo-foxbat}
out="$root/out/images"; mkdir -p "$out"
"$root/scripts/ssh.sh" 'cat > /usr/foxbat/image-inside-vm.sh' < "$root/scripts/image-inside-vm.sh"
"$root/scripts/ssh.sh" "bash /usr/foxbat/image-inside-vm.sh $version /boot/vmlinuz-$kernel" </dev/null
name="foxbat-$version-aarch64-installer.img"
"$root/scripts/ssh.sh" 'cat /usr/foxbat/tmp/image/foxbat.img; rm -rf /usr/foxbat/tmp/image' </dev/null > "$out/$name"
(cd "$out" && shasum -a 256 "$name" > "$name.sha256")
ls -lh "$out/$name"
