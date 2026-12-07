#!/bin/bash
# Make Foxbat for Macs, as a package for Gravity Linux's (M4) and Asahi Linux's (M1 and M2) installers. Nothing is installed.  Output: out/mac/gravity-repository
# Needs build-kernel-mac.sh to have been run, build-mesa-mac.sh's packages in out/mac/mesa, and Gravity's boot.bin and m1n1.bin in out/mac/gravity.
#   WORK=/folder              use this folder inside Foxbat, which needs 12 GB
#   DROP="PACKAGE..."         leave these packages out
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
version=$(sed -n 's/^VERSION = "\([^"]*\)".*/\1/p' "$root/brand/build.py")
rel=${MAC_KERNEL:-7.3.0-foxbat-mac} base=${KERNEL_RELEASE:-7.3.8-gentoo-foxbat}
out="$root/out/mac/gravity-repository"; mkdir -p "$out/boot" "$out/os"
test -s "$root/out/mac/gravity/boot.bin"; test -s "$root/out/mac/gravity/m1n1.bin"
test -d "$root/out/mac/mesa/media-libs/mesa"
work=${WORK:-/usr/foxbat/tmp}
"$root/scripts/ssh.sh" "rm -rf $work/{scripts,mesa-mac}; mkdir -p $work/{scripts,mesa-mac}"
COPYFILE_DISABLE=1 tar --no-xattrs -C "$root/out/mac/mesa" -cf - . | "$root/scripts/ssh.sh" "tar -C $work/mesa-mac --no-same-owner -xf -"
for s in image mac; do
	sed -E "s#/usr/foxbat/tmp/(image|mesa-mac)#$work/\1#; $([ -z "${WORK:-}" ] || echo "s#/mnt/stateful_partition/image-work#$work/image-work#g")" "$root/scripts/$s-inside-vm.sh" | "$root/scripts/ssh.sh" "cat > $work/scripts/$s.sh"
done
"$root/scripts/ssh.sh" "DROP='${DROP:-}' ONLY_SYSTEM=1 bash $work/scripts/image.sh $version /boot/vmlinuz-$base && bash $work/scripts/mac.sh $rel" </dev/null
"$root/scripts/ssh.sh" "cd $work/image/mac; "'cat > boot.tmp; for d in esp esp-source; do mkdir -p $d/m1n1; cp boot.tmp $d/m1n1/boot.bin; done; rm boot.tmp' < "$root/out/mac/gravity/boot.bin"
name="foxbat-$version-mac.zip"
"$root/scripts/ssh.sh" "cd $work/image/mac && "'rmdir mnt && python3 -I -c "
import os, sys, zipfile
out = os.fdopen(os.dup(1), \"wb\")
with zipfile.ZipFile(out, \"w\", zipfile.ZIP_DEFLATED, compresslevel=6) as z:
    for top, dirs, files in os.walk(\".\"):
        dirs.sort()
        for f in sorted(files):
            p = os.path.join(top, f)
            i = zipfile.ZipInfo.from_file(p, os.path.normpath(p)); i.compress_type = zipfile.ZIP_DEFLATED
            with open(p, \"rb\") as src, z.open(i, \"w\", force_zip64=True) as dst:
                while b := src.read(1 << 20): dst.write(b)
"; stat -c "%n %s" *.img >&2; cd /'"; rm -rf $work/{image,scripts,mesa-mac}; fstrim / >&2" </dev/null > "$out/os/$name.new"
mv "$out/os/$name.new" "$out/os/$name"
cp "$root/out/mac/gravity/m1n1.bin" "$out/boot/m1n1.bin"
(cd "$out/boot" && shasum -a 256 m1n1.bin > m1n1.bin.sha256)
python3 -I - "$out" "$name" "$version" "$root/rootfs/usr/share/foxbat/macs" <<'P'
import json, sys, zipfile
out, name, version, macs = sys.argv[1:]
boards = [(l.split()[0], l.split()[1]) for l in open(macs) if l.strip() and l[0] != '#']
with zipfile.ZipFile(f"{out}/os/{name}") as z:
    size = {i.filename: i.file_size for i in z.infolist()}
GIB = 1 << 30
assert size["root.img"] % 4096 == 0 and size["root.img"] < 28 * GIB
def entry(title, short, esp, project):
    part = lambda name, bytes, image, **kw: {"name": name, "type": "Linux", "size": f"{bytes}B", "image": image, **kw}
    return {"name": title, "default_os_name": short, "boot_object": "m1n1.bin", "next_object": "m1n1/boot.bin", "package": name, "supported_boards": [b for b, p in boards if p == project],
            "partitions": [{"name": "EFI", "type": "EFI", "size": f"{500 << 20}B", "format": "fat", "volume_id": "0x46425854", "copy_firmware": True, "copy_installer_data": True, "source": esp},
                           part("OEM", 16 << 20, "oem.img"), part("Foxbat", 28 * GIB, "root.img"), part("Accounts", 8 * GIB, "state.img", expand=True)]}
# The same Foxbat for both, but each installer has a list of its own.
for project, f in (("gravity", "installer_data.json"), ("asahi", "installer_data-asahi.json")):
    json.dump({"os_list": [entry(f"Foxbat {version} (experimental), with ready-made apps and the Hangar app store", "Foxbat", "esp", project),
                           entry(f"Foxbat {version} (experimental), with apps built from source on this Mac", "Foxbat", "esp-source", project)]}, open(f"{out}/{f}", "w"), indent=2)
P
ls -lhR "$out"
