#!/bin/bash
# Boot Foxbat in QEMU.
# DISPLAY_MODE=none ./run-qemu.sh   -> headless;  default opens a window.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
img="$root/images"
size="${SIZE:-1280x800}"   # the guest keeps this screen size; the window scales it
run="${RUN_DIR:-${TMPDIR:-/tmp}}"
disk="${DISK:-$img/chromiumos-base.qcow2}"
if [ ! -f "$disk" ]; then
  qemu-img create -q -f qcow2 -F raw -b "$img/R161-16913/chromiumos_test_image.bin" "$disk"
fi
extra=()
# EXTRA_DISK=path.qcow2 attaches a second disk (vdb).
[ -n "${EXTRA_DISK:-}" ] && extra=(-drive "if=none,id=hd2,format=qcow2,discard=unmap,file=$EXTRA_DISK" -device virtio-blk-pci,drive=hd2)
exec qemu-system-aarch64 \
  -name Foxbat -machine virt -accel hvf -cpu host -smp "${CPUS:-8}" -m "${MEM:-6144}" \
  -kernel "${KERNEL:-$img/vmlinuz-7.3.7-foxbat}" \
  -append "root=${ROOTDEV:-/dev/vda3} rootwait ${ROOTMODE:-ro} noresume init=${INIT:-/sbin/init} ${CROS_ARGS-cros_efi cros_debug} noinitrd console=tty1 console=ttyAMA0,115200 loglevel=6 arm64.nopauth virtio_gpu.width=${size%x*} virtio_gpu.height=${size#*x} ${EXTRA_CMDLINE:-}" \
  -drive "if=none,id=hd,format=qcow2,discard=unmap,file=$disk" -device virtio-blk-pci,drive=hd ${extra[@]+"${extra[@]}"} \
  -audiodev "${AUDIO:-coreaudio},id=snd" -device virtio-sound-pci,audiodev=snd \
  -device virtio-gpu-pci,xres=${size%x*},yres=${size#*x},edid=off \
  -device qemu-xhci -device usb-kbd -device usb-tablet -device virtio-rng-pci \
  -netdev user,id=n,hostfwd=tcp:127.0.0.1:${SSH_PORT:-9222}-:22 -device virtio-net-pci,netdev=n \
  -display "${DISPLAY_MODE:-cocoa,show-cursor=on,zoom-to-fit=on}" \
  -chardev "socket,id=ser,path=$run/foxbat-ser.sock,server=on,wait=off,logfile=$run/foxbat-serial.log" -serial chardev:ser -monitor "unix:$run/foxbat-mon.sock,server,nowait" -qmp "unix:$run/foxbat-qmp.sock,server,nowait"
