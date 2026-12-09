# SCC cluster automation

Automation for our CHPC Student Cluster Competition 2026 cluster: three single-socket
**AMD EPYC 9135** (Zen 5, 16 cores) nodes running **Rocky Linux 9.9**. Goal: the **best performance per
benchmark on this hardware**, reproducibly, with the setup fast enough to redo from scratch.

| Layer | Tool | Where |
|---|---|---|
| OS, network, users, NFS, tuning, Slurm, Lmod, monitoring | Ansible | `playbooks/`, `roles/`, `inventories/` |
| Compilers, MPI, math libraries (many versions side by side) | `hpc sw` + recipes | `software/`, `framework/` |
| Benchmark build / run / validate / compare | `hpc bench` | `benchmarks/`, `framework/` |

Design stance: **no firewall, no SELinux, no hardening, passwordless sudo for the team**, VPNs are prohibited by the
competition. Anything that costs setup time or performance and buys only security is left out.
The one thing kept out of git is credentials (`vault.yml`, git-ignored).

> Status: initial scaffold. Nothing has been run on the real nodes yet (they are collected on competition day).
> The framework (`hpc`) is unit-tested and was exercised end-to-end with a real OpenBLAS build on a dev machine;
> the Ansible roles pass `ansible-lint` (production profile) and syntax checks but are **untested on Rocky 9.9 hardware**.
> Read [`docs/assumptions-and-open-questions.md`](docs/assumptions-and-open-questions.md) first.

## Layout

```
inventories/cluster/     hosts.yml, group_vars/{all,head,compute}, host_vars/<node>.yml
playbooks/               site.yml (everything) + infrastructure / services / monitoring / software / bootstrap
roles/                   base network chrony users ssh nfs tuning lmod munge slurm
                         node_exporter prometheus grafana hpc_software
software/
  packages/<name>/       package.yml (versions, sha256, options, module env) + build.sh
  stacks/<name>.yml      named compiler + MPI + library combinations
  profiles.yml           optimisation flag profiles (znver5, ...)    compat.yml  known-bad combinations
framework/hpctools/      the `hpc` CLI (Python + PyYAML only)        bin/hpc  launcher
benchmarks/<name>/       benchmark.yml build.sh run.sh validate.sh README.md  (+ _template/, blas-dgemm/ example)
                         nationals: hpl hpcg io500 specfem3d ecsim wrf-conus12km wrf-supercell llamacpp exahype2 matlab
benchmarks/_shared/      shell helpers shared by the benchmarks (MPI launch line, pinned checkouts, build records)
docs/                    how it all works
.github/workflows/ci.yml static checks only (yamllint, ansible syntax+lint, shellcheck, ruff, pytest)
```

## Quick start

On your laptop/controller (not the cluster):

```bash
pip install -r requirements.txt && ansible-galaxy collection install -r requirements.yml
# 1. edit inventories/cluster/: addresses, interface names, slurm_real_memory_mb per node, users
# 2. first contact (uses the OS-install password once)
ansible-playbook playbooks/bootstrap.yml --ask-pass -e bootstrap_pubkey_file=~/.ssh/id_ed25519.pub
# 3. deploy everything except long compiles
ansible-playbook playbooks/site.yml
# 4. compile the software stacks (hours; runs in the background on the head node)
ansible-playbook playbooks/software.yml --tags build
```

Playbooks per component: `users slurm tuning monitoring software build-software validate` (see [`docs/operations.md`](docs/operations.md)).
Any component alone: `--tags slurm`, `--tags tuning --limit compute1`, `--tags grafana`, ...
Tags: `base network chrony users ssh nfs tuning lmod munge slurm node_exporter prometheus grafana software build fetch`.
Deployment details: [`docs/deployment.md`](docs/deployment.md).

On the head node, as a team member:

```bash
module avail                              # stacks appear under stack/
hpc sw stacks                             # which stacks exist / are built
hpc bench list
hpc bench stacks blas-dgemm               # stacks able to run it
hpc bench build blas-dgemm --all-stacks   # build against every compatible, installed stack
hpc bench run   blas-dgemm --all-stacks --preset single-node
hpc bench compare blas-dgemm              # ranking per stack, best valid run
hpc verify-links --stack S <binary>       # which BLAS/MPI/FFT libs are really loaded
```

Nationals benchmarks (overview, requirements, status: [`docs/nationals-benchmarks.md`](docs/nationals-benchmarks.md)):
```bash
hpc sw build --stack os-gcc14-ompi5-apps --trust-first-use      # HDF5, NetCDF, PETSc, H5hut on top of GCC 14 + Open MPI 5
hpc bench build hpcg --stack os-gcc14-ompi5-openblas
hpc bench run   hpcg --stack os-gcc14-ompi5-openblas --preset smoke --wait
hpc bench experiment hpcg --preset tune-48x1 --repeat 3         # every built stack, one job at a time, then the ranking
hpc bench collect hpcg --export hpcg.csv
```

## Key ideas

1. **A stack is a named, validated combination** (`software/stacks/*.yml`): compiler + MPI + libraries + optimisation
   profile. Each component installs once under `/opt/hpc/sw/<pkg>/<version>/<variant>` with its own Lmod module;
   stacks that share a component share the install. We compare stacks per benchmark instead of enforcing a global one.
2. **A benchmark states what it needs** (`needs: [c, mpi, blas]`), never a specific library. The framework offers
   every stack that provides those capabilities, and `build.sh` uses the stack contract (`$CC`, `$MPICC`,
   `$HPC_BLAS_LIBS`, ...), so the same script builds against OpenBLAS, BLIS or AOCL.
3. **Results carry provenance** (stack components, git commit, preset/args, hardware summary, Slurm job) in
   `result.json`, so any number can be traced and re-run.

More: [`docs/architecture.md`](docs/architecture.md), [`docs/software-stacks.md`](docs/software-stacks.md),
[`docs/benchmark-interface.md`](docs/benchmark-interface.md) (**read this to add a benchmark**),
[`docs/extending.md`](docs/extending.md), [`docs/operations.md`](docs/operations.md), **[`docs/sunday-guide.md`](docs/sunday-guide.md) (step-by-step: hardware to working cluster)**, [`docs/dry-run-cachyos.md`](docs/dry-run-cachyos.md) (KVM dry run on Linux), [`docs/vm-testbed.md`](docs/vm-testbed.md) (rehearse on VirtualBox), [`docs/os-pinning.md`](docs/os-pinning.md), [`docs/network.md`](docs/network.md), [`docs/storage.md`](docs/storage.md), [`docs/status.md`](docs/status.md), [`docs/nationals-benchmarks.md`](docs/nationals-benchmarks.md).

## Development

```bash
make check          # yamllint, ansible-lint, shellcheck, ruff, syntax-check, pytest, manifest validation
```
Work on a branch; the nationals repo enforces `dev` -> `main`, and we mirror that habit.
