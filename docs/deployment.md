# Deployment

## Before you start (needs the real hardware)
1. Install Rocky 9.5 on each node (head: with the WAN uplink). Create a sudo user or use root; set root/`ansible_user` accordingly.
2. On each node run `ip -br link`, `lscpu`, `free -m`, `lsblk` and edit `inventories/cluster/`:
   - `group_vars/head.yml`, `compute.yml`: replace every `REPLACE_*` interface name; confirm addressing in `hosts.yml`.
   - `host_vars/<node>.yml`: `slurm_real_memory_mb` (from `slurmd -C`) is **required**; the playbook refuses to guess.
   - `group_vars/all/main.yml`: users, timezone, `base_dnf_releasever` (see the open questions).
3. BIOS checklist (not automatable here): see `assumptions-and-open-questions.md`.

## Run order
```bash
ansible-playbook playbooks/bootstrap.yml --ask-pass -e bootstrap_pubkey_file=~/.ssh/id_ed25519.pub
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
