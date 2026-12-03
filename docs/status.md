# Implementation status

Verified here = executed in the authoring sandbox (no Rocky 9.5, no cluster, no systemd, no Galaxy access).

## Verified
- yamllint, ansible-lint (production profile), `--syntax-check` of every playbook, shellcheck, ruff, pytest (15 tests),
  `hpc sw check`, `hpc bench check`.
- Framework logic offline: stack/recipe resolution, result parsing/ranking, link-check classification (incl. real `ldd`).
- `mem-triad` compiled with GCC and ran (OpenMP); `mpi-pingpong` compiled with MPICH.

## Not verified (needs the hardware or network)
- Every Ansible role on Rocky 9.5: package names (CRB `openblas-devel`, `gcc-toolset-14-*`, `clang`/`libomp`), NetworkManager
  bridge, NFS, tuned, grubby, SMT unit, Slurm RPM build, Prometheus/Grafana install, and all `validate` assertions.
- `mpi-pingpong` execution (MPI launch is broken in the sandbox: even a hello-world got rank 0/1 twice).
- Source downloads and sha256 for OpenMPI, MPICH, BLIS, FFTW, Slurm (unpinned; builds refuse them without `--trust-first-use`).
- AOCC/AOCL recipes (vendor archives, never run); Clang `-march=znver5` support in the distro Clang version.
- Whether Zen 5 kernels in OpenBLAS 0.3.28 / BLIS 1.1 are good: that is what the framework exists to measure.

## Open decisions (see assumptions file)
Real memory size/DIMMs, NIC names and addressing, bridge vs switch, whether to stay on 9.5 after `dnf update`.

## Not implemented
GPU roles (no GPUs in the BOM), Slurm accounting/slurmdbd (not needed for scoring; `AccountingStorageType=none`),
Slurm exporter and CPU-frequency/temperature dashboards beyond what node_exporter exposes, hdf5/netcdf recipes, oneMKL
recipe, IO500 storage setup.
