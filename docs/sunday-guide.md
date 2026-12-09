# Sunday guide: from boxes to a working cluster

Read this guide from top to bottom. Do not skip steps. Do not change the order.

## 0. Before you start

### 0.1 How to use this guide
- Do one step at a time.
- Each step has **Do**, **Check** and **If the check fails**.
- A **Check** tells you what you must see. If you see something else, stop. Go to **If the check fails**.
- Text in `grey code boxes` is typed exactly as shown. Replace words in `<angle brackets>` with your own values.
- The code in this repository has never run on the real hardware. Errors can occur. This is normal. Section 16 tells you what to do.
- Take a photo of every BIOS and iLO page you change.

### 0.2 Words used in this guide
| Word | Meaning |
|---|---|
| **Head** | The server that has the uplink cable. Its name is `headnode`. |
| **Compute 1, Compute 2** | The two other servers. Their names are `compute1` and `compute2`. |
| **Node** | Any one of the three servers. |
| **Uplink** | The cable from the venue network to the head. |
| **Mesh cable** | A cable between two nodes (3 cables in total). |
| **Port** | A network socket on a node. |
| **NIC name** | The name Linux gives to a port, for example `ens1f0`. You do not know these names until the nodes run. |
| **iLO** | The management chip of the server. It has its own network port. |
| **Console** | The screen and keyboard of a node. You can use a monitor and USB keyboard, or the iLO remote console. |
| **Laptop** | Your own computer. Windows, macOS and Linux all work. |
| **Repo** | This repository (`hpc-cluster`). |

### 0.3 What to bring
- [ ] Three DAC cables (1 m) for the mesh. The BOM has four. Put a label on each: `A` (head to compute 1), `B` (head to compute 2), `C` (compute 1 to compute 2). The cables are short: put the three servers next to each other.
- [ ] The uplink cable (RJ45 Ethernet). The head has a 4-port 1 Gb BASE-T card for it.
- [ ] Two RJ45 Ethernet cables for your laptop (one for the venue network, one for iLO). A USB Ethernet adapter helps.
- [ ] A monitor, a video adapter (the servers have VGA at the rear), and a USB keyboard.
- [ ] The Rocky Linux **9.9 minimal ISO** on your laptop (iLO can mount it for you, see 2.6). A USB stick with the ISO is the backup. Write it as a bootable disk (Windows: Rufus, DD mode. macOS/Linux: `sudo dd if=Rocky-9.9-x86_64-minimal.iso of=/dev/<stick> bs=4M status=progress`). Use 9.9, the release the inventory expects.
- [ ] The repo on your laptop (as a Git clone or as `hpc-cluster.zip`).
- [ ] Your SSH public key and the public keys of the team (see 0.4).
- [ ] The venue network facts: Does it give addresses automatically (DHCP)? Does it need a fixed address? Is there a proxy or a login page? Ask the venue staff.
- [ ] A printed copy of this guide and of the fill-in sheet (section 17).

### 0.4 Make an SSH key (do this at home)
Do this on each laptop, if you have no key.
- Windows (PowerShell), macOS, Linux: `ssh-keygen -t ed25519`
- Press Enter at every question.
- Show the **public** key: macOS/Linux `cat ~/.ssh/id_ed25519.pub`. Windows `type $env:USERPROFILE\.ssh\id_ed25519.pub`.
- The public key is one line that starts with `ssh-ed25519`. Keep these lines. You need them in step 8.3.
- Never copy the file **without** `.pub`. It is your private key.

### 0.5 Time plan
| Part | Time |
|---|---|
| Cabling, iLO, BIOS (3 nodes) | 60 to 90 min |
| Install Rocky (3 nodes) | 30 min |
| Network discovery and network | 30 min |
| Infrastructure, Slurm, monitoring | 60 to 90 min |
| First software build | 30 to 60 min |

---

## 1. Place and cable the nodes

### 1.1 Cable the mesh
**Do:**
1. Put the nodes in the rack. Connect power.
2. Find the 10 Gb SFP+ ports. The head has 2 on its 10Gb 2-port SFP+ card. Each compute node has 2 on its OCP card.
3. Connect cable `A` between the head and compute 1. Use one SFP+ port on each node.
4. Connect cable `B` between the head and compute 2. Use the other SFP+ port on the head.
5. Connect cable `C` between compute 1 and compute 2. Use the other SFP+ port on each compute node.
6. Connect the uplink cable to the head. Use port 1 of the 4-port 1 Gb BASE-T card.
7. Do not connect the iLO ports yet.

**Check:** Every node has 2 mesh cables (both SFP+ ports used). The head also has the uplink. The compute nodes have no other cable. The cable labels match the list above.

**If the check fails:** Do not guess. Count the ports on each node. Ask the team lead.

### 1.2 Write down the port positions
**Do:** Write on paper: for cable `A`, `B` and `C`, the physical port position on each end (for example "OCP card, port 1"). You need this if section 8 fails.

---

## 2. Set up iLO (optional but useful)

iLO gives you remote power control, a remote console and virtual media (it can mount the ISO from your laptop). The BOM includes an iLO Advanced license for every node, so all three functions work. You can skip iLO. You can do every step in this guide with a monitor and keyboard. If you skip iLO, go to section 3.

**Note:** The screens below are for HPE iLO 6 on Gen11 servers. Names can differ on your firmware. Use the closest name.

### 2.1 Find the iLO password
**Do:** Find the pull-out tag on the front of the server. It shows the iLO factory password. The user name is `Administrator`.

**Check:** You have the password for all three nodes written down.

### 2.2 Set a fixed iLO address (no switch, so no DHCP)
**Do** on each node, using the monitor and keyboard:
1. Start the node. When the HPE logo shows, press `F9` many times.
2. Open **System Utilities** → **System Configuration** → **iLO 6 Configuration Utility** → **Network Options**.
3. Set **DHCP Enable** to **Off**.
4. Set the IP address. Head: `192.168.100.11`. Compute 1: `192.168.100.12`. Compute 2: `192.168.100.13`.
5. Set the subnet mask to `255.255.255.0`. Leave the gateway empty.
6. Press `F12` to save. Confirm. The iLO restarts.

**Check:** The iLO Network Options page shows your address after the restart.

**If the check fails:** Use the monitor and keyboard for the rest of the guide. Skip the iLO web page.

### 2.3 Open the iLO web page
**Do:**
1. Set the fixed address `192.168.100.100`, mask `255.255.255.0`, on the Ethernet port of your laptop.
2. Connect your laptop to the iLO port of one node with the Ethernet cable.
3. Open `https://192.168.100.11` (use `.12` or `.13` for the other nodes).
4. Accept the certificate warning.
5. Log in with `Administrator` and the factory password.

**Check:** You see the iLO overview page with the node health.

### 2.4 Change the iLO password and name
**Do:**
1. Open **Administration** → **User Administration**. Change the password of `Administrator`. Write the new password on the fill-in sheet.
2. Open **Network** and set the iLO hostname to `ilo-headnode`, `ilo-compute1` or `ilo-compute2`.
3. Do **not** update the firmware now. Update the firmware only when a node does not start (see section 16).

### 2.5 Use the remote console
**Do:** Open **Remote Console & Media**. Start the **HTML5 Console**.

**Check:** You see the screen of the node. You can type in it.

**If the check fails:** A message can say you need a license. Open **Administration** → **Licensing** and check that iLO Advanced is active. If it is not, use the monitor and keyboard.

### 2.6 Mount the Rocky ISO (replaces the USB stick)
**Do:** In the remote console, open **Virtual Media** (or the CD/DVD menu). Choose **Local ISO file** (or **Virtual Media URL**). Select the Rocky 9.9 ISO on your laptop.

**Check:** The iLO page shows the ISO as connected. In section 4.1 the boot menu (`F11`) lists the iLO virtual drive.

**Note:** The ISO is 1.9 GB. A 1 Gb link is enough. Keep the browser tab open during the install.

---

## 3. Set the BIOS (all three nodes the same)

All three nodes must have identical BIOS settings. Do the same on every node.

**Note:** These setting names come from published benchmark reports for HPE DL325 Gen11 servers. They are not checked on your nodes. If you cannot find a setting, skip it and write it down.

### 3.1 Open the BIOS
**Do:** Start the node. Press `F9` at the HPE logo. Open **System Utilities** → **System Configuration** → **BIOS/Platform Configuration (RBSU)**.

### 3.2 Check the hardware is seen
**Do:** Open **System Information** (or **Processor** and **Memory** pages).

**Check:**
- The processor is the EPYC model you expect (for example EPYC 9135).
- The memory size matches the BOM: head 64 GB (2 DIMMs), each compute node 128 GB (4 DIMMs).
- Write the CPU model, the memory size and the memory speed on the fill-in sheet.

**If the check fails:** If the memory is smaller than expected, power off, and push the DIMMs in again.

**Note:** Only 2 or 4 of the 12 memory channels have a DIMM. Memory speed is limited. Use NPS = one memory domain per socket. Do not change it before you measure.

### 3.3 Set the performance options
**Do:** Set these options. Use `F10` to save at the end.
| Option | Value |
|---|---|
| **Workload Profile** | **High Performance Compute (HPC)**. If it does not exist: **General Peak Frequency Compute**. |
| **Determinism Control** | **Manual** |
| **Performance Determinism** | **Power Deterministic** |
| **Thermal Configuration** | **Maximum Cooling** |
| **NUMA Memory Domains Per Socket** | **One memory domain per socket** (start value) |
| **AMD SMT Option** | **Enabled** (start value) |
| **Memory Patrol Scrubbing** | **Disabled** |
| **Boot Mode** | **UEFI** |

**Note:** Setting the Workload Profile can change other options. Set the profile first. Then set the others.

**Check:** Open each option again. Each value is as in the table.

### 3.4 Set the boot order
**Do:** Put the USB stick and the iLO virtual drive before the hard disks. Then save and exit.

### 3.5 Make one RAID drive from the two disks (all three nodes the same)
Each node has two 300 GB disks behind an HPE MR408i-o RAID controller. Linux sees no disk until you make a virtual drive. See `docs/storage.md` for the reason.

**Do:**
1. Start the node. Press `F9`. Open **System Utilities** → **System Configuration**.
2. Open the entry for the storage controller (**HPE MR408i-o Gen11**). Open **Main Menu** → **Configuration Management** → **Create Virtual Drive**.
3. Set **Select RAID Level** to **RAID0**.
4. Select **Select Drives**. Select both disks. Apply.
5. Open the advanced options. Set **Strip Size** to **256 KiB**, **Default Write Policy** to **Write Back**, and **Default Read Policy** to **Read Ahead**.
6. Choose **Create Virtual Drive**. Confirm. Choose **Fast Initialization** if the menu asks.

**Check:** **Virtual Drive Management** shows one virtual drive of about 550 GiB, state **Optimal**.

**If the check fails:** If a disk is not listed, the controller can be in another mode or the cable is loose. Do not continue. Ask the team lead.

**Note:** RAID0 has no protection. If one disk fails, the node must be installed again. Use RAID1 only if the team decides so. Use the same RAID level on all three nodes.

---

## 4. Install Rocky Linux 9.9

Install the **head first**. Then compute 1. Then compute 2.

### 4.1 Start the installer
**Do:**
1. Mount the ISO (section 2.6) or put the USB stick in the node. Restart the node. Press `F11` at the HPE logo for the boot menu.
2. Choose the iLO virtual drive or the USB stick. Choose **Install Rocky Linux 9.9**.

**Check:** The installer asks for a language.

### 4.2 Answer the installer
**Do:** Set these items.
| Item | Value |
|---|---|
| Language, keyboard, time zone | Your choice. |
| **Software Selection** | **Minimal Install** |
| **Installation Destination** | Select the one virtual drive (about 550 GiB). Storage configuration: **Automatic**. |
| **Root password** | Set a password. Do not enable root SSH login. |
| **User creation** | User name `deploy`. Tick **Make this user administrator**. Set a password. |
| **Network & Host Name** (head) | Host name `headnode`. Switch **on** the port that has the uplink. See 4.3. |
| **Network & Host Name** (compute) | Host name `compute1` or `compute2`. Do not set up any port. |

Press **Begin Installation**. Wait. Press **Reboot System**. Remove the USB stick.

**Check:** The node shows a login prompt. Log in as `deploy`.

### 4.3 Find the uplink port in the installer (head only)
**Do:** In **Network & Host Name**, look at the ports. The port with the uplink cable shows **Connected**. Switch it on.

**Check:** The port shows an IP address from the venue (DHCP). The uplink port is a 1 Gb BASE-T port (the Linux driver is `tg3`).

**If the venue gives no address:** Use fixed values from the venue staff. Click **Configure** → **IPv4 Settings** → **Manual**. Enter address, mask, gateway and DNS.

### 4.4 Quick test (all nodes)
**Do:** Log in as `deploy` and type:
```bash
cat /etc/os-release | grep -E '^(NAME|VERSION)='
hostnamectl --static
```
**Check:** The output shows `Rocky Linux`, `VERSION="9.9 (Blue Onyx)"`, and the correct host name.

**If the check fails:** If the version is not 9.9, you used the wrong ISO. Install again with the 9.9 ISO. (Other releases: see `docs/os-pinning.md`.)

### 4.5 Make sudo work without a password (all nodes)
**Do:** Type on each node:
```bash
echo 'deploy ALL=(ALL) NOPASSWD:ALL' | sudo tee /etc/sudoers.d/deploy
sudo chmod 440 /etc/sudoers.d/deploy
sudo -n true && echo SUDO-OK
```
**Check:** The output shows `SUDO-OK`.

### 4.6 Wake all ports (compute nodes only)
Compute ports stay down until you start them. The head cannot find a compute node while its ports are down.

**Do:** Type on compute 1 and on compute 2:
```bash
for i in $(ls /sys/class/net | grep -v '^lo$'); do sudo ip link set "$i" up; done
ip -br link
```
**Check:** The list shows the physical ports. Some show `UP` or `LOWER_UP`.

**Note:** This is not permanent. Do it again after every restart until section 9 is done.

### 4.7 Quick test of the uplink (head only)
**Do:** Type on the head:
```bash
ip -br addr
ping -c 3 1.1.1.1
ping -c 3 rockylinux.org
```
**Check:** One port has an IP address from the venue. Both pings answer.

**If the check fails:** The first ping fails: the uplink has no internet. Check the cable and ask the venue. The second ping fails: DNS fails. Ask the venue for the DNS server.

Write the head uplink IP address on the fill-in sheet. You use it as `<HEAD_IP>`.

---

## 5. Install the tools on the head

From now on, use your laptop and log in to the head from there. You can type on the laptop and not on the head console.

### 5.1 Log in to the head
**Do:** Connect your laptop to the venue network (or to the uplink network). Type on the laptop:
```bash
ssh deploy@<HEAD_IP>
```
**Check:** You see the prompt `[deploy@headnode ~]$`.

**If the check fails:** The laptop cannot reach the head. Ask the venue about the rules. Or use the head console.

### 5.2 Get the repo on the head
The repo is private. Use option A (nothing to set up). Options B and C are alternatives.

**Do (option A, copy from your laptop):** Type on the laptop, in the folder of the repo:
```bash
tar czf - --exclude=.git --exclude=.ansible . | ssh deploy@<HEAD_IP> 'mkdir -p hpc-cluster && tar xzf - -C hpc-cluster'
```
Then on the head:
```bash
cd ~/hpc-cluster
```
This keeps the file permissions. It needs no `git` and no GitHub login.

**Do (option B, make the repo public for the day):** Make the repo public in GitHub. Then on the head:
```bash
sudo dnf install -y git
git clone <REPO_URL> hpc-cluster
cd hpc-cluster
```
Make the repo private again after the clone. Check that no secret is in the repo first.

**Do (option C, ZIP):** `scp hpc-cluster.zip deploy@<HEAD_IP>:` then on the head `sudo dnf install -y unzip && unzip hpc-cluster.zip && cd hpc-cluster && chmod +x bin/hpc scripts/*.py benchmarks/*/*.sh slurm-templates/*.sbatch`.

**Check:** `ls` shows `playbooks`, `roles`, `scripts`, `inventories`.

**If the check fails:** If `dnf` says it cannot download packages, read section 16, row "dnf cannot download".

### 5.3 Install Ansible
**Do:**
```bash
sudo dnf install -y python3-pip python3-pyyaml
pip3 install --user -r requirements-controller.txt
ansible-galaxy collection install -r requirements.yml
exec $SHELL -l
cd ~/hpc-cluster
```
**Check:**
```bash
ansible --version | head -1
ansible-galaxy collection list 2>/dev/null | grep -E 'community.general|ansible.posix'
```
The first line shows `ansible [core 2.15` up to `2.18`. The second command shows both collections.

### 5.4 Make an SSH key on the head
**Do:**
```bash
ssh-keygen -t ed25519 -N '' -f ~/.ssh/id_ed25519
```
**Check:** `ls ~/.ssh/id_ed25519.pub` shows the file.

---

## 6. Find the network ports (the main discovery step)

This step replaces all `REPLACE_...` values for the network.

### 6.1 Quick test of the script
**Do:** On the head:
```bash
cd ~/hpc-cluster
sudo python3 scripts/discover-links.py ports
```
**Check:** The output lists the physical ports with a MAC address, a driver, `link=up` or `link=down`, and a speed. The head must show `link=up` on 3 ports (2 mesh cables and the uplink). The two mesh ports use the driver `bnxt_en` (10 Gb). The uplink port uses the driver `tg3` (1 Gb). Each compute node shows `link=up` on 2 ports, both `bnxt_en`.

**If the check fails:**
- Fewer ports with `link=up`: a cable is loose, or in the wrong socket. Push the cable in. Run the command again.
- Use `sudo python3 scripts/discover-links.py ports --blink <PORT_NAME>`. The light of that port flashes for 10 seconds. This shows you the physical port.

### 6.2 Run the discovery
**Do:** Make sure step 4.6 is done on both compute nodes. Type on the head:
```bash
sudo python3 scripts/discover-links.py auto --user deploy --apply
```
The script asks for the password of `deploy` on each compute node. It asks two times for each node. Type the password.

**Check:** The script prints this at the end for **each** node:
```
network_mesh_ports: {compute1: <name>, compute2: <name>}
network_wan_ifname: <name>      (head only)
```
You see 3 blocks: `headnode`, `compute1`, `compute2`. No line starts with `WARNING`.

**If the check fails:**
- `WARNING: incomplete mesh`: a cable is wrong. Do 6.1 again. Fix the cable. Do step 4.6 again. Run 6.2 again.
- `no usable answer from ...`: the password is wrong, or `sudo` on the compute node asks for a password. Do step 4.5 on that node.
- The script finds only one compute node: the other node has its ports down. Do step 4.6 on it.

### 6.3 Write the values in the repo
**Do:**
1. Open the head file: `nano inventories/cluster/host_vars/headnode.yml`
2. Find the line that starts with `network_mesh_ports:`. Replace it with the line from the script output for `headnode`.
3. Find `network_wan_ifname:`. Replace the value with the head `network_wan_ifname` from the script.
4. Save: `Ctrl+O`, `Enter`, `Ctrl+X`.
5. Do the same for `compute1.yml` and `compute2.yml` (they have no `network_wan_ifname`).

**Check:**
```bash
grep -rn REPLACE inventories/cluster/ ; echo "grep-exit=$?"
```
The output shows only `grep-exit=1`. No `REPLACE` line shows.

---

## 7. Configure the network

### 7.1 Network on the head
**Do:**
```bash
ansible-playbook playbooks/infrastructure.yml --tags network --limit headnode
```
**Check:**
```bash
ip -br addr
ip route | head -20
```
The list shows `scc0` with `10.77.0.1`. It shows your two mesh ports with `10.77.1.1/30` and `10.77.2.1/30`. The route list shows routes to `10.77.0.2` and `10.77.0.3`.

**If the check fails:** If Ansible prints an error with `network_mesh_ports`, redo step 6.3. If it says `nmcli` is not found or a module is missing, read section 16.

### 7.2 Test the cables to the compute nodes
**Do:**
```bash
ping -c 3 10.77.1.2
ping -c 3 10.77.2.2
```
**Check:** Both commands answer.

**If the check fails:** The first command fails: cable `A` or compute 1 has a problem. Do step 6.2 again. The second command fails: do the same for compute 2.

### 7.3 Let Ansible log in to the compute nodes
**Do:**
```bash
ssh-copy-id deploy@10.77.1.2
ssh-copy-id deploy@10.77.2.2
```
Type the `deploy` password when asked.

**Check:**
```bash
ssh deploy@10.77.1.2 hostname
ssh deploy@10.77.2.2 hostname
```
The output is `compute1` and `compute2`, with no password question.

### 7.4 Network on the compute nodes
**Do:**
```bash
ansible-playbook playbooks/infrastructure.yml --tags network --limit compute
```
**Check:**
```bash
ssh deploy@10.77.1.2 'ip -br addr; ip route get 10.77.0.3; ping -c 2 1.1.1.1'
```
You see `scc0` with `10.77.0.2`. The route to `10.77.0.3` uses the cable to compute 2 (`dev` shows the name from `network_mesh_ports`, not the head port). The ping to `1.1.1.1` answers (internet through the head).

**If the check fails:** If the ping to the internet fails, check on the head: `sudo nft list ruleset | grep masquerade`. If you see nothing, `network_wan_ifname` is wrong or not set. Redo step 6.3 and run 7.1 again.

### 7.5 Test the full mesh
**Do:**
```bash
ansible-playbook playbooks/validate.yml --tags infra
```
**Check:** The output ends with `failed=0` for every node.

**Note:** At this point some checks (users, time, tuning) can fail because those steps are not done yet. Ignore failures about users, `chronyc` and `tuning`. Fix any failure about **hostname, route or MTU** now. If the MTU check fails, set `network_mtu: 1500` in `inventories/cluster/group_vars/all/main.yml`. Run 7.1 and 7.4 again.

### 7.6 Measure the speed of each cable
**Do:** This is possible after step 8.2 (it installs `iperf3`). Do it later. Type on compute 1: `iperf3 -s`. Then on the head: `iperf3 -c 10.77.1.2`.
**Check:** The result is close to `9.4 Gbits/sec`. Do the same for the other pairs (use `10.77.2.2`, and `10.77.3.2`).

---

## 8. Fill in the hardware values

### 8.1 Read the facts from each node
**Do:** On the head:
```bash
ansible hpc_nodes -b -m shell -a "lscpu | grep -E 'Model name|^Socket|Core|Thread|NUMA node\(s\)'; free -m | sed -n 2p; lsblk -d -o NAME,SIZE,ROTA,MODEL"
```

**Check:** For each node, you see: the CPU model, `Socket(s): 1`, `Core(s) per socket`, `Thread(s) per core: 2`, the memory total in MB, and 1 disk (the RAID drive, about 558 GiB).

Write the numbers on the fill-in sheet.

### 8.2 Edit the host files
**Do:** In each `inventories/cluster/host_vars/<node>.yml` set these values:
| Variable | Value |
|---|---|
| `slurm_sockets` | The `Socket(s)` number (1). |
| `slurm_cores_per_socket` | The `Core(s) per socket` number (16 for EPYC 9135). |
| `slurm_real_memory_mb` | The `total` memory from `free -m`, **minus 4096**. |
| `slurm_threads_per_core` | Delete this line (the default is 2 with SMT on). |

**Note:** The memory value is a safe first guess. You make it exact in step 11.4.

**Check:** `ansible-inventory --host compute1 | grep slurm_` shows your values.

### 8.3 Add the team SSH keys
**Do:** Open `inventories/cluster/group_vars/all/main.yml`. Find `cluster_users`. Put the public keys in `ssh_keys` of `teamlead`, in this form:
```yaml
    ssh_keys:
      - "ssh-ed25519 AAAA... name@laptop"
```
Add one more user per team member if you want separate accounts (see `docs/operations.md`, "Add a user").

**Check:** `grep -c ssh-ed25519 inventories/cluster/group_vars/all/main.yml` shows a number of 1 or more.

### 8.4 Scratch disk
Do nothing. The two disks are one RAID drive (section 3.5). There is no spare disk. Do not add `scratch_devices` to any host file.

---

## 9. Install the base system and users

### 9.1 Run the infrastructure playbook
**Do:**
```bash
ansible-playbook playbooks/infrastructure.yml
```
The run takes 10 to 20 minutes.

**Check:** The last lines show `failed=0` for all three nodes.

**If the check fails:** Read the first line that shows `FAILED` or `fatal`. See section 16.

### 9.2 Restart all nodes
The kernel settings apply after a restart.

**Do:**
```bash
ansible compute -b -m reboot
sudo reboot
```
Wait 3 minutes. Log in to the head again: `ssh deploy@<HEAD_IP>`, then `cd ~/hpc-cluster`.

**Note:** After this restart you do not need step 4.6 again. The network configuration is now permanent.

### 9.3 Quick tests
**Do:**
```bash
ansible hpc_nodes -m ping
ansible hpc_nodes -b -m shell -a 'getent passwd teamlead; df -h /home /opt/hpc | tail -2; chronyc tracking | head -3'
ansible hpc_nodes -b -m shell -a 'cat /sys/kernel/mm/transparent_hugepage/enabled; tuned-adm active; cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor'
ansible-playbook playbooks/validate.yml --tags infra
```
**Check:**
- The first command shows `pong` for three nodes.
- `getent` shows the same `teamlead` line with the same number `2001` on each node.
- On the compute nodes, `/home` and `/opt/hpc` come from `10.77.0.1:` (NFS).
- `chronyc tracking` shows a `Reference ID` line, with no error.
- THP shows `[always]`. `tuned-adm active` shows `hpc-amd`. The governor is `performance`.
- The last command ends with `failed=0` for every node.

### 9.4 Test SSH between the nodes
**Do:**
```bash
sudo -iu teamlead
ssh compute1 hostname && ssh compute2 hostname && ssh headnode hostname
ssh compute1 'ssh compute2 hostname'
exit
```
**Check:** You see the names. No password question comes.

### 9.5 Speed test (now `iperf3` exists)
**Do:** Do step 7.6 for the three cables.

---

## 10. Install Lmod, Munge and Slurm

### 10.1 Run the playbook
**Do:**
```bash
ansible-playbook playbooks/services.yml
```
This takes 15 to 40 minutes. The head builds Slurm.

**Check:** The last lines show `failed=0` for all three nodes.

### 10.2 Quick tests
**Do:**
```bash
ansible hpc_nodes -b -m shell -a 'systemctl is-active munge slurmd'
systemctl is-active slurmctld
sinfo
sudo -iu teamlead srun -N3 --ntasks-per-node=1 hostname
bash -lc 'module --version 2>&1 | head -2'
```
**Check:**
- The services show `active`.
- `sinfo` shows two partitions: `compute*` with 3 nodes, and `workers` with 2 nodes. The state is `idle`.
- `srun` prints three different host names.
- `module --version` shows `Lmod`.

**If the check fails:** If a node is in state `drain` or `inval`, go to 10.3.

### 10.3 Make the memory value exact
**Do:** On the head:
```bash
ansible hpc_nodes -b -m shell -a 'slurmd -C | head -1'
```
Compare the `RealMemory=` number with the value in `host_vars`. The host value must be **equal to or lower than** this number. Change the host value if it is higher. Then:
```bash
ansible-playbook playbooks/slurm.yml --tags slurm
sudo scontrol update nodename=headnode,compute1,compute2 state=resume
sinfo
```
**Check:** All nodes show `idle`.

### 10.4 Test the allocation
**Do:**
```bash
sudo -iu teamlead srun -N1 -n1 -c4 --mem=1G bash -c 'nproc; grep Cpus_allowed_list /proc/self/status'
ansible-playbook playbooks/validate.yml --tags slurm
```
**Check:** `nproc` prints `4`. The validate run ends with `failed=0`.

---

## 11. Install monitoring

### 11.1 Run the playbook
**Do:**
```bash
ansible-playbook playbooks/monitoring.yml
```
**Check:** The last lines show `failed=0`.

### 11.2 Quick tests
**Do:**
```bash
curl -s localhost:9090/-/ready
curl -s localhost:3000/api/health
ansible-playbook playbooks/validate.yml --tags monitoring
```
**Check:** The first command prints `Prometheus Server is Ready.` The second prints JSON with `"database": "ok"`. The third ends with `failed=0`.

### 11.3 Look at the dashboards
**Do:** On your laptop open `http://<HEAD_IP>:3000`.

**Check:** You see Grafana. A dashboard from the repo shows data for 3 nodes.

---

## 12. Prepare the software build

### 12.1 Check vendor files (AOCC/AOCL)
You need these files only for the `vendor-*` stacks. You can skip them and use the open stacks first.

**Do (later, if needed):** On your laptop, download AOCC and AOCL from the AMD website. Accept the license. Copy the files to the head: `scp <file> deploy@<HEAD_IP>:` and then `sudo mkdir -p /opt/hpc/cache/vendor && sudo mv <file> /opt/hpc/cache/vendor/`. See `docs/software-stacks.md`.

### 12.2 Install the build tools
**Do:**
```bash
ansible-playbook playbooks/software.yml
```
**Check:**
```bash
hpc sw check
hpc sw stacks
```
`hpc sw check` prints `stack definition(s) valid`. `hpc sw stacks` lists stacks with `not built`.

---

## 13. Build the first software stack

### 13.1 Build
**Do:**
```bash
ansible-playbook playbooks/build-software.yml
```
This builds `os-gcc14-openblas`. It takes 30 to 60 minutes.

**Check:**
```bash
hpc sw stacks
bash -lc 'module avail 2>&1 | grep -i stack'
```
`os-gcc14-openblas` shows `built`. `module avail` shows `stack/os-gcc14-openblas`.

### 13.2 Run the first benchmark
**Do:**
```bash
sudo -iu teamlead
hpc bench build blas-dgemm --stack os-gcc14-openblas
hpc bench run blas-dgemm --stack os-gcc14-openblas --preset smoke --wait
hpc bench compare blas-dgemm --preset smoke
```
**Check:** The compare table shows one line, `os-gcc14-openblas`, with a number (GFLOPS) and no `INVALID`.

**If the check fails:** If it says `INVALID` and the link check failed, run `cat <run directory>/linkcheck.txt`. It names the library that did not load from the stack.

---

## 14. Test the whole cluster

**Do:**
```bash
ansible-playbook playbooks/validate.yml
```
**Check:** The run ends with `failed=0` for all three nodes.

**Do (MPI test, optional):**
```bash
ansible-playbook playbooks/build-software.yml -e '{"software_stacks":["os-gcc14-ompi5-openblas"]}'
sudo -iu teamlead
hpc bench build mpi-pingpong --stack os-gcc14-ompi5-openblas
hpc bench run mpi-pingpong --stack os-gcc14-ompi5-openblas --preset two-nodes --wait
hpc bench compare mpi-pingpong
```
**Check:** Bandwidth is close to `1.1` GB/s (10 Gbit/s link). Latency is below `100` microseconds.

**Do (memory test):**
```bash
hpc bench build mem-triad --stack os-gcc14-openblas
hpc bench run mem-triad --stack os-gcc14-openblas --preset single-node --wait
hpc bench compare mem-triad
```
**Check:** You see a `triad_gbs` number. Compare it with the memory speed you wrote down. A low number can mean empty memory channels.

---

## 15. Save your work

**Do:**
```bash
cd ~/hpc-cluster
ansible hpc_nodes -b -m shell -a 'hpc hw detect' > hw-all.txt
git add -A
git commit -m "Cluster values from Sunday: ports, memory, keys"
```
Then copy the repo off the head to your laptop (`git push`, or `scp -r`). Do this after every large change.

**Check:** `git log --oneline | head -1` shows your commit.

---

## 16. When something fails

### 16.1 General rule
1. Stop. Do not run the next step.
2. Read the **first** line that has `FAILED` or `fatal`. It names the task and the node.
3. Run the same command again with `-vv` at the end. Copy the text of the error.
4. Send the task name and the error text to the person who maintains this repo.
5. Most steps are safe to run again. A repeated run does not damage the cluster.

### 16.2 Common problems
| Problem | Action |
|---|---|
| `dnf cannot download`, `404`, or `repomd.xml` error | The venue network can block the mirrors. Try `sudo dnf clean all && sudo dnf makecache`. If it still fails, ask the venue about a proxy, or set `proxy=` in `/etc/dnf/dnf.conf`. If you set `base_dnf_releasever`, set it back to `""` (see `docs/os-pinning.md`). |
| Node does not start, no video | The BIOS can be too old for the CPU. Update the BIOS in iLO: **Firmware & OS Software** → **Update Firmware**. Ask the team lead first. |
| Discovery finds only 1 neighbour | A cable is loose or the compute ports are down. Do 4.6 and 6.1. |
| `ssh-copy-id` times out | The compute node has no address on the cable. Run 6.2 again with `--apply`. |
| Ansible says `Permission denied` on a compute node | Do 7.3 again. |
| Ansible says `sudo: a password is required` | Do 4.5 on that node. |
| MTU check fails | Set `network_mtu: 1500` in `inventories/cluster/group_vars/all/main.yml`. Run 7.1 and 7.4. |
| `sinfo` shows `drain` or `inval` | Do 10.3. |
| Grafana does not open from the laptop | The venue can block port 3000. Use `ssh -L 3000:localhost:3000 deploy@<HEAD_IP>` and open `http://localhost:3000`. |
| Build fails with `no pinned sha256` | Set `hpc_software_trust_first_use: true` in the inventory (it is already set). Check the spelling. |
| Compute nodes have no internet | On the head: `sudo nft list ruleset | grep masquerade`. If empty, run 7.1 again and check `network_wan_ifname`. |

### 16.3 Restart from zero (last option)
Install Rocky again on the node (section 4). Then do the sections again from 4.5. The values in `inventories/cluster/host_vars` stay valid if the cables do not move.

---

## 17. Fill-in sheet

| Item | Head | Compute 1 | Compute 2 |
|---|---|---|---|
| iLO address | 192.168.100.11 | .12 | .13 |
| iLO password | | | |
| `deploy` password | | | |
| CPU model | | | |
| Memory total (MB, `free -m`) | | | |
| `slurm_real_memory_mb` | | | |
| Port to the head | - | | |
| Port to compute 1 | | - | |
| Port to compute 2 | | | - |
| Uplink port / IP | | - | - |
| Disk 1 (OS) / Disk 2 | | | |
| BIOS: profile, NPS, SMT | | | |

## 18. Command list (quick reference)
```bash
sudo python3 scripts/discover-links.py ports            # list ports
sudo python3 scripts/discover-links.py auto --user deploy --apply
ansible-playbook playbooks/infrastructure.yml --tags network --limit headnode
ansible-playbook playbooks/infrastructure.yml            # base, users, NFS, tuning
ansible-playbook playbooks/services.yml                  # Lmod, Munge, Slurm
ansible-playbook playbooks/monitoring.yml
ansible-playbook playbooks/software.yml
ansible-playbook playbooks/build-software.yml
ansible-playbook playbooks/validate.yml                  # check everything
sinfo ; squeue                                           # Slurm status
hpc sw stacks ; hpc bench compare <name>                 # software and results
```

## 19. Appendix A: iLO of all nodes through the head (optional)
The head has four 1 Gb BASE-T ports. One is the uplink. Three are free. The iLO port of each node is also 1 Gb BASE-T. You can reach all iLO pages from the head without a switch.

**Do:**
1. Connect one RJ45 cable from head port 2 to the iLO port of the head. Connect port 3 to the iLO port of compute 1. Connect port 4 to the iLO port of compute 2.
2. Set a different iLO address in each node (section 2.2): head `192.168.101.2`, compute 1 `192.168.102.2`, compute 2 `192.168.103.2`. The mask is `255.255.255.0`.
3. On the head, find the three free ports with `ip -br link` (driver `tg3`, not the uplink). Give each one an address: `sudo nmcli connection add type ethernet ifname <PORT> con-name ilo-<N> ipv4.method manual ipv4.addresses 192.168.10<N>.1/24` and `sudo nmcli connection up ilo-<N>`. Use `<N>` = 1 for the head iLO, 2 for compute 1, 3 for compute 2. Match the first digit-group to the iLO addresses above.
4. On the laptop: `ssh -L 8443:192.168.102.2:443 deploy@<HEAD_IP>`. Open `https://localhost:8443` for compute 1.

**Check:** `ping -c 2 192.168.102.2` on the head answers. The iLO login page opens on the laptop.

**Note:** Do not put these ports into `network_mesh_links`. The cluster software ignores them.

---

## 20. Nationals benchmarks (new steps)

Sections 0 to 19 are tested. **Section 20 is new and is not tested on the hardware.** The commands were tested only in a small
container (not Rocky, not Slurm, one machine). Errors can occur. Use section 16.1 when a step fails.

Do section 20 only after section 14 ends with `failed=0`.

Each benchmark has its own page: `benchmarks/<name>/README.md`. It has the rules, the options and what was never run. Read it before the real run.
The overview is `docs/nationals-benchmarks.md`.

### 20.0 Day plan
| Due | Benchmark | Sections |
|---|---|---|
| Monday 17:50 | HPL, HPCG, IO500 | 20.4, 20.5, 20.6 |
| Tuesday | SPECFEM3D, ECsim-X | 20.8, 20.9 |
| Wednesday | WRF, llama.cpp, MATLAB | 20.10, 20.11, 20.12 |
| Thursday 12:00 | ExaHyPE 2 | 20.13 |

The organisers still change their pages. Read the page of a benchmark again on the morning you run it: <https://github.com/chpc-tech-eval/scc-nationals26>.

Build ExaHyPE 2 (20.13) early, for example on Monday evening. It has the most unknown points.

### 20.1 Get the new files on the head
The nationals files are on the branch `nationals-benchmarks`.

**Do (if you used option A or C in 5.2):** On the laptop, in the folder of the repo:
```bash
git checkout nationals-benchmarks && git pull
tar czf - --exclude=.git --exclude=.ansible --exclude=.venv . | ssh deploy@<HEAD_IP> 'tar xzf - -C hpc-cluster'
```
This does not delete the files in `inventories/` that you edited on the head, but it **replaces** them if the laptop has the same file.
Do section 15 first and copy your Sunday values to the laptop.

**Do (if you used option B, git):** On the head:
```bash
cd ~/hpc-cluster
git stash          # keeps your Sunday values safe
git fetch origin && git checkout nationals-benchmarks && git pull
git stash pop
```
**Check:**
```bash
cd ~/hpc-cluster
ls benchmarks
```
You see `hpl`, `hpcg`, `io500`, `specfem3d`, `ecsim`, `wrf-conus12km`, `wrf-supercell`, `llamacpp`, `exahype2`, `matlab`.

**If the check fails:** `git stash pop` can report a conflict in a file of `inventories/`. Open the file, keep your Sunday values, then `git add <file>`.

### 20.2 Install the new packages and copy the new files to all nodes
The software playbook now installs more packages (`tcsh`, `perl`, `time`, `git`, `wget`, `unzip`, `bzip2`, `xorg-x11-xauth`). It also copies the new benchmarks to `/opt/hpc/repo`.
The SSH role now allows X11 forwarding (MATLAB and the pictures need it).

**Do:**
```bash
ansible-playbook playbooks/software.yml
ansible-playbook playbooks/infrastructure.yml --tags ssh
```
**Check:**
```bash
hpc bench list
hpc bench check
hpc sw check
ansible hpc_nodes -m shell -a 'rpm -q tcsh time'
```
`hpc bench list` shows the ten nationals benchmarks. `hpc bench check` prints `ok` on every line. `hpc sw check` prints `21 stack definition(s) valid`. The last command shows a package version on all three nodes.

**Important:** Run `ansible-playbook playbooks/software.yml` again after **every** change of a file in `benchmarks/` or `software/`. The nodes use the copy in `/opt/hpc/repo`, not your folder.

### 20.3 Build the MPI stack and test MPI on all three nodes
**Do:**
```bash
ansible-playbook playbooks/build-software.yml -e '{"software_stacks":["os-gcc14-ompi5-openblas"]}'
```
This takes 30 to 60 minutes. Skip it if you did the optional MPI test in section 14.

**Check:** `hpc sw stacks` shows `os-gcc14-ompi5-openblas` with `ready` (not `not built`).

**Do (test the MPI start line):**
```bash
sudo -iu teamlead
hpc bench build hpl --stack os-gcc14-ompi5-openblas --trust-first-use
hpc bench run hpl --stack os-gcc14-ompi5-openblas --preset smoke --arg REPORT_BINDINGS=1 --wait
hpc bench compare hpl --preset smoke
```
**Check:** The table shows one line with a GFLOPS number and no `INVALID`. The file `stderr.txt` (or `stdout.txt`) in the run directory has 4 binding lines. Each line names a different core.

The run directory is `~/hpc-work/results/<benchmark>/<stack>/<preset>-<run id>/`. This is the same for all benchmarks.

**Do (test three nodes):**
```bash
hpc bench run hpl --stack os-gcc14-ompi5-openblas --preset cluster-48x1 --arg N=40000 --arg REPORT_BINDINGS=1 --wait
```
**Check:** The result is valid. The binding lines name all three nodes, 16 cores on each.

**If the check fails:** Open MPI can hang or fail to connect on the mesh, because each pair of nodes has its own small network. Read "Review notes" in `docs/assumptions-and-open-questions.md` (`btl_tcp_if_include`). You can pass MPI options without an edit: `--arg MPI_FLAGS="<options>"`. You can also test MPICH: build the stack `os-gcc14-mpich-openblas` and use it in the same commands.

### 20.4 HPL (due Monday)
You must hand in one open-source build and one AMD build. The AMD build needs the vendor files (20.14).

**Do:**
```bash
hpc bench run hpl --stack os-gcc14-ompi5-openblas --preset cluster-48x1 --wait
hpc bench run hpl --stack os-gcc14-ompi5-openblas --preset cluster-6x8 --wait
hpc bench run hpl --stack os-gcc14-ompi5-openblas --preset workers-32x1 --wait
hpc bench compare hpl
```
`N` is computed from the memory of the smallest node (80 %). The head has 64 GB and the compute nodes have 128 GB. The preset `workers-32x1` uses only the two compute nodes, so `N` is larger. Measure both.

**Check:** Every line says the residual check `PASSED` (no `INVALID`). Write down the best GFLOPS.

**If the check fails:** If a node runs out of memory, add `--arg MEM_FRACTION=0.70`.

### 20.5 HPCG (due Monday)
**Do:**
```bash
hpc bench build hpcg --stack os-gcc14-ompi5-openblas --trust-first-use
hpc bench run hpcg --stack os-gcc14-ompi5-openblas --preset smoke --wait
hpc bench run hpcg --stack os-gcc14-ompi5-openblas --preset tune-48x1 --wait
hpc bench run hpcg --stack os-gcc14-ompi5-openblas --preset official-48x1 --wait
hpc bench compare hpcg
```
The official run takes more than 30 minutes (the rule is 1800 seconds or more).

**Check:** The official run shows a GFLOP/s number and `VALID`.

### 20.6 IO500 (due Monday)
**Decide first, before you put other data on the disks.** The head exports `/home` with the NFS option `async`. The IO500 rules say that the data must reach the disk. Read the section about the storage layout in `benchmarks/io500/README.md` and choose one option with the team. Ask an organiser if `async` is allowed.

**Do:**
```bash
hpc bench build io500 --stack os-gcc14-ompi5-openblas
hpc bench run io500 --stack os-gcc14-ompi5-openblas --preset smoke --wait
hpc bench run io500 --stack os-gcc14-ompi5-openblas --preset cluster-3x4 --wait
hpc bench compare io500
```
The build needs internet (it downloads IOR and pfind). Add `--arg DATADIR=<directory>` if you made a separate file system for IO500.

**Check:** The run prints a `[SCORE ]` line. The run directory has the result `.tgz` that you must hand in.

**Warning:** IO500 writes a lot of data. Check `df -h /home` before the run. Delete the data directory (`~/hpc-work/io500-data`) after the run.

### 20.7 Build the application stacks (long)
SPECFEM3D, ECsim-X and WRF need more libraries (HDF5, NetCDF, PETSc, H5hut). SPECFEM3D needs the old HDF5 1.14.2, so it has its own stack.

**Do:** Start this in `tmux` (`sudo dnf install -y tmux`, then `tmux`), because it takes 1 to 3 hours:
```bash
ansible-playbook playbooks/build-software.yml -e '{"software_stacks":["os-gcc14-ompi5-specfem","os-gcc14-ompi5-apps"]}'
```
**Check:** `hpc sw stacks` shows both stacks with `ready`.

**If the check fails:** The recipes `petsc` and `h5hut` were never built. Read the first error in the log (`/opt/hpc/sw/.logs/`). SPECFEM3D and WRF do not need them: the `-specfem` stack and the libraries `hdf5`, `netcdf-c`, `netcdf-fortran` can be built without them. Send the error text to the person who maintains this repo.

### 20.8 SPECFEM3D (due Tuesday)
**Do:**
```bash
hpc bench build specfem3d --stack os-gcc14-ompi5-specfem --trust-first-use
hpc bench run specfem3d --stack os-gcc14-ompi5-specfem --preset smoke --wait
hpc bench run specfem3d --stack os-gcc14-ompi5-specfem --preset baseline-48 --wait
hpc bench run specfem3d --stack os-gcc14-ompi5-specfem --preset heavy-48 --wait
hpc bench compare specfem3d
```
`smoke` is a small test mesh (not for hand-in). `baseline-48` is the 7700-step run. `heavy-48` is the 6000-step run.

**Check:** No `INVALID`. The run directory has `OUTPUT_FILES/seismograms.h5` and `output_solver.txt`.

**Do (movie, by hand):** Copy `OUTPUT_FILES/movie_surface.xmf`, `movie_surface.h5` and the map picture to a laptop that has ParaView. Follow the steps in `benchmarks/specfem3d/README.md`. Make the `.mp4`.

**If the check fails:** If the build stops with a message about the HDF5 version, you used the wrong stack. Use a stack with `-specfem` in the name.

### 20.9 ECsim-X (due Tuesday)
**Do:**
```bash
hpc bench build ecsim --stack os-gcc14-ompi5-apps --trust-first-use
hpc bench run ecsim --stack os-gcc14-ompi5-apps --preset smoke --wait
for p in np1 np2 np4 np8 np16 np32; do hpc bench run ecsim --stack os-gcc14-ompi5-apps --preset $p --wait; done
for p in np1 np2 np4 np8 np16 np32; do hpc bench run ecsim --stack os-gcc14-ompi5-apps --preset $p --arg CASE=DoubleGEM --wait; done
python3 /opt/hpc/repo/benchmarks/ecsim/scaling-table.py two_stream
python3 /opt/hpc/repo/benchmarks/ecsim/scaling-table.py DoubleGEM
```
**Check:** Each script prints the table with ranks, run time, speedup and efficiency. This is the table for the hand-in.

**Note:** The third case was not published when this guide was written. Look at the organisers' page.

### 20.10 WRF (due Wednesday)
**Do (once, needs internet, about 3 GB):**
```bash
bash /opt/hpc/repo/benchmarks/wrf-conus12km/prepare-input.sh
```
**Check:** `ls /opt/hpc/cache/data/wrf/v4.4_bench_conus12km/` shows `wrfinput_d01`.

**Do (build check, the small supercell case):** The WRF build takes 40 to 90 minutes.
```bash
hpc bench build wrf-supercell --stack os-gcc14-ompi5-apps --trust-first-use
hpc bench run wrf-supercell --stack os-gcc14-ompi5-apps --preset check --wait
```
**Check:** The file `rsl.error.0000` in the run directory ends with `SUCCESS COMPLETE WRF`. You hand in this file.

**Do (CONUS 12 km):**
```bash
hpc bench build wrf-conus12km --stack os-gcc14-ompi5-apps --trust-first-use
hpc bench run wrf-conus12km --stack os-gcc14-ompi5-apps --preset smoke --wait
hpc bench run wrf-conus12km --stack os-gcc14-ompi5-apps --preset cluster-48 --wait
hpc bench compare wrf-conus12km
```
**Check:** The `cluster-48` run is valid. The run directory has `diffwrf.txt` (averages near 0), `rsl.out.0000`, `namelist.input`, `mpirun-command.txt` and `conus12km.png`.

**Do (scaled supercell):**
```bash
hpc bench run wrf-supercell --stack os-gcc14-ompi5-apps --preset scaled-short --wait
hpc bench run wrf-supercell --stack os-gcc14-ompi5-apps --preset scaled-48 --arg REFERENCE=<reference wrfout file> --wait
```
`scaled-short` is a 2-minute test of the large grid (not for hand-in). The organisers give the reference file.

**Check:** The run is valid. The run directory has `supercell.png`.

**Note:** `vizqss.py` here is our own script, and `compare.py` is the organisers' script with one fix. Their own copies do not work. Use theirs if they publish new ones. Write in the report what was broken in their instructions (the list is in `benchmarks/wrf-conus12km/README.md`).

### 20.11 llama.cpp (due Wednesday)
**Do (once, needs internet, about 12 GB):**
```bash
bash /opt/hpc/repo/benchmarks/llamacpp/fetch-models.sh
```
**Check:** The script prints `OK` for the three files. On the day the organisers give the files on local storage. Check them with `fetch-models.sh --verify <directory>`.

**Do:**
```bash
hpc bench build llamacpp --stack os-gcc14-ompi5-openblas --trust-first-use
hpc bench run llamacpp --stack os-gcc14-ompi5-openblas --preset smoke --wait
for p in t1-a t1-b t2-a t2-b; do hpc bench run llamacpp --stack os-gcc14-ompi5-openblas --preset $p --wait; done
hpc bench run llamacpp --stack os-gcc14-ompi5-openblas --preset t3-practice --wait
hpc bench compare llamacpp
```
**Check:** `smoke` shows the version `0.6.0 (d812350)`. The other presets show a number (tokens per second, or requests per minute for `t3-practice`) and `FAILED=0`.

**Do (test 3 for the judges):**
```bash
hpc bench run llamacpp --stack os-gcc14-ompi5-openblas --preset t3-serve
```
This keeps the servers up. The URL for the scoring script is in the file `URL.txt` in the run directory (normally `http://headnode:8080`). Stop it with `scancel <job id>`.

**Note:** The real scores come from the organisers' `score.sh` and `serve_bench.py`. They are published on the day. The presets here are for practice and tuning. The rules about the model (`recipe.txt`, perplexity) are in `benchmarks/llamacpp/README.md`.

### 20.12 MATLAB (due Wednesday)
The MATLAB challenge was not published when this guide was written. Only the installation is prepared.

**Do (on every node, needs internet):**
```bash
sudo bash /opt/hpc/repo/benchmarks/matlab/install.sh
ssh compute1 sudo bash /opt/hpc/repo/benchmarks/matlab/install.sh
ssh compute2 sudo bash /opt/hpc/repo/benchmarks/matlab/install.sh
```
**Do (on every node, licence):** Log in with `ssh -X` and run `/usr/local/MATLAB/R2026a/bin/glnxa64/MathWorksProductAuthorizer.sh`. Use the licence data from the organisers.

**Do (test):**
```bash
hpc bench build matlab --stack os-gcc14-ompi5-openblas
hpc bench run matlab --stack os-gcc14-ompi5-openblas --preset smoke --wait
```
**Check:** The run is valid and shows a number of workers.

**Do (the challenge, when it is published):** Put the organisers' files in a directory in your home. Then:
```bash
hpc bench run matlab --stack os-gcc14-ompi5-openblas --preset node-16 --arg SCRIPT_DIR=<directory> --arg FUNCTION=<name> --wait
```

### 20.13 ExaHyPE 2 (due Thursday 12:00)
This benchmark was never built. Start early.

**Do:**
```bash
hpc bench build exahype2 --stack os-gcc14-ompi5-openblas --trust-first-use
hpc bench run exahype2 --stack os-gcc14-ompi5-openblas --preset smoke --wait
```
**Check:** The `smoke` run is valid.

**Do (benchmark 1, one node, thread scaling):**
```bash
for p in b1-t1 b1-t2 b1-t4 b1-t8 b1-t12 b1-t16; do hpc bench run exahype2 --stack os-gcc14-ompi5-openblas --preset $p --wait; done
```
**Do (benchmark 2, three nodes):**
```bash
for p in b2-3x4 b2-3x8 b2-3x12 b2-3x16; do hpc bench run exahype2 --stack os-gcc14-ompi5-openblas --preset $p --wait; done
python3 /opt/hpc/repo/benchmarks/exahype2/scaling-table.py
```
**Check:** The script prints the two tables for the hand-in (ranks, threads, memory per node, run time).

**Do (movies, by hand):**
```bash
bash /opt/hpc/repo/benchmarks/exahype2/render.sh <run directory> os-gcc14-ompi5-openblas
```
Copy the `.pvd` and `.vtu` files to a laptop with ParaView. Use **File** → **Save Animation** to make the `.mp4`.

**If the check fails:** Read the section "Status" in `benchmarks/exahype2/README.md`. It lists what is not sure (for example the name of the program).

### 20.14 The AMD (vendor) builds
HPL and HPCG need one AMD build each. For the other benchmarks an AMD build is only a comparison.

**Do:** Do section 12.1 (copy the AOCC and AOCL files to `/opt/hpc/cache/vendor`). Then:
```bash
ansible-playbook playbooks/build-software.yml -e '{"software_stacks":["vendor-gcc14-ompi5-aocl","vendor-aocc5-ompi5-aocl"]}'
sudo -iu teamlead
hpc bench build hpl --stack vendor-aocc5-ompi5-aocl --trust-first-use
hpc bench run hpl --stack vendor-aocc5-ompi5-aocl --preset cluster-48x1 --wait
hpc bench build hpcg --stack vendor-aocc5-ompi5-aocl --trust-first-use
hpc bench run hpcg --stack vendor-aocc5-ompi5-aocl --preset official-48x1 --wait
hpc bench compare hpl
hpc bench compare hpcg
```
**Check:** The compare tables show a line for the open stack and a line for the vendor stack, with no `INVALID`.

**Note:** Ask an organiser if GCC with the AMD library (`vendor-gcc14-ompi5-aocl`) counts as an AMD build. If not, use `vendor-aocc5-ompi5-aocl`.

### 20.15 Compare configurations and save the results
Do this only after the first valid run of a benchmark. Change one thing at a time.

**Do:**
```bash
hpc bench stacks <benchmark>                                   # the stacks this benchmark can use
hpc bench experiment <benchmark> --preset <preset> --repeat 3  # build, run 3 times on every built stack, compare
hpc bench compare <benchmark> --preset <preset> --report report.md
hpc bench collect <benchmark> --export results.csv             # all runs as a table (.json also works)
```
- A result is never overwritten. Each run has its own directory.
- Each `result.json` records the stack, the compiler flags, the Slurm layout, and the CPU frequency and temperature before and after the run.
- Differences of a few percent are noise. Use `--repeat 3` before you choose.
- Other options of a benchmark are passed with `--arg NAME=VALUE`. The names are in its `README.md`.

**Do (save):** Do section 15 again. Copy `~/hpc-work/results` of the user `teamlead` to a laptop every evening:
```bash
scp -r deploy@<HEAD_IP>:/home/teamlead/hpc-work/results ./results-<day>
```

### 20.16 New problems
| Problem | Action |
|---|---|
| `hpc bench list` does not show the new benchmarks | Do 20.2 (`ansible-playbook playbooks/software.yml`). |
| You changed a benchmark file and nothing changes | Same: run `ansible-playbook playbooks/software.yml`. Then build with `--force`. |
| `no compatible, installed stack` or `is not built for` | Build the stack first (20.3, 20.7 or 20.14). `hpc bench stacks <benchmark>` shows the stacks it can use. |
| Build fails with `no pinned sha256` | Add `--trust-first-use` to `hpc bench build`. |
| A download fails in a build | The venue network can block the host. Download the file on a laptop, copy it to `/opt/hpc/cache/sources/` on the head, run the build again. |
| MPI job hangs at the start on 2 or 3 nodes | See 20.3, "If the check fails". |
| Job stays `PENDING` | `squeue` shows the reason. A preset with `exclusive` waits until the nodes are free. Run one benchmark at a time. |
| A run is `INVALID` | Read `validation.txt`, `stderr.txt` and `linkcheck.txt` in the run directory. |
| Out of memory on the head | The head has 64 GB. Use a preset on the partition `workers` (two compute nodes). |
| SPECFEM3D build says the HDF5 version is too new | Use a `-specfem` stack (20.8). |
| The disk is full | `df -h /home /opt/hpc`. Delete `~/hpc-work/io500-data` and old directories in `~/hpc-work/build`. |

### 20.17 Command list (new)
```bash
ansible-playbook playbooks/software.yml                         # after every change in benchmarks/ or software/
ansible-playbook playbooks/build-software.yml -e '{"software_stacks":["<stack>"]}'
hpc sw stacks ; hpc bench list ; hpc bench stacks <benchmark>
hpc bench build <benchmark> --stack <stack> --trust-first-use
hpc bench run <benchmark> --stack <stack> --preset <preset> --wait
hpc bench run <benchmark> --stack <stack> --preset <preset> --arg NAME=VALUE --repeat 3
hpc bench experiment <benchmark> --preset <preset> --repeat 3
hpc bench compare <benchmark> --preset <preset>
hpc bench collect <benchmark> --export results.csv
hpc hw snapshot                                                 # CPU frequency, temperature and load now
```

### 20.18 Fill-in sheet (results)
| Benchmark | Stack | Preset | Result | Valid | Handed in |
|---|---|---|---|---|---|
| HPL (open) | | | GFLOPS | | |
| HPL (AMD) | | | GFLOPS | | |
| HPCG (open) | | | GFLOP/s | | |
| HPCG (AMD) | | | GFLOP/s | | |
| IO500 | | | score | | |
| SPECFEM3D baseline | | | s | | |
| SPECFEM3D heavy | | | s | | |
| ECsim-X `two_stream` | | | s | | |
| ECsim-X `DoubleGEM` | | | s | | |
| WRF CONUS 12 km | | | s | | |
| WRF supercell | | | s | | |
| llama.cpp test 1 / 2 / 3 | | | | | |
| MATLAB | | | | | |
| ExaHyPE 2 B1 / B2 | | | s | | |
