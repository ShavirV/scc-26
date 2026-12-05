#!/usr/bin/env bash
# Removes the dry-run VMs, their disks and the three mesh networks. Asks first.
set -uo pipefail
export LIBVIRT_DEFAULT_URI=qemu:///system
read -r -p "Delete scc-head, scc-compute1, scc-compute2 and their disks? [y/N] " a
[ "$a" = y ] || exit 0
for v in scc-head scc-compute1 scc-compute2; do
    virsh destroy "$v" 2>/dev/null
    virsh undefine "$v" --remove-all-storage --snapshots-metadata 2>/dev/null
done
for n in scc-p1 scc-p2 scc-p3; do virsh net-destroy "$n" 2>/dev/null; virsh net-undefine "$n" 2>/dev/null; done
echo "Removed."
