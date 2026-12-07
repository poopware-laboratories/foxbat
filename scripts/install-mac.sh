#!/bin/bash
# Foxbat on a Mac, from the Mac's own Terminal. Experimental: nobody has tried it yet.
#   install-mac.sh             look whether this Mac could run Foxbat. Changes nothing.
#   install-mac.sh install     install it beside macOS
# It hands over to Asahi Linux's installer (M1, M2) or Gravity Linux's (M4), with Foxbat as the system to install.
# Those make room beside macOS and change how the Mac starts. They ask before each step.
#   FOXBAT_REPO=FOLDER         Foxbat's Mac package, as build-mac-image.sh makes it
#   GRAVITY_INSTALLER=FILE     Gravity's installer program. M4 only, until Gravity publishes one.
set -euo pipefail
here="$(cd "$(dirname "$0")/.." && pwd)"
repo=${FOXBAT_REPO:-$here/out/mac/gravity-repository} macs=$here/rootfs/usr/share/foxbat/macs
asahi=https://cdn.asahilinux.org/installer
need=48                         # GB: Foxbat's 37, and room for macOS to work in meanwhile
problems=0
good() { printf '  \033[32m✓\033[0m %s\n' "$*"; }
bad() { printf '  \033[31m✗\033[0m %s\n' "$*"; problems=$((problems + 1)); }
die() { printf '%s\n' "$*" >&2; exit 1; }
atleast() { [ "$(printf '%s\n%s\n' "$2" "$1" | sort -V | head -1)" = "$2" ]; }        # atleast 26.6.2 26.5
[ "$(uname -s)" = Darwin ] || die "Run this in macOS."
[ "$(id -u)" != 0 ] || die "Run this without sudo. It asks for your password when it's needed."
mode=${1:-check}
case $mode in check|install) ;; *) sed -n '2,9s/^# \{0,1\}//p' "$0"; exit 1 ;; esac

echo "Foxbat on this Mac"
board=$(sysctl -n hw.target 2>/dev/null | tr '[:upper:]' '[:lower:]' || true); board=${board%ap}
project='' model=''
while read -r b p _ m; do [ "$b" = "${board:-none}" ] && { project=$p model=$m; break; }; done < "$macs"
[ -n "$project" ] || die "  Foxbat has no profile for this Mac (${board:-Intel}). Nothing was changed."
if [ "$project" = asahi ]; then least=13.5 list=$repo/installer_data-asahi.json; else least=26.5 list=$repo/installer_data.json; fi
good "$model ($board), through $([ "$project" = asahi ] && echo Asahi || echo Gravity) Linux"
os=$(sw_vers -productVersion)
if atleast "$os" $least; then good "macOS $os"; else bad "macOS $os is too old. It needs $least."; fi
if dseditgroup -o checkmember -m "$(id -un)" admin >/dev/null 2>&1; then good "Your account is an administrator's"; else bad "Your account isn't an administrator's."; fi
free=$(diskutil info -plist / | plutil -extract APFSContainerFree raw - 2>/dev/null || echo 0); free=$((free / 1000000000))
if [ $free -ge $need ]; then good "$free GB free"; else bad "Only $free GB is free. It needs $need."; fi
if pmset -g batt | grep -q "AC Power"; then good "Plugged in"; else bad "Plug the Mac in."; fi
package=$(plutil -extract os_list.0.package raw "$list" 2>/dev/null || true)
if [ -z "$package" ] || [ ! -s "$repo/os/$package" ]; then bad "Foxbat's Mac package isn't there. Make it with scripts/build-mac-image.sh."
elif ! plutil -extract os_list.0.supported_boards json -o - "$list" | grep -q "\"$board\""; then bad "Foxbat's Mac package doesn't list this Mac. Make it again with scripts/build-mac-image.sh."
else good "Foxbat's package, $package"; fi
if [ "$project" = gravity ]; then
	if [ -n "${GRAVITY_INSTALLER:-}" ] && [ -x "$GRAVITY_INSTALLER" ]; then good "Gravity's installer"
	else bad "Gravity hasn't published its installer yet. Build it from github.com/GravityLinux/installer, and set GRAVITY_INSTALLER."; fi
fi
echo
if [ $mode = check ]; then
	[ $problems = 0 ] || { echo "Not ready yet. Nothing was changed."; exit 1; }
	echo "Ready to try. Back up first, then run: $0 install"
	exit
fi
[ $problems = 0 ] || die "Fix these first. Nothing was changed."
[ -t 0 ] || die "Run this in a Terminal window: it asks questions."
cat <<T
Before you go on:
  - This is experimental. Nobody has tried Foxbat on a Mac.
  - It makes macOS's part of the disk smaller. If that goes wrong, you can lose everything on this Mac.
  - It lowers the Mac's start-up security for Foxbat. macOS keeps its own.
  - Back up first. If the Mac stops starting, you'll need a second Mac to revive it.

T
read -r -p 'Type "experimental" to go on: ' said
[ "$said" = experimental ] || die "Nothing was changed."
export REPO_BASE=$repo
if [ "$project" = gravity ]; then exec caffeinate -dis "$GRAVITY_INSTALLER" --tui --developer --catalog "$list" --repository "$repo"; fi
work=$(mktemp -d /tmp/foxbat-install.XXXXXX); cd "$work"
version=$(curl -fsSL $asahi/latest) || die "Couldn't reach Asahi Linux. Nothing was changed."
[[ $version =~ ^[0-9A-Za-z.-]+$ ]] || die "Asahi's installer isn't where it's expected. Nothing was changed."
echo "Getting Asahi Linux's installer, $version"
curl -fL --progress-bar -o installer.tar.gz "$asahi/installer-$version.tar.gz"
tar xzf installer.tar.gz
[ -x install.sh ] || die "Asahi's installer isn't as expected. Nothing was changed."
cp "$list" installer_data.json
# Without Asahi's REPORT settings: they count their own installs, and this isn't one.
exec caffeinate -dis sudo -E ./install.sh
