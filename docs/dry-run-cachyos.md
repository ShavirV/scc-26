# Dry run on a CachyOS laptop (KVM, three Rocky 9.9 VMs)

This page lets you do the whole Sunday procedure on three small virtual machines first. You use the same scripts, the same playbooks and the
same checks as on Sunday. The differences are listed in part C. Read part C before you start part D.

The VMs copy the **shape** of the cluster: three nodes, three direct links in a full mesh (no switch), the head with an uplink, and the compute
nodes with no internet except through the head. The VMs cannot test: iLO, BIOS, the RAID controller, Zen 5 behaviour, 10 Gb speed and real
benchmark performance.

I use KVM with libvirt, not VirtualBox. KVM is part of the Linux kernel. It is faster, and it needs no extra kernel module for the CachyOS kernel.

## Part A. Prepare the laptop (one time)

### A.1 Check the laptop
**Do:**
```bash
lscpu | grep -i -E 'virtualization|model name'
ls -l /dev/kvm
free -h | sed -n 2p
df -h /var/lib/libvirt/images 2>/dev/null || df -h /var
```
**Check:** `Virtualization` shows `AMD-V` or `VT-x`. `/dev/kvm` exists. You have at least 12 GB of RAM (the VMs use 8 GB) and 80 GB of free disk.

**If the check fails:** Enable virtualization (SVM or VT-x) in the laptop BIOS. Restart. Do A.1 again. With less than 12 GB of RAM, use the single-VM option (`--single`, see D.1).

### A.2 Install KVM and libvirt
**Do:**
```bash
sudo pacman -S --needed qemu-full libvirt virt-install virt-viewer dnsmasq nftables libosinfo edk2-ovmf
sudo systemctl enable --now libvirtd.service
sudo usermod -aG libvirt "$USER"
```
Log out and log in again (or restart the laptop). Then:
```bash
echo 'export LIBVIRT_DEFAULT_URI=qemu:///system' >> ~/.bashrc    # for fish: set -Ux LIBVIRT_DEFAULT_URI qemu:///system
export LIBVIRT_DEFAULT_URI=qemu:///system
virsh net-start default 2>/dev/null; virsh net-autostart default
virsh net-list --all
```
**Check:** `virsh net-list --all` shows the network `default` as `active` and `yes` for autostart. The command `id | grep libvirt` shows the group.

**If the check fails:**
- A question about `iptables` and `iptables-nft` conflict: answer yes to replace `iptables` with `iptables-nft`.
- `default` does not start: run `sudo systemctl restart libvirtd`, then `virsh net-start default` again.
- You use `ufw` or `firewalld` on the laptop: the VMs can have no internet. Run `sudo ufw allow in on virbr0` and `sudo ufw route allow in on virbr0` (ufw), or `sudo firewall-cmd --zone=libvirt --add-masquerade` (firewalld).
- Docker is installed: Docker rules can block bridge traffic. Stop Docker for the test: `sudo systemctl stop docker docker.socket`.

### A.3 Get the Rocky 9.9 ISO
**Do:**
```bash
cd /var/lib/libvirt/images
sudo curl -LO https://dl.rockylinux.org/pub/rocky/9/isos/x86_64/Rocky-9.9-x86_64-minimal.iso
sudo curl -LO https://dl.rockylinux.org/pub/rocky/9/isos/x86_64/CHECKSUM
grep '^SHA256 (Rocky-9.9-x86_64-minimal.iso)' CHECKSUM | sed 's/^SHA256 (\(.*\)) = \(.*\)$/\2  \1/' | sha256sum -c -
```
**Check:** The last command prints `Rocky-9.9-x86_64-minimal.iso: OK`.

**If the check fails:** If the download gives `404`, the path moved. Find the 9.9 minimal ISO on the Rocky website. If the site now offers a newer 9.x, you can use it: set `base_expected_os_version` to the version in `inventories/vm-test/group_vars/all/main.yml`. If the checksum does not match, download the ISO again. Do not use an ISO that fails the check.

### A.4 Make sure the repo on your laptop is up to date
**Do:** In the repo folder on the laptop: `git status`. Copy the files of the newest `hpc-cluster.zip` into the repo folder if you did not do it yet. Commit them.

**Check:** `ls docs/sunday-guide.md docs/dry-run-cachyos.md vm-testbed/create-vms-libvirt.sh` shows the three files.

## Part B. Create the VMs

### B.1 Create
**Do:** In the repo folder on the laptop:
```bash
./vm-testbed/create-vms-libvirt.sh /var/lib/libvirt/images/Rocky-9.9-x86_64-minimal.iso
```
The script creates three networks (`scc-p1`, `scc-p2`, `scc-p3`) and three VMs. The sizes: head 4 GB RAM, 2 CPUs, 40 GB disk. Compute 1 and compute 2: 2 GB RAM, 2 CPUs, 20 GB disk.

**Check:**
```bash
virsh list --all
virsh net-list
virsh domiflist scc-head
virsh domiflist scc-compute1
```
`virsh list` shows 3 VMs `running`. `virsh net-list` shows `default`, `scc-p1`, `scc-p2`, `scc-p3`. The head has 3 interfaces (`default`, `scc-p1`, `scc-p2`). Compute 1 has 2 (`scc-p1`, `scc-p3`).

**Note:** The VM cables match the real cabling: `scc-p1` is cable A (head to compute 1), `scc-p2` is cable B (head to compute 2), `scc-p3` is cable C (compute 1 to compute 2).

### B.2 Install Rocky in each VM
**Do:** Open the console of a VM: `virt-viewer scc-head`. Use the answers of the Sunday guide, section 4.2:
| Item | Value |
|---|---|
| Software Selection | Minimal Install |
| Installation Destination | The one disk. Automatic. |
| Root password | Your choice |
| User | `deploy`, tick **Make this user administrator**, set a password |
| Host name | `headnode`, `compute1`, `compute2` |
| Network (head) | Switch on the port that gets an address. It is the first port (it shows `192.168.122.x`). |
| Network (compute) | Do nothing. |

Press **Begin Installation**. When it finishes, press **Reboot System**.

**Check:** Each VM shows a login prompt. Log in as `deploy`.

**Note:** Do the install of the three VMs one after another. You can run all three in parallel if you open three `virt-viewer` windows.

### B.3 Quick tests and the sudo setting
**Do (on each VM console):** Do the Sunday guide steps **4.4** and **4.5**. Do step **4.6** on the two compute VMs.

**Check:** The same checks as in the guide. On the head also:
```bash
ip -br addr
ping -c 2 1.1.1.1
```
The head has an address `192.168.122.x` and the ping answers.

### B.4 Make a snapshot
**Do:** On the laptop:
```bash
for v in scc-head scc-compute1 scc-compute2; do virsh shutdown "$v"; done
sleep 30; virsh list --all
for v in scc-head scc-compute1 scc-compute2; do virsh snapshot-create-as "$v" clean-os; done
for v in scc-head scc-compute1 scc-compute2; do virsh start "$v"; done
```
**Check:** `virsh snapshot-list scc-head` shows `clean-os`. All VMs are `running` again.

Later, to go back to this point: `virsh shutdown <vm>`, then `virsh snapshot-revert <vm> clean-os`, then `virsh start <vm>`. Do it for all three VMs.

**Note:** After you start the compute VMs again, do step 4.6 again (wake the ports) on both compute VMs.

## Part C. Differences from Sunday

| Sunday guide | Dry run |
|---|---|
| Sections 1, 2, 3 (cables, iLO, BIOS, RAID) | Skip. The VMs have no iLO and no BIOS settings to set. |
| `<HEAD_IP>` | `virsh domifaddr scc-head` on the laptop (it shows `192.168.122.x`). You log in from the laptop directly. |
| Section 5.2 | Use option A (copy from the laptop). |
| Inventory | `inventories/vm-test` instead of `inventories/cluster`. On the head, type once in each terminal: `export ANSIBLE_INVENTORY=inventories/vm-test/hosts.yml` |
| Section 6.2 | Add `--inventory inventories/vm-test`: `sudo python3 scripts/discover-links.py auto --user deploy --apply --inventory inventories/vm-test` |
| Section 6.3 | Edit the files in `inventories/vm-test/host_vars/`. Check with `grep -rn REPLACE inventories/vm-test`. |
| Section 8.2 | Skip. The CPU and memory values are already set for the VMs (2 CPUs, 1 thread per core, 3200 MB head, 1400 MB compute). |
| Section 8.3 | Add your keys in `inventories/vm-test/group_vars/all/main.yml`. |
| MTU | 1500 in the VMs. No change needed. |
| Governor | The VMs have no CPU frequency control. In 9.3 the governor command prints `No such file`. This is normal. |
| Section 10.4 | Use `-c2` and expect `nproc` = 2. The VMs have 2 CPUs. |
| Sections 13 and 14 | The stack is `vm-gcc14-openblas` (not `os-gcc14-openblas`), the MPI stack is `vm-gcc14-mpich-openblas`, and the preset is `tiny`. See D.6. |
| Section 7.6 (iperf3) | Run it. The number is not the real speed. It only shows that the cable works. |
| Section 15 (hardware JSON) | Skip. |

## Part D. Run the procedure

### D.1 Start
**Do:** On the laptop:
```bash
virsh domifaddr scc-head
```
**Check:** The output shows one address, for example `192.168.122.57/24`. Use it as `<HEAD_IP>`.

**Single-VM option:** Create only the head (`./vm-testbed/create-vms-libvirt.sh <ISO> --single`). Use `inventories/vm-single` instead of `inventories/vm-test`. Skip sections 6 and 7 of the Sunday guide, step 4.6 and the mesh checks.

### D.2 Copy the repo and install Ansible
**Do:** Follow the Sunday guide, section 5 (5.1 to 5.4). In 5.2 use option A. In the repo folder on the laptop:
```bash
tar czf - --exclude=.git --exclude=.ansible . | ssh deploy@<HEAD_IP> 'mkdir -p hpc-cluster && tar xzf - -C hpc-cluster'
```
Then on the head, in every new terminal:
```bash
cd ~/hpc-cluster
export ANSIBLE_INVENTORY=inventories/vm-test/hosts.yml
```
**Check:** The tests of section 5. Then `ansible-inventory --graph | head -12` shows `headnode`, `compute1`, `compute2`.

### D.3 Find the ports and set up the network
**Do:** Follow the Sunday guide, sections 6 and 7, with the changes of part C.

**Check:** All checks of sections 6 and 7 pass. In 6.2 the script finds the neighbours on the three mesh networks. The driver column shows `virtio_net` for all ports. The script cannot tell the uplink by the driver here; it takes the port with the default route. In 7.4 the route to `10.77.0.3` shows the port that connects compute 1 to compute 2.

**Known values for this libvirt test bed (cross-check, do not commit them):** the virtio NICs appear in PCI order, so the discovery script
normally prints: head uplink `enp1s0`, head to compute 1 `enp2s0`, head to compute 2 `enp3s0`; compute 1 to head `enp1s0`, to compute 2 `enp2s0`;
compute 2 to head `enp1s0`, to compute 1 `enp2s0`. If the script prints other names, trust the script.

### D.4 Test a cable failure
This test is only possible in the dry run.

**Do:** On the laptop:
```bash
virsh domiflist scc-compute1
```
Find the line with the network `scc-p3`. Note the name in the first column (for example `vnet5`). Then:
```bash
virsh domif-setlink scc-compute1 <vnetN> down
```
On the head:
```bash
ssh compute1 'ip route get 10.77.0.3; ping -c 3 10.77.0.3'
```
**Check:** The ping works. The route now goes through the port to the head (the longer way). Then restore the cable:
```bash
virsh domif-setlink scc-compute1 <vnetN> up
```
and run the same command again. The route goes back to the direct port.

**If the check fails:** If the ping fails after the cable is down, the backup route is missing. Show `ip route` on compute 1 and send it to the repo maintainer.

### D.5 Run the rest of the procedure
**Do:** Follow the Sunday guide, sections 9, 10, 11 and 12 with the changes of part C. After each section, do its **Check**.

**Expected differences:**
- Section 9.2: The restart of the head disconnects your SSH session. Log in again.
- Section 10.1: The head builds Slurm. This can take 30 to 60 minutes with 2 CPUs.
- Section 10.3: Use the real `RealMemory` value if `sinfo` shows `drain`.

### D.6 Build and run the benchmarks
**Do:**
```bash
ansible-playbook playbooks/build-software.yml        # builds vm-gcc14-openblas (30 to 60 min with 2 CPUs)
sudo -iu teamlead
hpc bench build blas-dgemm --stack vm-gcc14-openblas
hpc bench run blas-dgemm --stack vm-gcc14-openblas --preset tiny --wait
hpc bench compare blas-dgemm --preset tiny
hpc bench build mem-triad --stack vm-gcc14-openblas
hpc bench run mem-triad --stack vm-gcc14-openblas --preset tiny --wait
hpc bench compare mem-triad --preset tiny
exit
```
**Check:** Both compare tables show one line with a number and no `INVALID`.

**MPI test:**
```bash
ansible-playbook playbooks/build-software.yml -e '{"software_stacks":["vm-gcc14-mpich-openblas"]}'
sudo -iu teamlead
hpc bench build mpi-pingpong --stack vm-gcc14-mpich-openblas
hpc bench run mpi-pingpong --stack vm-gcc14-mpich-openblas --preset two-nodes --wait
hpc bench compare mpi-pingpong
exit
```
**Check:** A bandwidth and a latency number show. No `INVALID`.

### D.7 Run the full check
**Do:**
```bash
ansible-playbook playbooks/validate.yml
ansible-playbook playbooks/validate.yml --tags perf -e validate_perf_mpi_stack=vm-gcc14-mpich-openblas
```
**Check:** Both runs end with `failed=0` for every node.

### D.8 Rebuild from zero
**Do:** Go back to the snapshot (B.4). Then do D.2 to D.7 again, without looking at the notes.

**Check:** You finish without help. Write down every step where you stopped. Fix the guide for those steps.

## Part E. When something fails
1. Stop. Do not run the next step.
2. Copy the first line with `FAILED` or `fatal`, and run the same command again with `-vv`.
3. Keep the name of the task and the error text. Send them to the repo maintainer.
4. Go back to the snapshot only if the node is in a bad state. Most steps can run again.

| Problem | Action |
|---|---|
| `virsh` asks for a password | Log out and in again after A.2. Check `id | grep libvirt` and `echo $LIBVIRT_DEFAULT_URI`. |
| `virt-install` says it cannot access the ISO | Put the ISO in `/var/lib/libvirt/images`. Run `sudo chmod 644 <ISO>`. |
| The VM starts the installer again after the install | The ISO is attached. This is normal if the disk is not first. Run `virsh destroy <vm>`, `virsh edit <vm>` and check that the disk entry comes before the cdrom, or `virsh change-media <vm> sda --eject`. |
| The head has no `192.168.122.x` address | Run `virsh net-start default`. Restart the head VM. |
| No neighbours in 6.2 | Do step 4.6 (wake the ports) on both compute VMs. Check `virsh domiflist` for the three mesh networks. |
| `ping 1.1.1.1` fails on a compute VM | The head NAT is not up. Do 7.1 again and check `network_wan_ifname`. |
| The VM is very slow | Check `ls /dev/kvm`. Close other programs. |

## Part F. Remove the test bed
**Do:** `./vm-testbed/destroy-vms-libvirt.sh`

**Check:** `virsh list --all` shows no `scc-` VM. `virsh net-list --all` shows no `scc-p` network.
