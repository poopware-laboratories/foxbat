#!/bin/bash
# Open a root shell in the running Foxbat VM, or run a command: ./scripts/ssh.sh uptime
root="$(cd "$(dirname "$0")/.." && pwd)"
exec ssh -i "$root/.vm/vmkey" -p "${VM_PORT:-9222}" -o IdentitiesOnly=yes -o StrictHostKeyChecking=no \
  -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=5 root@127.0.0.1 "$@"
