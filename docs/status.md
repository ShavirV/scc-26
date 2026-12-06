# Implementation status

Verified here = executed in the authoring sandbox (no Rocky 9.9, no cluster, no systemd, no Galaxy access).

## Verified
- yamllint, ansible-lint (production profile), `--syntax-check` of every playbook, shellcheck, ruff, pytest (22 tests),
  `hpc sw check`, `hpc bench check`.
- Framework logic offline: stack/recipe resolution, result parsing/ranking, link-check classification (incl. real `ldd`).
- `mem-triad` compiled with GCC and ran (OpenMP); `mpi-pingpong` compiled with MPICH.

## Nationals benchmark integration (added 2026-12-06)
All nine challenges have a benchmark directory (ten directories: WRF has two). Per-benchmark status with the exact meaning of
implemented / compiled / validated / performance-validated, the problems found and the outstanding work are in
[`nationals-benchmarks.md`](nationals-benchmarks.md), sections 5 to 7. In short:
- Compiled and smoke-validated in the authoring container: HPL, HPCG, SPECFEM3D (on HDF5 1.14.2), WRF `em_quarter_ss` build check,
  llama.cpp (tools only, no model). Recipes built there: `hdf5`, `netcdf-c`, `netcdf-fortran`.
- Compiled, run incomplete: IO500.
- Written but never built (source hosts unreachable from the container): ECsim-X (+ `petsc`, `h5hut`), ExaHyPE 2, the WRF
  CONUS case, MATLAB.
- Nothing has run on the cluster, on Rocky 9, with GCC 14 or AOCC, under Slurm, or on more than one node.
- Ansible changes of this integration (not applied anywhere): extra OS packages in `roles/hpc_software`
  (`hpc_software_nationals_packages`) and `X11Forwarding yes` in `roles/ssh` (`ssh_x11_forwarding`). ansible-lint and
  `--syntax-check` were NOT re-run for them (no Ansible in the container); yamllint passes.

## Not verified (needs the hardware or network)
- `vm-testbed/create-vms-libvirt.sh` and `docs/dry-run-cachyos.md`: written for KVM/libvirt, never run (no KVM in the authoring sandbox). MR408i RAID menu names (`docs/sunday-guide.md` 3.5) come from general MegaRAID knowledge, not from an HPE manual.
- `docs/sunday-guide.md`: iLO/BIOS menu names come from HPE manuals' tables of contents and published SPEC reports for DL325 Gen11, not from your machines. The discovery flow assumes compute NICs can be raised by hand (`ip link set up`) and that firewalld allows ICMPv6 echo and ssh on link-local addresses (defaults do).
- Full-mesh network: the connection/route generator was rendered offline and the route tables inspected, but never applied by NetworkManager
  (`routes4`, `dummy`, `route_metric4` handling in the installed community.general), nor the failover behaviour, nor Open MPI's pairing over three subnets.
- `scripts/discover-links.py`: matching logic unit-tested with synthetic data; IPv6 link-local discovery, ssh bootstrap and `--apply` never run on real NICs.
- `roles/scratch` (destructive disk setup) and the vendor-archive hash check were never executed.
- VM test bed (`inventories/vm-test`, `vm-single`, `vm-testbed/create-vms.ps1`): inventories parse and lint; the PowerShell script and the VirtualBox steps were never run (no Windows/VirtualBox here).
- That `gcc-toolset-14`, `clang`, `libomp`, CRB `openblas-devel` exist in Rocky 9.9 (first thing the dry run shows).
- Every Ansible role on Rocky 9.9: package names (CRB `openblas-devel`, `gcc-toolset-14-*`, `clang`/`libomp`), NetworkManager
  bridge, NFS, tuned, grubby, SMT unit, Slurm RPM build, Prometheus/Grafana install, and all `validate` assertions.
- `mpi-pingpong` execution (MPI launch is broken in the sandbox: even a hello-world got rank 0/1 twice).
- Source downloads and sha256 for OpenMPI, MPICH, BLIS, FFTW, Slurm (unpinned; builds refuse them without `--trust-first-use`).
- AOCC/AOCL recipes (vendor archives, never run); Clang `-march=znver5` support in the distro Clang version.
- Whether Zen 5 kernels in OpenBLAS 0.3.28 / BLIS 1.1 are good: that is what the framework exists to measure.

## Decided
Organiser BOM is correct (32 GB DDR5-6400); no switch: routed full mesh (3 cables, /30 per link, /32 identity per node) with head NAT uplink; Rocky 9.9 (any OS allowed by the rules; see docs/os-pinning.md).

## Fixed in this revision
- Network was configured after `dnf`, so compute nodes had no internet: `infrastructure.yml` now brings up head then compute network first.
- `nmcli` module prerequisites (`NetworkManager-libnm`, `python3-gobject-base`) were never installed.
- If a minor-release pin is set, EPEL repos would break (no `epel-9.x`): mapped to `9`. The default is now no pin; the OS release is asserted instead (`base_expected_os_version`).
- Controller on Rocky's Python 3.9 needs ansible-core 2.15 and community.general < 11: `requirements-controller.txt`.

## Open decisions (see assumptions file)
NIC names (Sunday), venue address ranges (10.77.0.0/16 is an example), disk type/layout (`docs/storage.md`).

## Not implemented
GPU roles (no GPUs in the BOM), Slurm accounting/slurmdbd (not needed for scoring; `AccountingStorageType=none`),
Slurm exporter and CPU-frequency/temperature dashboards beyond what node_exporter exposes (each benchmark run now records
CPU MHz/temperature/load before and after in its `result.json`), oneMKL recipe (no nationals application needs it), IO500
storage setup (team decision: `benchmarks/io500/README.md`), ParaView (SPECFEM3D and ExaHyPE 2 videos are made on a laptop or
with a ParaView the team installs).
