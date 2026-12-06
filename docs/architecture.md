# Architecture

## Responsibilities

| Component | Owns | Never contains |
|---|---|---|
| **Ansible** (`roles/`, `playbooks/`) | OS state, network, users, NFS, tuning, Slurm, Lmod, monitoring, installing build prerequisites, *invoking* `hpc sw build` | compile logic, flags, benchmark knowledge |
| **Software framework** (`software/`, `hpc sw`) | recipes, versions, sha256 pins, build options, install prefixes, modulefiles, stack definitions | benchmark logic |
| **Benchmark framework** (`hpc bench`) | stack resolution, building a benchmark against a stack, Slurm submission, validation, metric parsing, result records, comparison | per-application knowledge |
| **Benchmarks** (`benchmarks/<name>/`) | how to build/run/validate *one* application | anything shared |

Benchmark authors edit only their directory. Infrastructure authors never touch `benchmarks/`.

## Flow

```
ansible-playbook site.yml                      (controller -> nodes)
   |- infrastructure: base network chrony users ssh nfs tuning
   |- services:       lmod munge slurm              /opt/hpc (NFS from head)
   |- monitoring:     node_exporter prometheus grafana
   `- software:       prerequisites, `hpc` CLI, [--tags build] -> hpc sw build --stack ...
                                                      |
        software/packages/* + stacks/*  --->  /opt/hpc/sw/<pkg>/<ver>/<variant>  +  /opt/hpc/modulefiles
                                                      |
hpc bench build X --stack S   -> ~/hpc-work/build/X/S/        (uses stack env)
hpc bench run   X --stack S   -> sbatch job.sbatch -> run.sh -> validate.sh -> `hpc bench finalize`
                              -> ~/hpc-work/results/X/S/<preset>-<ts>/result.json
hpc bench compare X           -> ranking table (markdown)
```

## Directory conventions

| Path | Purpose |
|---|---|
| `/opt/hpc` (`$HPC_ROOT`) | shared tree, NFS-exported from head |
| `/opt/hpc/sw/<pkg>/<version>/<variant>` | one install. variant = `<compiler>[-<mpi>][-<profile>][-<option>_<value>]`, e.g. `gcc14-openmpi5.0.6-znver5` |
| `/opt/hpc/sw/.state/...` | `env.json` + build stamp per install (idempotence) |
| `/opt/hpc/modulefiles/<pkg>/<version>[-<variant>].lua`, `stack/<name>.lua` | generated Lmod modules |
| `/opt/hpc/cache/sources`, `/opt/hpc/cache/vendor` | source tarballs (sha256-pinned) / licence-gated vendor archives; copy the cache to work offline |
| `/opt/hpc/repo` | synced copy of `bin framework software benchmarks` used by Ansible-driven builds |
| `~/hpc-work/{build,results}` (`$HPC_WORK`) | per-user benchmark builds and results (NFS home, visible on all nodes) |
| `/opt/hpc/cache/data/<benchmark>`, `/opt/hpc/cache/venv/<name>` | benchmark input data (models, WRF case) and Python environments for checks/figures |
| `benchmarks/_shared/` | shell helpers sourced by the nationals benchmarks (`lib.sh`, `wrf-build.sh`) |

## Design decisions

- **Stacks instead of a hierarchical Lmod tree.** Flat modules + explicit stack files are easy to read, validate
  and generate. Lmod `family()` still prevents loading two compilers/MPIs/BLAS at once.
  Structural rules are checked by the stack validator (one compiler; libraries built with the stack's compiler and
  MPI; recipe-declared supported compilers); empirical exclusions go in `software/compat.yml` with a reason.
- **One source of truth for environments.** A recipe's `env:` block is rendered to an `env.json` and a Lua modulefile;
  builds, job scripts (`hpc env`) and interactive `module load` therefore see identical environments.
- **Builds are not Ansible.** Ansible only calls `hpc sw build`, which is idempotent through stamps
  (recipe contents + version + variant). Re-running the playbook rebuilds nothing unless a recipe changed.
- **Capabilities, not names.** Recipes `provides:` (`blas`, `fft`, `mpi`, `c`, `fortran`, ...), benchmarks `needs:`.
  Adding AOCL or BLIS to a benchmark's candidate list needs no benchmark change.
- **Profile vs. option.** `profiles.yml` = compiler-flag sets applied to everything in a stack (`znver5`).
  Package `options:` = recipe-specific switches (OpenBLAS `target`/`threading`, BLIS `config`). Non-default options
  become part of the variant, so experiments never overwrite each other.
- **Unverified checksums are refused**, not silently accepted: `hpc sw fetch --trust-first-use` prints the hash to pin.
- **Native monitoring** (pinned Prometheus/node_exporter binaries, Grafana RPM). No containers on a
  memory-bandwidth-constrained cluster. New exporters: drop a file into `/etc/prometheus/targets.d/` or add
  `prometheus_extra_scrape_configs`; custom metrics: write `*.prom` into node_exporter's textfile directory.
- **Head node is also a compute node** (3 nodes counted in Rpeak). It additionally hosts NFS, Slurmctld and
  monitoring, so its benchmark results can differ; keep that in mind when interpreting multi-node scaling.
- **Out of scope for now:** PXE/diskless provisioning, disk partitioning/RAID/filesystems for IO500 (destructive and
  a team decision; the NFS role will export whatever filesystem you create), GPU monitoring (no GPUs in the BOM).
