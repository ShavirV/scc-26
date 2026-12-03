# VirtualBox test bed (Windows host)

Goal: rehearse the whole deployment on throw-away VMs that copy the real cluster's *shape*: no switch, head bridges two links,
NATs to the internet, computes reach the internet only through the head, Rocky 9.5, Slurm, NFS, Lmod, monitoring, builds.
A VM cannot tell you anything about Zen 5 performance, `znver5`, SMT/governor effects or the 10G network speed. Those stay
unverified until the real hardware.

## Pick a size
| Option | VMs | RAM | Disk | Tests |
|---|---|---|---|---|
| **Full (recommended)** | head + 2 compute | 4 + 2 + 2 GB, 2 vCPU each | 40 + 20 + 20 GB | everything, incl. network order, NFS, multi-node Slurm/MPI |
| **Single** | 1 | 4 GB, 2 vCPU | 40 GB | roles, Slurm (1 node), Lmod, builds, monitoring; not network/NFS/multi-node |
If the host has under 12 GB of free RAM, start with Single, then try Full. Compiling OpenBLAS on 2 vCPUs takes 20-40 minutes.

## 1. Host prerequisites
- VirtualBox 7.x, virtualization enabled in BIOS. If Windows Hyper-V/WSL2/Memory Integrity is on, VirtualBox still works but runs
  slower; that is acceptable here.
- Windows 10/11 OpenSSH client (`ssh`, `scp` in PowerShell) for talking to the head.
- Rocky 9.5 **minimal** ISO. 9.5 is now in the vault: try
  `https://dl.rockylinux.org/vault/rocky/9.5/isos/x86_64/Rocky-9.5-x86_64-minimal.iso` (search the Rocky site if the path moved).
  Use 9.5, not the latest, to match the real cluster.

## 2. Create the VMs
Unzip the repo on Windows, then in PowerShell (allow scripts for this session once: `Set-ExecutionPolicy -Scope Process Bypass`):
```powershell
cd hpc-cluster\vm-testbed
.\create-vms.ps1 -Iso C:\isos\Rocky-9.5-x86_64-minimal.iso          # add -Single for one VM
```
It creates `scc-head` (NAT + two internal networks `scc-p1`, `scc-p2` with promiscuous mode allowed, needed for bridging),
`scc-compute1` (only `scc-p1`) and `scc-compute2` (only `scc-p2`), with port forwards to the head: SSH 2222, Grafana 3000,
Prometheus 9090. The compute VMs deliberately have **no** internet adapter.

## 3. Install Rocky 9.5 in each VM
Start each VM and in the installer: language/keyboard as you like; **Installation Destination**: automatic; **Software Selection**:
Minimal Install; **Root**: set a password; **User**: create `vmadmin`, tick *Make this user administrator*; **Network & Host Name**:
- `scc-head`: hostname `headnode`; leave the first adapter on DHCP (NAT = the WAN).
- `scc-compute1`: hostname `compute1`; Configure the adapter -> IPv4 *Manual*: address `10.10.0.2`, netmask `255.255.255.0`,
  gateway `10.10.0.1`, DNS `1.1.1.1`.
- `scc-compute2`: hostname `compute2`; address `10.10.0.3`, same netmask/gateway/DNS.
(Single option: hostname `headnode`, defaults otherwise.) Begin installation, reboot, remove the ISO when asked (or Devices ->
Optical Drives -> remove disk). Log in on each VM and run `ip -br link`: the adapters should be `enp0s3` (and `enp0s8`, `enp0s9` on
the head). If the names differ, edit `inventories/vm-test/group_vars/{head,compute}.yml`.

## 4. Put the repository on the head and install Ansible
From PowerShell on Windows (the ZIP of this repo is in `hpc-cluster.zip`):
```powershell
scp -P 2222 hpc-cluster.zip vmadmin@127.0.0.1:
ssh -p 2222 vmadmin@127.0.0.1
```
On the head:
```bash
sudo dnf install -y git unzip python3-pip
unzip hpc-cluster.zip && cd hpc-cluster
pip3 install --user -r requirements-controller.txt
ansible-galaxy collection install -r requirements.yml     # needs internet via the NAT adapter
exec $SHELL -l                                            # pick up ~/.local/bin
ssh-keygen -t ed25519 -N '' -f ~/.ssh/id_ed25519
```
Set the inventory for the session: `export ANSIBLE_INVENTORY=inventories/vm-test/hosts.yml`
(Single: `inventories/vm-single/hosts.yml`, and skip step 5).
Take a **VirtualBox snapshot of every VM now** ("clean-os"): you can roll back and re-run the whole deployment as often as you like.

## 5. Bring up the network, then trust the compute nodes
```bash
ansible-playbook playbooks/infrastructure.yml --tags network -K       # -K = your vmadmin sudo password
ssh-copy-id vmadmin@10.10.0.2; ssh-copy-id vmadmin@10.10.0.3          # compute nodes are now reachable via the bridge
ssh vmadmin@10.10.0.2 'ping -c2 1.1.1.1'                              # internet through the head's NAT?
```
If the compute ping fails, the bridge or NAT is wrong: that is a real finding (`ip -br addr`, `bridge link`, `nft list ruleset` on the head).
Passwordless sudo for `vmadmin` on all three avoids `-K` later: `echo 'vmadmin ALL=(ALL) NOPASSWD:ALL' | sudo tee /etc/sudoers.d/vmadmin`
(run on each VM).

## 6. Deploy and validate, stage by stage
Run one at a time and fix failures before the next. Add `-vv` for detail.
```bash
ansible-playbook playbooks/infrastructure.yml      # base, chrony, users, ssh, nfs, tuning. Reboots may be requested
ansible-playbook playbooks/services.yml            # Lmod, munge, Slurm (builds Slurm RPMs on the head: slow)
ansible-playbook playbooks/monitoring.yml
ansible-playbook playbooks/software.yml
ansible-playbook playbooks/validate.yml            # checks everything above
ansible-playbook playbooks/build-software.yml      # builds vm-gcc14-openblas (20-40 min)
sudo -iu teamlead                                   # then, as the user:
hpc sw stacks; hpc bench build blas-dgemm --stack vm-gcc14-openblas
hpc bench run blas-dgemm --stack vm-gcc14-openblas --preset smoke --wait
hpc bench compare blas-dgemm --preset smoke
```
MPI check (Full only): `ansible-playbook playbooks/build-software.yml -e '{"software_stacks":["vm-gcc14-mpich-openblas"]}'`, then
`hpc bench build mpi-pingpong --stack vm-gcc14-mpich-openblas` and run preset `two-nodes`. Set `validate_perf_mpi_stack` in
`inventories/vm-test/group_vars/all/main.yml` and run `validate.yml --tags perf` for the automated version.
Grafana from Windows: <http://127.0.0.1:3000> (dashboards should be pre-provisioned).
Test pinning and rebuild-from-scratch: revert snapshots and run `site.yml` once.

## What to expect and report back
Expect failures: the roles have never run on Rocky. For each failure send me the task name and the error text (`-vv` output of the failing
task). Likely suspects: package names, Slurm RPM build dependencies, repo resolution for the 9.5 pin (`dnf makecache` task), Grafana/
Prometheus downloads, nmcli bridge options. **VM-only differences** (do not "fix" in the real inventory): MTU 1500, 2 cores, no SMT,
no cpufreq, `native` compile profile, trust-first-use.
