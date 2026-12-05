#!/usr/bin/env bash
# Creates the dry-run VMs with KVM/libvirt (Arch/CachyOS, Ubuntu, Fedora). See docs/dry-run-cachyos.md.
#   ./create-vms-libvirt.sh /var/lib/libvirt/images/Rocky-9.9-x86_64-minimal.iso [--single]
# Mesh: scc-p1 = head<->compute1, scc-p2 = head<->compute2, scc-p3 = compute1<->compute2 (isolated L2, no DHCP).
# The head also gets libvirt's NAT network "default" as its uplink. Extra disk: SCRATCH_GB=5 adds a 2nd disk per VM.
set -euo pipefail
ISO=${1:?usage: create-vms-libvirt.sh ISO [--single]}
SINGLE=${2:-}
export LIBVIRT_DEFAULT_URI=qemu:///system
IMG=${IMG_DIR:-/var/lib/libvirt/images}
HEAD_RAM=${HEAD_RAM_MB:-4096}; COMPUTE_RAM=${COMPUTE_RAM_MB:-2048}; CPUS=${CPUS:-2}; SCRATCH_GB=${SCRATCH_GB:-0}

[ -r "$ISO" ] || { echo "ISO not readable: $ISO (put it in $IMG so the qemu user can read it)"; exit 1; }
[ -e /dev/kvm ] || echo "WARNING: /dev/kvm missing: VMs will be very slow (enable virtualisation in the BIOS)"

osv=generic
for c in rocky9.9 rocky9.8 rocky9.7 rocky9.6 rocky9.5 rocky9-unknown rhel9.5 rhel9.4 rhel9-unknown rhel9.0; do
    if osinfo-query os -f short-id 2>/dev/null | tr -d ' ' | grep -qx "$c"; then osv=$c; break; fi
done
echo "os-variant: $osv"

virsh net-info default >/dev/null 2>&1 || { echo "libvirt network 'default' missing"; exit 1; }
virsh net-start default 2>/dev/null || true
virsh net-autostart default >/dev/null

mk_net() {  # name bridge
    if ! virsh net-info "$1" >/dev/null 2>&1; then
        printf "<network><name>%s</name><bridge name='%s' stp='off' delay='0'/></network>\n" "$1" "$2" > "/tmp/$1.xml"
        virsh net-define "/tmp/$1.xml" >/dev/null
    fi
    virsh net-start "$1" 2>/dev/null || true
    virsh net-autostart "$1" >/dev/null
}
new_vm() {  # name ram disk_gb network...
    local name=$1 ram=$2 disk=$3; shift 3
    local nets=() n extra=()
    for n in "$@"; do nets+=(--network "network=$n,model=virtio"); done
    [ "$SCRATCH_GB" -gt 0 ] && extra=(--disk "path=$IMG/$name-2.qcow2,size=$SCRATCH_GB,format=qcow2,bus=virtio")
    virt-install --name "$name" --memory "$ram" --vcpus "$CPUS" --cpu host-passthrough \
        --disk "path=$IMG/$name.qcow2,size=$disk,format=qcow2,bus=virtio" "${extra[@]}" \
        --cdrom "$ISO" --boot hd,cdrom --os-variant "$osv" --graphics spice \
        "${nets[@]}" --noautoconsole
}

if [ "$SINGLE" = "--single" ]; then
    new_vm scc-head "$HEAD_RAM" 40 default
else
    mk_net scc-p1 virbr-sccp1; mk_net scc-p2 virbr-sccp2; mk_net scc-p3 virbr-sccp3
    new_vm scc-head     "$HEAD_RAM"    40 default scc-p1 scc-p2
    new_vm scc-compute1 "$COMPUTE_RAM" 20 scc-p1 scc-p3
    new_vm scc-compute2 "$COMPUTE_RAM" 20 scc-p2 scc-p3
fi
echo "Created. Open each console with: virt-viewer scc-head (or scc-compute1, scc-compute2)"
