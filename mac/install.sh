#!/bin/sh
# Installs Foxbat on a Mac with an M4 chip, beside macOS:
#   curl -fsSL https://raw.githubusercontent.com/poopware-laboratories/foxbat/main/mac/install.sh | sh
# It gets Foxbat's version of Gravity Linux's installer, and runs it in this Terminal window. That asks before it changes anything.
# Run it again to repair or remove Foxbat. For a pretend install: … | sh -s -- --demo
if true; then        # so nothing runs if only half of this arrives
	set -eu
	url=https://github.com/poopware-laboratories/foxbat/releases/download/v26.12.0-mac1/Foxbat-Installer.zip
	sha=06d21a3e29bbe21b8ce63451cf1d15c0980f1c5530df09375fbb25966724d72c
	die() { echo "$*" >&2; exit 1; }
	[ "$(uname -s)" = Darwin ] || die "Run this in macOS, on the Mac."
	[ "$(sysctl -n hw.optional.arm64 2>/dev/null || true)" = 1 ] || die "Foxbat needs a Mac with an M4 chip. Nothing was changed."
	[ "$(id -u)" != 0 ] || die "Run this without sudo. It asks for your password when it's needed."
	dir="$HOME/Library/Application Support/Foxbat Installer"
	mkdir -p "$dir"
	if [ -n "${FOXBAT_INSTALLER:-}" ]; then cp "$FOXBAT_INSTALLER" "$dir/installer.zip"; sha=$(shasum -a 256 "$dir/installer.zip" | cut -d' ' -f1)
	else echo "Getting Foxbat's installer"; curl -fL --retry 3 --progress-bar -o "$dir/installer.zip" "$url"; fi
	[ "$(shasum -a 256 "$dir/installer.zip" | cut -d' ' -f1)" = "$sha" ] || die "The download is damaged. Try again. Nothing was changed."
	ditto -x -k "$dir/installer.zip" "$dir"
	# The installer compares sizes as text with its half that runs as root, which writes 245.11 where some countries write 245,11.
	defaults write com.poopware-laboratories.foxbat.installer AppleLocale en_US
	demo=
	for a in "$@"; do [ "$a" != --demo ] || demo=1; done
	if [ -z "$demo" ]; then
		cat <<'T'

Foxbat on a Mac is experimental.
  - It makes macOS's part of the disk smaller. If that goes wrong, you can lose everything on this Mac. Back up first.
  - Keep the Mac plugged in and online.
  - If the Mac stops starting, you need a second Mac to bring it back.

T
	fi
	# "curl | sh" has this script where the keyboard should be.
	[ -t 0 ] || exec </dev/tty
	exec caffeinate -dis "$dir/Foxbat Installer.app/Contents/Resources/launch.sh" --tui --no-auto-update "$@"
fi
