#!/bin/bash
# Make Foxbat's ISO from the running Foxbat.  Output: out/images/foxbat-VERSION-ARCH.iso
#   build-image.sh             for ARM, from the running system
#   build-image.sh x86_64      for Intel and AMD PCs, from what x86-inside-vm.sh put together
#   DROP="PACKAGE..."         leave these packages out of it
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
version=$(sed -n 's/^VERSION = "\([^"]*\)".*/\1/p' "$root/brand/build.py")
arch=${1:-aarch64}
case $arch in
	aarch64) kernel=/boot/vmlinuz-${KERNEL_RELEASE:-7.3.8-gentoo-foxbat} from=/ ;;
	x86_64) kernel=$("$root/scripts/ssh.sh" 'ls /usr/foxbat/x86/kroot/boot/vmlinuz-*' </dev/null) from=/usr/foxbat/x86/root ;;
	*) echo "aarch64 or x86_64?" >&2; exit 1 ;;
esac
out="$root/out/images" name="foxbat-$version-$arch.iso"; mkdir -p "$out"
"$root/scripts/ssh.sh" 'cat > /usr/foxbat/image-inside-vm.sh' < "$root/scripts/image-inside-vm.sh"
"$root/scripts/ssh.sh" "DROP='${DROP:-}' bash /usr/foxbat/image-inside-vm.sh $version $kernel $from" </dev/null
"$root/scripts/ssh.sh" 'cat /usr/foxbat/tmp/image/foxbat.iso; rm -rf /usr/foxbat/tmp/image' </dev/null > "$out/$name"
(cd "$out" && shasum -a 256 "$name" > "$name.sha256")
ls -lh "$out/$name"
