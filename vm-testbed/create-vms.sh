#!/usr/bin/env bash
# Same as create-vms.ps1 for Linux, macOS (Intel) and WSL-with-VBoxManage-in-PATH.
#   ./create-vms.sh /path/to/Rocky-9.9-x86_64-minimal.iso [--single]
set -euo pipefail
ISO=${1:?usage: create-vms.sh ISO [--single]}
SINGLE=${2:-}
VBM=${VBOXMANAGE:-VBoxManage}
DIR=$("$VBM" list systemproperties | sed -n 's/^Default machine folder: *//p')
HEAD_RAM=${HEAD_RAM_MB:-4096}; COMPUTE_RAM=${COMPUTE_RAM_MB:-2048}; CPUS=${CPUS:-2}

new_vm() {  # name ram disk_mb
    "$VBM" createvm --name "$1" --ostype RedHat_64 --register >/dev/null
    "$VBM" modifyvm "$1" --memory "$2" --cpus "$CPUS" --ioapic on --rtcuseutc on --graphicscontroller vmsvga \
        --vram 16 --audio-driver none --usb off --boot1 dvd --boot2 disk
    "$VBM" storagectl "$1" --name SATA --add sata --controller IntelAhci
    "$VBM" createmedium disk --filename "$DIR/$1/$1.vdi" --size "$3" --variant Standard >/dev/null
    "$VBM" storageattach "$1" --storagectl SATA --port 0 --device 0 --type hdd --medium "$DIR/$1/$1.vdi"
    "$VBM" storageattach "$1" --storagectl SATA --port 1 --device 0 --type dvddrive --medium "$ISO"
}
nat() { "$VBM" modifyvm "$1" --nic1 nat --nictype1 82540EM \
    --natpf1 "ssh,tcp,127.0.0.1,2222,,22" --natpf1 "grafana,tcp,127.0.0.1,3000,,3000" --natpf1 "prom,tcp,127.0.0.1,9090,,9090"; }
intnet() { "$VBM" modifyvm "$1" "--nic$2" intnet "--intnet$2" "$3" "--nictype$2" 82540EM; }

new_vm scc-head "$HEAD_RAM" 40960
nat scc-head
if [ "$SINGLE" != "--single" ]; then
    intnet scc-head 2 scc-p1; intnet scc-head 3 scc-p2
    new_vm scc-compute1 "$COMPUTE_RAM" 20480; intnet scc-compute1 1 scc-p1; intnet scc-compute1 2 scc-p3
    new_vm scc-compute2 "$COMPUTE_RAM" 20480; intnet scc-compute2 1 scc-p2; intnet scc-compute2 2 scc-p3
fi
echo "Created. Start the VMs and install Rocky (docs/vm-testbed.md, step 3)."
