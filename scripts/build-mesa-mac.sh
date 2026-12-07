#!/bin/bash
# Runs inside a copy of Foxbat, and installs what it needs to build (GitHub does it: .github/workflows/mac.yml).
# Builds Mesa with Gravity Linux's drivers for Macs' graphics: asahi for the M1 and M2, and zink on gravity's Vulkan for the M4.
# Output: /usr/foxbat/tmp/mesa-mac/*.gpkg.tar, for mac-inside-vm.sh
set -euo pipefail
out=/usr/foxbat/tmp/mesa-mac; rm -rf $out; mkdir -p $out /etc/portage/package.{use,accept_keywords}
echo 'media-libs/mesa::foxbat **' > /etc/portage/package.accept_keywords/mesa-mac
cat > /etc/portage/package.use/mesa-mac <<'C'
media-libs/mesa vulkan VIDEO_CARDS: asahi zink
media-libs/mesa LLVM_SLOT: 23
C
ver=$(basename /var/db/repos/foxbat/media-libs/mesa/mesa-*.ebuild .ebuild)
ebuild /var/db/repos/foxbat/media-libs/mesa/$ver.ebuild manifest
export PKGDIR=$out BINPKG_FORMAT=gpkg FEATURES="buildpkg binpkg-multi-instance -sandbox -usersandbox -pid-sandbox -network-sandbox -ipc-sandbox"
emerge --color=n --oneshot --onlydeps --getbinpkg --autounmask-continue --quiet-build=y "=media-libs/$ver"
emerge --color=n --oneshot --getbinpkg --autounmask-continue --quiet-build=y "=media-libs/$ver" media-libs/vulkan-loader
[ -d $out/media-libs/vulkan-loader ] || quickpkg media-libs/vulkan-loader
cp /etc/portage/package.use/mesa-mac $out/package.use
for l in /usr/lib64/libgallium-*.so; do n=$(grep -ac ZINK_DEBUG "$l" || true); [ "$n" -gt 0 ] || { echo "Mesa has no zink"; exit 1; }; done
ls -R $out
