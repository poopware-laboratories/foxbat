#!/bin/bash
# Runs inside Gentoo, on GitHub. Builds $PACKAGES, with Foxbat's changes, into /out.
set -euo pipefail
emerge-webrsync -q
getuto
mkdir -p /etc/portage/patches/sys-libs/glibc /etc/portage/repos.conf /etc/portage/package.accept_keywords /var/db/repos/foxbat
cp /foxbat/rootfs/usr/share/foxbat/portage/glibc-allow-relr.patch /etc/portage/patches/sys-libs/glibc/foxbat-allow-relr.patch
cp -r /foxbat/overlay/. /var/db/repos/foxbat/
printf '[foxbat]\nlocation = /var/db/repos/foxbat\n' > /etc/portage/repos.conf/foxbat.conf
echo '*/*::foxbat ~amd64 ~arm64' > /etc/portage/package.accept_keywords/foxbat
echo "MAKEOPTS=\"-j$(nproc)\"" >> /etc/portage/make.conf
export FEATURES="-sandbox -usersandbox -pid-sandbox -network-sandbox -ipc-sandbox"
atoms=$(sed -E 's/[~<>=]*([a-z0-9-]+\/[A-Za-z0-9_+-]+)-[0-9][^ ]*/\1/g; s/^ *//' <<<"$PACKAGES")
emerge --onlydeps --getbinpkg --quiet --autounmask=y --autounmask-continue=y $PACKAGES
PKGDIR=/out emerge --oneshot --nodeps --buildpkg --usepkg=n --quiet-build=y --usepkg-exclude="$atoms" $PACKAGES
chmod -R a+rX /out
