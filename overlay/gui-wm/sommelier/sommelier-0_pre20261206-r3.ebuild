# Copyright 2026 Foxbat
# Distributed under the terms of the GNU General Public License v2

EAPI=8
PYTHON_COMPAT=( python3_{12..14} )
inherit meson python-any-r1

DESCRIPTION="Wayland proxy that shows Linux (Wayland and X11) apps on the ChromiumOS desktop"
HOMEPAGE="https://chromium.googlesource.com/chromiumos/platform2/+/HEAD/vm_tools/sommelier"
EGIT_COMMIT="f37fd4e508556bf78c10026a23e721c50d2f001e"
S="${WORKDIR}/sommelier"

LICENSE="BSD"
SLOT="0"
KEYWORDS="~amd64 ~arm64"
# Gitiles archives change checksum on every download, so fetch at unpack time.
PROPERTIES="live"
RESTRICT="network-sandbox test"
PATCHES=( "${FILESDIR}"/row-padding.patch )

RDEPEND="
	dev-libs/wayland
	media-libs/mesa[wayland]
	x11-base/xwayland
	x11-libs/libdrm
	x11-libs/libxcb
	x11-libs/libxkbcommon
	x11-libs/pixman
"
DEPEND="${RDEPEND}"
BDEPEND="
	dev-util/wayland-scanner
	virtual/pkgconfig
	$(python_gen_any_dep 'dev-python/jinja2[${PYTHON_USEDEP}]')
"

python_check_deps() {
	python_has_version "dev-python/jinja2[${PYTHON_USEDEP}]"
}

src_unpack() {
	mkdir -p "${S}" || die
	curl -fsSL --retry 6 --retry-delay 10 "https://chromium.googlesource.com/chromiumos/platform2/+archive/${EGIT_COMMIT}/vm_tools/sommelier.tar.gz" \
		| tar -xzm -C "${S}" || die "download failed"
}

src_prepare() {
	default
	# Foxbat has no virtual machine in between: helpers for each app need --noop-driver too.
	sed -i 's/if (strstr(arg, "--display") == arg || strstr(arg, "--scale") == arg ||/if (strstr(arg, "--noop-driver") == arg || strstr(arg, "--display") == arg || strstr(arg, "--scale") == arg ||/' sommelier.cc || die
	[[ $(grep -c 'strstr(arg, "--noop-driver") == arg ||' sommelier.cc) == 1 ]] || die "sommelier.cc changed"
}

src_configure() {
	local emesonargs=(
		-Dwith_tests=false
		-Dxwayland_path="${EPREFIX}/usr/bin/Xwayland"
		-Dxwayland_gl_driver_path="${EPREFIX}/usr/$(get_libdir)/dri"
		-Dframe_color=#f2f2f2
	)
	meson_src_configure
}
