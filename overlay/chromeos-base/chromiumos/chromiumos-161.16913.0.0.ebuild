# Copyright 2026 Foxbat
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit check-reqs

# 161.16913.0.0 is ChromiumOS release 161, build 16913.0.0. foxbat-update writes new versions of this file.
MY_PV="R${PV%%.*}-${PV#*.}"
MY_URI="https://storage.googleapis.com/chromiumos-image-archive"

DESCRIPTION="ChromiumOS's desktop and system services, with Foxbat's changes"
HOMEPAGE="https://www.chromium.org/chromium-os/"
SRC_URI="
	arm64? ( ${MY_URI}/arm64-generic-vm-public/${MY_PV}/chromiumos_test_image.tar.xz -> ${P}-arm64.tar.xz )
	amd64? ( ${MY_URI}/amd64-generic-vm-public/${MY_PV}/chromiumos_test_image.tar.xz -> ${P}-amd64.tar.xz )
"
S="${WORKDIR}"

LICENSE="BSD"
SLOT="0"
KEYWORDS="~amd64 ~arm64"
# Google deletes old builds after a while, so they can't be mirrored by address.
RESTRICT="mirror strip test userpriv"

BDEPEND="
	app-arch/brotli
	app-arch/zstd
	dev-lang/python
	dev-python/pillow[jpeg,truetype]
	gnome-base/librsvg
"
QA_PREBUILT="*"
QA_PRESTRIPPED="*"
CHECKREQS_DISK_BUILD="4G"

src_unpack() {
	# Foxbat's image builder has it unpacked already.
	if [[ -x /usr/foxbat/chromiumos-system/sbin/init ]]; then
		cp -a /usr/foxbat/chromiumos-system "${WORKDIR}/system" || die
		return
	fi
	# The archive holds a whole disk. Take only the system: partition 3.
	local archive="${DISTDIR}/${P}-${ARCH}.tar.xz" first last
	xz -dc "${archive}" 2>/dev/null | tar -xOf - 2>/dev/null | head -c 2M > "${T}/head.img"
	read -r first last < <(python3 -I - "${T}/head.img" <<-EOF
		import struct, sys
		d = open(sys.argv[1], "rb").read()
		at, = struct.unpack_from("<Q", d, 512 + 72)
		size, = struct.unpack_from("<I", d, 512 + 84)
		print(*struct.unpack_from("<QQ", d, at * 512 + 2 * size + 32))
	EOF
	) || die
	[[ ${first} -gt 0 && ${last} -gt ${first} ]] || die "unknown disk layout"
	xz -dc -T0 "${archive}" 2>/dev/null | tar -xOf - 2>/dev/null |
		dd of="${WORKDIR}/system.img" bs=1M iflag=fullblock,skip_bytes,count_bytes skip=$(( first * 512 )) count=$(( (last - first + 1) * 512 )) conv=sparse status=none
	[[ $(stat -c %s "${WORKDIR}/system.img") -gt 500000000 ]] || die "the system is incomplete"
	mkdir "${WORKDIR}/system" || die
	debugfs -R "rdump / ${WORKDIR}/system" "${WORKDIR}/system.img" >/dev/null 2>"${T}/debugfs.log"
	[[ -x ${WORKDIR}/system/sbin/init && -x ${WORKDIR}/system/opt/google/chrome/chrome ]] || die "the system is incomplete"
	/usr/bin/python3 -I /usr/libexec/foxbat/unpack-special "${WORKDIR}/system.img" "${WORKDIR}/system" || die
	rm "${WORKDIR}/system.img" || die
}

src_install() {
	/usr/bin/python3 -I /usr/libexec/foxbat/chromiumos-package "${WORKDIR}/system" "${D}" || die "Foxbat's changes don't fit this ChromiumOS"
}

pkg_preinst() {
	# Accounts that this ChromiumOS has and the computer doesn't yet.
	local f
	for f in passwd group shadow; do
		[[ -e ${WORKDIR}/system/etc/${f} ]] && cp "${WORKDIR}/system/etc/${f}" "${T}/${f}"
	done
	for f in passwd group; do
		[[ -e ${T}/${f} ]] || continue
		awk -F: 'NR==FNR {n[$1]; i[$3]; next} !($1 in n) && !($3 in i)' "${EROOT}/etc/${f}" "${T}/${f}" >> "${EROOT}/etc/${f}"
	done
}

pkg_postinst() {
	elog "The new ChromiumOS is used after the computer restarts."
}
