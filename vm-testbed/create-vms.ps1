<#
.SYNOPSIS  Creates the VirtualBox test-bed VMs (empty, ISO attached) for docs/vm-testbed.md.
.EXAMPLE   .\create-vms.ps1 -Iso C:\isos\Rocky-9.9-x86_64-minimal.iso            # 3 VMs (head + 2 compute)
.EXAMPLE   .\create-vms.ps1 -Iso C:\isos\Rocky-9.9-x86_64-minimal.iso -Single    # 1 VM
#>
param(
    [Parameter(Mandatory)][string]$Iso,
    [switch]$Single,
    [string]$VBox = "C:\Program Files\Oracle\VirtualBox\VBoxManage.exe",
    [string]$Dir = "$env:USERPROFILE\VirtualBox VMs",
    [int]$HeadRamMB = 4096, [int]$ComputeRamMB = 2048, [int]$Cpus = 2
)
$ErrorActionPreference = "Stop"
if (-not (Test-Path $VBox)) { throw "VBoxManage not found at $VBox" }
if (-not (Test-Path $Iso))  { throw "ISO not found: $Iso" }

function New-Vm($name, $ramMB, $diskMB, [scriptblock]$nics) {
    & $VBox createvm --name $name --ostype RedHat_64 --register | Out-Null
    & $VBox modifyvm $name --memory $ramMB --cpus $Cpus --ioapic on --rtcuseutc on `
        --graphicscontroller vmsvga --vram 16 --audio-driver none --usb off --boot1 dvd --boot2 disk
    & $VBox storagectl $name --name SATA --add sata --controller IntelAhci
    $vdi = Join-Path $Dir "$name\$name.vdi"
    & $VBox createmedium disk --filename $vdi --size $diskMB --variant Standard | Out-Null
    & $VBox storageattach $name --storagectl SATA --port 0 --device 0 --type hdd --medium $vdi
    & $VBox storageattach $name --storagectl SATA --port 1 --device 0 --type dvddrive --medium $Iso
    & $nics $name
    Write-Host "created $name"
}

# NIC type 82540EM (Intel PRO/1000) gives the predictable names enp0s3, enp0s8, enp0s9 used by inventories/vm-test.
$ssh = { param($n) & $VBox modifyvm $n --natpf1 "ssh,tcp,127.0.0.1,2222,,22" --natpf1 "grafana,tcp,127.0.0.1,3000,,3000" --natpf1 "prom,tcp,127.0.0.1,9090,,9090" }

if ($Single) {
    New-Vm "scc-head" $HeadRamMB 40960 { param($n)
        & $VBox modifyvm $n --nic1 nat --nictype1 82540EM
        & $ssh $n }
    return
}
New-Vm "scc-head" $HeadRamMB 40960 { param($n)
    & $VBox modifyvm $n --nic1 nat --nictype1 82540EM
    & $VBox modifyvm $n --nic2 intnet --intnet2 scc-p1 --nictype2 82540EM
    & $VBox modifyvm $n --nic3 intnet --intnet3 scc-p2 --nictype3 82540EM
    & $ssh $n }
# Full mesh: p1 = head<->compute1, p2 = head<->compute2, p3 = compute1<->compute2. No VM has more than one NAT adapter.
New-Vm "scc-compute1" $ComputeRamMB 20480 { param($n)
    & $VBox modifyvm $n --nic1 intnet --intnet1 scc-p1 --nictype1 82540EM
    & $VBox modifyvm $n --nic2 intnet --intnet2 scc-p3 --nictype2 82540EM }
New-Vm "scc-compute2" $ComputeRamMB 20480 { param($n)
    & $VBox modifyvm $n --nic1 intnet --intnet1 scc-p2 --nictype1 82540EM
    & $VBox modifyvm $n --nic2 intnet --intnet2 scc-p3 --nictype2 82540EM }
Write-Host "Done. Start each VM and install Rocky (docs/vm-testbed.md, step 3)."
