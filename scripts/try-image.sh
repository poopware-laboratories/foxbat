#!/bin/bash
# Start a Foxbat disk the way a real computer would, with no help from the Mac.
# AS_DISK=1 treats the ISO as a USB stick would.
#   try-image.sh FOXBAT.iso NEW-DISK.qcow2       start the installer, with a disk to install on (made if missing)
#   try-image.sh DISK.qcow2                      start an installed disk
set -euo pipefail
run="${RUN_DIR:-${TMPDIR:-/tmp}}"; mkdir -p "$run"
fw=$(dirname "$(dirname "$(realpath "$(command -v qemu-system-aarch64)")")")/share/qemu/edk2-aarch64-code.fd
[ -f "$run/efi-vars.fd" ] || dd if=/dev/zero of="$run/efi-vars.fd" bs=1m count=64 status=none
disks=() n=0
add() { disks+=(-drive "if=none,id=d$n,format=$2,discard=unmap,$3file=$1" -device "virtio-blk-pci,drive=d$n,bootindex=$n"); n=$((n+1)); }
case "$1" in *.img) add "$1" raw readonly=on,;;
  *.iso) if [ -n "${AS_DISK:-}" ]; then add "$1" raw readonly=on,; else disks+=(-drive "if=none,id=cd,format=raw,media=cdrom,readonly=on,file=$1" -device usb-bot,id=bot,bus=usb.0 -device scsi-cd,bus=bot.0,drive=cd,bootindex=0); n=1; fi;;
  *) add "$1" qcow2 "";; esac
if [ -n "${2:-}" ]; then [ -f "$2" ] || qemu-img create -q -f qcow2 "$2" "${DISK_SIZE:-40G}"; add "$2" qcow2 ""; fi
exec qemu-system-aarch64 -name "Foxbat installer" -machine virt -accel hvf -cpu host -smp "${CPUS:-6}" -m "${MEM:-4096}" \
  -device qemu-xhci,id=usb -drive "if=pflash,format=raw,readonly=on,file=$fw" -drive "if=pflash,format=raw,file=$run/efi-vars.fd" "${disks[@]}" \
  -audiodev "${AUDIO:-coreaudio},id=snd" -device virtio-sound-pci,audiodev=snd -device virtio-gpu-pci,xres=1280,yres=800${EDID:+,edid=$EDID} \
  -device usb-kbd -device usb-tablet -device virtio-rng-pci \
  -netdev "user,id=n,hostfwd=tcp:127.0.0.1:${SSH_PORT:-9322}-:22" -device virtio-net-pci,netdev=n \
  -display "${DISPLAY_MODE:-cocoa,show-cursor=on,zoom-to-fit=on}" \
  -serial "file:$run/serial.log" -qmp "unix:$run/foxbat-qmp.sock,server,nowait"
