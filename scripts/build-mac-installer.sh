#!/bin/bash
# On a Mac: makes Foxbat's installer, a changed version of Gravity Linux's (GPL-2.0). Output: out/mac/installer/Foxbat-Installer.zip, with the source code it was made from.
#   build-mac-installer.sh [demo]         demo: one that only pretends to install
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
ref=70f0a852edc12a954ed84dbff3cb199971abe842
out=$root/out/mac/installer src=$root/out/mac/installer/source-$ref
mkdir -p "$out"
[ -e "$src/.git" ] || git clone -q https://github.com/GravityLinux/installer.git "$src"
git -C "$src" checkout -qf $ref; git -C "$src" clean -qfd -e .build
python3 -I "$root/scripts/change-mac-installer.py" "$src"
cd "$src"
. /dev/stdin <<<"$(sed -n 's/^VERSION = \("[^"]*"\).*/foxbat=\1/p' "$root/brand/build.py" | head -n 1)"
set=$out/Foxbat.iconset; mkdir -p "$set"
for s in 16 32 128 256 512; do
	swift "$root/scripts/draw-svg.swift" "$root/brand/logo.svg" $s "$set/icon_${s}x$s.png" 0.06
	swift "$root/scripts/draw-svg.swift" "$root/brand/logo.svg" $((s * 2)) "$set/icon_${s}x$s@2x.png" 0.06
done
iconutil -c icns -o "$out/Foxbat.icns" "$set"
./test.sh --skip 'bootstrap(EscalatesWithSudo|InstallsCLIWrapper)'         # they're about a script Foxbat doesn't use, and fail in Gravity's version too
app="$out/Foxbat Installer.app"
[ ! -e "$app" ] || mv "$app" "$(mktemp -d)/"
if [ "${1:-}" = demo ]; then PREVIEW=1 sh scripts/build-app.sh "$app"; exit; fi
LOGO="$out/Foxbat.icns" sh scripts/build-app.sh "$app"
cp "$root/mac/INSTALLER.txt" "$app/Contents/Resources/ABOUT.txt"
cd "$out"
ditto -c -k --keepParent "Foxbat Installer.app" "Foxbat-Installer.zip"
shasum -a 256 Foxbat-Installer.zip > Foxbat-Installer.zip.sha256
git -C "$src" add -A; git -C "$src" archive --format=tar.gz --prefix=foxbat-installer/ -o "$out/Foxbat-Installer-source.tar.gz" "$(git -C "$src" write-tree)"
(cd "$out" && zip -q Foxbat-Installer-source.zip Foxbat-Installer-source.tar.gz)
ls -lh "$out"
