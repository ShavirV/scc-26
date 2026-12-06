# VirtualBox test bed

> On Linux (Arch/CachyOS, Ubuntu, Fedora) prefer KVM/libvirt: see `docs/dry-run-cachyos.md`. This page is for VirtualBox (Windows, macOS Intel).

Goal: rehearse the whole deployment on throw-away VMs that copy the real cluster's *shape*: full-mesh network without a switch,
head NAT uplink, Rocky 9.9, Slurm, NFS, Lmod, monitoring, builds. A VM tells you nothing about Zen 5 performance, `znver5`,
SMT/governor effects or 10G speed. Those stay unverified until the hardware arrives.

## Which laptop?
| Laptop | Can run the VM test? |
|---|---|
| Windows 10/11 | Yes: VirtualBox + `create-vms.ps1`. Use the built-in OpenSSH (`ssh`, `scp`) in PowerShell or Windows Terminal. |
| Ubuntu / Arch | Yes: VirtualBox + `create-vms.sh` (on Arch: `virtualbox` + `virtualbox-host-modules-arch`; on Ubuntu `virtualbox`). KVM/libvirt also works but the scripts here target VirtualBox. |
| macOS Intel | Yes, `create-vms.sh`. |
| macOS Apple Silicon | **No x86 VMs** (VirtualBox 7.x there only runs ARM guests). Use another teammate's machine, or an aarch64 Rocky 9.9 VM in UTM: roles and Slurm get tested, but not x86-specific recipes (OpenBLAS targets, AOCC/AOCL). |
Only **one** machine needs to run the VMs. Everyone else works against the real cluster, from any OS, because the controller is the **head
node**: laptops just `ssh deploy@<head uplink address>` (Windows: PowerShell/VS Code Remote-SSH; macOS/Linux: terminal). Ansible itself
is not run on Windows. Git hygiene across OSes: `.gitattributes` forces LF line endings (CRLF breaks shell scripts); do not zip the repo on
Windows to move it between machines, use `git clone` on the head. File modes (`chmod +x`) survive Git but not zip files.

## Pick a size
| Option | VMs | RAM | Disk | Tests |
|---|---|---|---|---|
| **Full (recommended)** | head + 2 compute | 4 + 2 + 2 GB, 2 vCPU each | 40 + 20 + 20 GB | everything incl. mesh routing, failover, NFS, multi-node Slurm/MPI |
| **Single** | 1 | 4 GB, 2 vCPU | 40 GB | roles, Slurm (1 node), Lmod, builds, monitoring; not network/NFS/multi-node |
If the host has under 12 GB free RAM start with Single. Compiling OpenBLAS on 2 vCPUs takes 20-40 minutes.

## 1. Prerequisites
- VirtualBox 7.x, hardware virtualisation enabled in BIOS. (Windows Hyper-V/WSL2 on = VirtualBox is slower but works.)
- Rocky 9.9 **minimal** ISO: `https://dl.rockylinux.org/pub/rocky/9/isos/x86_64/Rocky-9.9-x86_64-minimal.iso` (search the Rocky site if moved). See `docs/os-pinning.md`.

## 2. Create the VMs
Windows (PowerShell; allow the script once with `Set-ExecutionPolicy -Scope Process Bypass`):
```powershell
cd hpc-cluster\vm-testbed
.\create-vms.ps1 -Iso C:\isos\Rocky-9.9-x86_64-minimal.iso          # add -Single for one VM
```
Linux/macOS: `./vm-testbed/create-vms.sh ~/isos/Rocky-9.9-x86_64-minimal.iso` (`--single` for one VM).
Result: `scc-head` (NAT + internal nets `scc-p1`, `scc-p2`), `scc-compute1` (`scc-p1`, `scc-p3`), `scc-compute2` (`scc-p2`, `scc-p3`):
that is the three-cable mesh. NAT port forwards on the head: SSH 2222, Grafana 3000, Prometheus 9090. Compute VMs have no internet adapter.

## 3. Install Rocky 9.9 in each VM
Installer: **Installation Destination** automatic; **Software Selection** Minimal Install; **Root** set a password; **User** `deploy`
(tick *Make this user administrator*); **Network & Host Name**: hostname `headnode` / `compute1` / `compute2`, leave network defaults
(the head's NAT adapter gets DHCP; compute nodes need no address, the discovery script assigns it). Reboot, eject the ISO.
Then on each VM: `echo 'deploy ALL=(ALL) NOPASSWD:ALL' | sudo tee /etc/sudoers.d/deploy` and `ip -br link` (expect `enp0s3` first;
`enp0s8`, `enp0s9` on the head). Take a **snapshot of all VMs** now ("clean-os").

## 4. Put the repo on the head and install Ansible
```bash
# from the laptop (Windows PowerShell shown; use `git clone` on the head if the repo is on a Git host)
scp -P 2222 hpc-cluster.zip deploy@127.0.0.1:
ssh -p 2222 deploy@127.0.0.1
# on the head
sudo dnf install -y git unzip python3-pip
unzip hpc-cluster.zip && cd hpc-cluster
pip3 install --user -r requirements-controller.txt
ansible-galaxy collection install -r requirements.yml
exec $SHELL -l
ssh-keygen -t ed25519 -N '' -f ~/.ssh/id_ed25519
export ANSIBLE_INVENTORY=inventories/vm-test/hosts.yml        # Single: inventories/vm-single/hosts.yml (skip step 5)
```

## 5. Bring up the mesh (this is the real procedure, rehearsed)
```bash
python3 scripts/discover-links.py auto --user deploy --apply   # expect: head<->compute ports found, compute nodes get head-link IPs
```
It prints `network_mesh_ports` for every VM. Paste them into `inventories/vm-test/host_vars/<vm>.yml` in place of the `REPLACE_...` values
(and `network_wan_ifname` on the head). Check with `grep -rn REPLACE inventories/vm-test` (no output). Then:
```bash
ansible-playbook playbooks/infrastructure.yml --tags network --limit headnode   # the head must have its link addresses first
ping -c2 10.77.1.2; ping -c2 10.77.2.2          # the b_ip of the head links in network_mesh_links (10.77.x scheme by default)
ssh-copy-id deploy@10.77.1.2; ssh-copy-id deploy@10.77.2.2
ansible-playbook playbooks/infrastructure.yml --tags network
ssh deploy@10.77.1.2 'ping -c2 1.1.1.1; ip route get 10.77.0.3'    # internet via head NAT; route to compute2 via the direct cable
ansible-playbook playbooks/validate.yml --tags infra
```
Failover test: in VirtualBox disconnect compute1's adapter 2 (Devices -> Network -> uncheck *Cable Connected*) and ping compute2 from compute1:
it should keep working via the head (higher latency/hops), and return to the direct path when reconnected.

## 6. Deploy and validate, stage by stage
Fix each failure before the next stage; `-vv` for detail.
```bash
ansible-playbook playbooks/infrastructure.yml      # base, chrony, users, ssh, nfs, scratch, tuning (reboots may be requested)
ansible-playbook playbooks/services.yml            # Lmod, munge, Slurm (builds Slurm RPMs on the head: slow)
ansible-playbook playbooks/monitoring.yml
ansible-playbook playbooks/software.yml
ansible-playbook playbooks/validate.yml
ansible-playbook playbooks/build-software.yml      # vm-gcc14-openblas (20-40 min)
sudo -iu teamlead
hpc bench build blas-dgemm --stack vm-gcc14-openblas
hpc bench run blas-dgemm --stack vm-gcc14-openblas --preset smoke --wait
hpc bench compare blas-dgemm --preset smoke
```
MPI (Full only): `ansible-playbook playbooks/build-software.yml -e '{"software_stacks":["vm-gcc14-mpich-openblas"]}'`, then build and run
`mpi-pingpong` (preset `two-nodes`), or set `validate_perf_mpi_stack` and run `validate.yml --tags perf`. Grafana: <http://127.0.0.1:3000>.
Roll back with the snapshot and run `site.yml` once to test a from-scratch rebuild.

## What to expect and report back
Expect failures: the roles have never run on Rocky. Send the failing task name and `-vv` text. Likely suspects: package names, Slurm
RPM build dependencies, repository resolution (`dnf makecache` task), Grafana/Prometheus downloads, nmcli route/dummy options, the
discovery script on VirtualBox NICs. **VM-only differences** (not for the real inventory): MTU 1500, 2 cores, no SMT, no cpufreq,
`native` compile profile, trust-first-use, `deploy` user.
