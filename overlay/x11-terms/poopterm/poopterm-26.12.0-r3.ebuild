# Copyright 2026 Foxbat
# Distributed under the terms of the GNU General Public License v2

EAPI=8

RUST_MIN_VER="1.92.0"
CRATES="
	ab_glyph@0.2.32
	ab_glyph_rasterizer@0.1.10
	adler2@2.0.1
	ahash@0.8.12
	allocator-api2@0.2.21
	android-activity@0.6.1
	android-properties@0.2.2
	arrayref@0.3.9
	arrayvec@0.7.8
	as-raw-xcb-connection@1.0.1
	atomic-waker@1.1.2
	autocfg@1.5.1
	bitflags@1.3.2
	bitflags@2.13.2
	block2@0.5.1
	block2@0.6.2
	bumpalo@3.20.3
	bytemuck@1.25.2
	bytemuck_derive@1.12.1
	byteorder-lite@0.1.0
	bytes@1.12.1
	calloop@0.13.0
	calloop-wayland-source@0.3.0
	cc@1.10.0
	cfg-if@1.0.5
	cfg_aliases@0.2.2
	combine@4.6.9
	concurrent-queue@2.5.0
	core-foundation@0.9.4
	core-foundation-sys@0.8.7
	core-graphics@0.23.2
	core-graphics-types@0.1.3
	core_maths@0.1.1
	crc32fast@1.5.3
	crossbeam-utils@0.8.23
	ctor@0.10.1
	cursor-icon@1.2.0
	dispatch@0.2.0
	dispatch2@0.3.1
	dlib@0.5.3
	downcast-rs@1.2.1
	dpi@0.1.2
	drm@0.14.1
	drm-ffi@0.9.1
	drm-fourcc@2.2.0
	drm-sys@0.8.1
	dtor@0.8.1
	equivalent@1.0.3
	errno@0.3.14
	fastrand@2.5.0
	fdeflate@0.3.7
	find-msvc-tools@0.1.15
	flate2@1.1.10
	foldhash@0.1.5
	fontdue@0.9.5
	foreign-types@0.5.0
	foreign-types-macros@0.2.4
	foreign-types-shared@0.3.1
	futures-core@0.3.34
	futures-task@0.3.34
	futures-util@0.3.34
	gethostname@1.1.0
	getrandom@0.3.4
	getrandom@0.4.3
	hashbrown@0.15.5
	hashbrown@0.17.1
	hermit-abi@0.5.3
	image@0.25.10
	image-webp@0.2.4
	indexmap@2.14.2
	jni@0.22.4
	jni-macros@0.22.4
	jni-sys@0.3.1
	jni-sys@0.4.1
	jni-sys-macros@0.4.1
	jobserver@0.1.35
	js-sys@0.3.106
	libc@0.2.191
	libloading@0.8.9
	libm@0.2.16
	libmimalloc-sys@0.1.49
	libredox@0.1.25
	linux-raw-sys@0.4.15
	linux-raw-sys@0.9.4
	linux-raw-sys@0.12.1
	log@0.4.34
	memchr@2.8.3
	memmap2@0.9.12
	mimalloc@0.1.52
	miniz_oxide@0.8.9
	miniz_oxide@0.9.1
	moxcms@0.8.1
	ndk@0.9.0
	ndk-context@0.1.1
	ndk-sys@0.6.0+11769913
	num-traits@0.2.19
	num_enum@0.7.6
	num_enum_derive@0.7.6
	objc-sys@0.3.5
	objc2@0.5.3
	objc2@0.6.5
	objc2-app-kit@0.2.2
	objc2-app-kit@0.3.2
	objc2-cloud-kit@0.2.2
	objc2-contacts@0.2.2
	objc2-core-data@0.2.2
	objc2-core-foundation@0.3.2
	objc2-core-graphics@0.3.2
	objc2-core-image@0.2.2
	objc2-core-location@0.2.2
	objc2-encode@4.1.0
	objc2-foundation@0.2.2
	objc2-foundation@0.3.2
	objc2-io-surface@0.3.2
	objc2-link-presentation@0.2.2
	objc2-metal@0.2.2
	objc2-quartz-core@0.2.2
	objc2-quartz-core@0.3.2
	objc2-symbols@0.2.2
	objc2-ui-kit@0.2.2
	objc2-uniform-type-identifiers@0.2.2
	objc2-uniform-type-identifiers@0.3.2
	objc2-user-notifications@0.2.2
	once_cell@1.21.4
	orbclient@0.3.55
	owned_ttf_parser@0.25.1
	percent-encoding@2.3.2
	pin-project@1.1.13
	pin-project-internal@1.1.13
	pin-project-lite@0.2.17
	pkg-config@0.3.34
	plain@0.2.3
	png@0.18.1
	polling@3.11.0
	pollster@1.0.3
	proc-macro-crate@3.5.0
	proc-macro2@1.0.107
	pxfm@0.1.30
	quick-error@2.0.1
	quick-xml@0.41.0
	quote@1.0.47
	r-efi@5.3.0
	r-efi@6.0.0
	raw-window-handle@0.6.2
	redox_syscall@0.4.1
	redox_syscall@0.5.18
	redox_syscall@0.9.5
	rfd@0.18.0
	rustc_version@0.4.1
	rustix@0.38.44
	rustix@1.1.5
	rustversion@1.0.23
	same-file@1.0.6
	scoped-tls@1.0.1
	sctk-adwaita@0.10.1
	semver@1.0.28
	serde@1.0.229
	serde_core@1.0.229
	serde_derive@1.0.229
	shlex@2.0.1
	simd-adler32@0.3.10
	simd_cesu8@1.2.0
	simdutf8@0.1.5
	slab@0.4.12
	smallvec@1.16.4
	smithay-client-toolkit@0.19.2
	smol_str@0.2.2
	softbuffer@0.4.8
	strict-num@0.1.1
	syn@2.0.119
	syn@3.0.9
	thiserror@1.0.69
	thiserror@2.0.21
	thiserror-impl@1.0.69
	thiserror-impl@2.0.21
	tiny-skia@0.11.4
	tiny-skia-path@0.11.4
	tiny-xlib@0.2.5
	tokio@1.54.1
	toml_datetime@1.1.2+spec-1.1.0
	toml_edit@0.25.17+spec-1.1.0
	toml_parser@1.1.5+spec-1.1.0
	tracing@0.1.44
	tracing-core@0.1.36
	ttf-parser@0.25.1
	unicode-ident@1.0.27
	unicode-segmentation@1.13.3
	unicode-width@0.2.3
	version_check@0.9.5
	vte@0.15.0
	walkdir@2.5.0
	wasip2@1.0.4+wasi-0.2.12
	wasm-bindgen@0.2.129
	wasm-bindgen-futures@0.4.79
	wasm-bindgen-macro@0.2.129
	wasm-bindgen-macro-support@0.2.129
	wasm-bindgen-shared@0.2.129
	wayland-backend@0.3.17
	wayland-client@0.31.15
	wayland-csd-frame@0.3.0
	wayland-cursor@0.31.14
	wayland-protocols@0.32.13
	wayland-protocols-plasma@0.3.12
	wayland-protocols-wlr@0.3.12
	wayland-scanner@0.31.11
	wayland-sys@0.31.11
	web-sys@0.3.106
	web-time@1.1.0
	winapi-util@0.1.11
	windows-link@0.2.1
	windows-sys@0.52.0
	windows-sys@0.59.0
	windows-sys@0.61.2
	windows-targets@0.52.6
	windows_aarch64_gnullvm@0.52.6
	windows_aarch64_msvc@0.52.6
	windows_i686_gnu@0.52.6
	windows_i686_gnullvm@0.52.6
	windows_i686_msvc@0.52.6
	windows_x86_64_gnu@0.52.6
	windows_x86_64_gnullvm@0.52.6
	windows_x86_64_msvc@0.52.6
	winit@0.30.13
	winnow@1.0.4
	wit-bindgen@0.57.1
	x11-dl@2.21.0
	x11rb@0.13.2
	x11rb-protocol@0.13.2
	xcursor@0.3.11
	xkbcommon-dl@0.4.2
	xkeysym@0.2.1
	zerocopy@0.8.63
	zerocopy-derive@0.8.63
	zlib-rs@0.6.8
	zune-core@0.5.3
	zune-jpeg@0.5.15
"

inherit cargo desktop xdg

DESCRIPTION="Poopterm terminal, in Foxbat's ChromeOS look"
HOMEPAGE="https://github.com/poopware-laboratories/poopterm"
SRC_URI="
	https://github.com/poopware-laboratories/poopterm/archive/refs/tags/v${PV}.tar.gz -> ${P}.tar.gz
	${CARGO_CRATE_URIS}
"

LICENSE="AGPL-3+ Apache-2.0 BSD MIT MPL-2.0 Unicode-3.0 ZLIB"
SLOT="0"
KEYWORDS="~amd64 ~arm64"

RDEPEND="
	dev-libs/wayland
	x11-libs/libX11
	x11-libs/libXcursor
	x11-libs/libxkbcommon[X,wayland]
"

PATCHES=( "${FILESDIR}/${PN}-foxbat.patch" )
QA_FLAGS_IGNORED="usr/bin/poopterm"

src_prepare() {
	default
	# Upstream asks rustup for nightly Rust; the stable one builds it too.
	rm rust-toolchain.toml || die
	export RUSTC_BOOTSTRAP=1
}

src_configure() {
	# Not upstream's whole-program optimisation: it takes minutes and gigabytes.
	export CARGO_PROFILE_RELEASE_LTO=thin CARGO_PROFILE_RELEASE_CODEGEN_UNITS=16
	cargo_src_configure
}

src_install() {
	cargo_src_install
	newicon -s 256 "${FILESDIR}/poopterm-256.png" poopterm.png
	domenu packaging/poopterm.desktop
	einstalldocs
}
