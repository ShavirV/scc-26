# Deployment

## Before you start (needs the real hardware)
1. Install Rocky 9.9 on each node (head: with the WAN uplink). Create a sudo user or use root; set root/`ansible_user` accordingly.
2. On each node run `ip -br link`, `lscpu`, `free -m`, `lsblk` and edit `inventories/cluster/`:
   - `group_vars/head.yml`, `compute.yml`: replace every `REPLACE_*` interface name; confirm addressing in `hosts.yml`.
   - `host_vars/<node>.yml`: `slurm_real_memory_mb` (from `slurmd -C`) is **required**; the playbook refuses to guess.
   - `group_vars/all/main.yml`: users, timezone, `base_dnf_releasever` (see the open questions).
3. BIOS checklist (not automatable here): see `assumptions-and-open-questions.md`.

## Where Ansible runs
Ansible runs **on the head node** (laptops just `ssh` to it; see "Laptops" in `docs/vm-testbed.md`). Install it there:
`sudo dnf install -y python3-pip git unzip && pip3 install --user -r requirements-controller.txt && ansible-galaxy collection install -r requirements.yml`,
then log in again so `~/.local/bin` is on PATH. `inventories/cluster/hosts.yml` uses `ansible_connection: local` for the head and the
head-compute cable addresses for the compute nodes. Create a sudo-enabled install user (e.g. `deploy`, not one of `cluster_users`).

## Network bring-up (no switch, full mesh): do this first
Full explanation: `docs/network.md`. Short version, with all three cables plugged in and Rocky installed (head uplink on DHCP):
```bash
python3 scripts/discover-links.py auto --user deploy --apply   # finds NIC names, gives the compute nodes their head-link address
# paste the printed network_mesh_ports / network_wan_ifname into inventories/cluster/host_vars/<node>.yml
ansible-playbook playbooks/infrastructure.yml --tags network   # head first, then compute: mesh, routes, NAT
ansible-playbook playbooks/validate.yml --tags infra           # routes use the direct cables, jumbo MTU holds
```

## Run order
```bash
ssh-keygen -t ed25519; ssh-copy-id deploy@10.77.1.2; ssh-copy-id deploy@10.77.2.2   # once, after the network step
ansible-playbook playbooks/infrastructure.yml      # reboot if it reports kernel-argument changes
ansible-playbook playbooks/services.yml
ansible-playbook playbooks/monitoring.yml
ansible-playbook playbooks/software.yml            # prerequisites + hpc CLI
ansible-playbook playbooks/software.yml --tags fetch,build     # download + compile stacks (long)
```
`site.yml` = the first four steps in one go. All steps are idempotent: re-run any time, use `--limit` and `--tags` freely.
Check the network (`iperf3` between nodes, compute1 <-> compute2 via the head) before benchmarking anything.

## Before the competition (offline preparation)
The venue network may be restricted. On a machine with internet, run `hpc sw fetch --all --trust-first-use`, pin the printed
hashes in the recipes, and carry the `cache/sources` + `cache/vendor` directories (plus Slurm's tarball and the
Prometheus/node_exporter binaries) so everything can be installed from the cache.

## Secrets
Nothing needs a secret today. If that changes: `cp vault.yml.example vault.yml`, `ansible-vault encrypt`, run with
`--ask-vault-pass`. `vault.yml` is git-ignored.

## After the base deployment: nationals benchmarks
The `nationals-benchmarks` work adds OS packages to the `hpc_software` role (`hpc_software_nationals_packages`) and `X11Forwarding`
to the `ssh` role, so re-run two playbooks after pulling it:
```bash
ansible-playbook playbooks/software.yml                    # new packages, sync benchmarks/ and software/ to /opt/hpc/repo
ansible-playbook playbooks/infrastructure.yml --tags ssh   # X11 forwarding (MATLAB activation, figures)
ansible-playbook playbooks/build-software.yml -e '{"software_stacks":["os-gcc14-ompi5-openblas","os-gcc14-ompi5-specfem","os-gcc14-ompi5-apps"]}'
```
Then follow `docs/sunday-guide.md`, section 20. Offline preparation now also includes the benchmark sources (each `build.sh` clones or
downloads on first build) and the input data (`/opt/hpc/cache/data`): build every benchmark once while the head has internet.
