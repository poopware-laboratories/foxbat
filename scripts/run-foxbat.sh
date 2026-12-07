#!/bin/bash
# Boot the merged Foxbat (ChromiumOS + Gentoo, one root) from slot B.
root="$(cd "$(dirname "$0")/.." && pwd)"
export DISK="$root/images/foxbat.qcow2" ROOTDEV=/dev/vda5 ROOTMODE=rw
# SELinux is permissive for now: the merged files have no ChromiumOS labels.
export EXTRA_CMDLINE="enforcing=0 ${EXTRA_CMDLINE:-}"
exec "$root/scripts/run-qemu.sh"
