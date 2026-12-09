# Assumptions and open questions

Nothing here has been verified on the real machines. Items marked **DECIDE** change the repo's behaviour.

## Hardware: the two spreadsheets disagree
| | `SCC_UPtime_v8_1.xlsx` (design) | `CSIR_SCC_UPtime.xlsx` (BOM) |
|---|---|---|
| Nodes | 3x DL325 Gen11, 1x EPYC 9135 (16C, 3.65 GHz base) | same |
| Memory | 16 GB DDR5-4800 RDIMMs; head 2, compute 4 | 32 GB DDR5-6400 RDIMMs; head 2, compute 4 |
| Disks | head 1x 600 GB, compute 1x 300 GB (HDD) | 2x 300 GB 10K SAS per node (final BOM), behind a MR408i-o RAID controller |
| Boot | PXE / network boot from head (design notes) | n/a |
**DECIDED:** the organiser BOM is correct (32 GB DDR5-6400; head 2 DIMMs = 64 GB, compute 4 = 128 GB), but the team received upgrades/swaps, so
re-verify with `dmidecode -t memory` and `lsblk`. `slurm_real_memory_mb` stays a required per-host value (take it from `slurmd -C`).
Either way only 4 of 12 memory channels are populated on compute nodes (2 on the head), which limits bandwidth-bound
workloads (HPCG, WRF, llama.cpp, ExaHyPE). Verify DIMM speed supported by the CPU/board on arrival
(`dmidecode -t memory`, `hpc hw detect --full`).

## Other assumptions made
- **Local OS install on every node** (as stated in the brief). The design sheet's PXE/NFS-root idea is not implemented.
- **No switch, full mesh (decided):** three direct DAC cables (head-compute1, head-compute2, compute1-compute2), each a point-to-point /30,
  plus a /32 identity address per node on a dummy interface (`cluster_ip`). Every node pair has a dedicated 10G link; no node forwards
  other nodes' traffic in normal operation. The head's separate uplink port gives the compute nodes internet via NAT. If a cable fails,
  higher-metric routes fail over through the third node. Details and the discovery procedure: `docs/network.md`. Addresses are
  examples from 10.77.0.0/16; NIC names are placeholders until Sunday.
- **The head node is also a compute node** in Slurm (48 cores total).
- **Homogeneous CPUs**: builds happen on the head with `znver5` flags and run everywhere. `hpc hw detect` shows the
  compiler-detected `-march=native` for a sanity check.
- **Rocky release: 9.9 (decided; the rules allow any OS).** See `docs/os-pinning.md`. The repo asserts the installed release
  (`base_expected_os_version`) and does not pin dnf by default (9.9 is the current 9.x). Assumed, to be shown by the dry run: `gcc-toolset-14`
  exists in 9.9 AppStream and its kernel handles Zen 5 (check `lscpu`, THP, NUMA).
- **SMT** stays on (`tuning_smt: "on"`), Slurm sees 2 threads/core. Compare off/on for HPL/HPCG.
- **Nodes have no InfiniBand/RoCE** per the BOM; MPI uses TCP over 10GbE.
- **No GPUs**, so no GPU monitoring.
- **Disabled security by request:** firewalld off, SELinux disabled, passwordless sudo for `hpcadmin`, `mitigations=off`,
  anonymous Grafana admin. Revisit nothing; just don't expose these nodes beyond the competition LAN.
- **IO500 storage** (partitioning, filesystem, which disks) is deliberately not automated.

## Hardware confirmed by `Final_BOM_From_CHPC.xlsx` (organiser BOM, 3 x HPE ProLiant DL325 Gen11 8SFF)
- CPU: 1 x AMD EPYC 9135 (16 cores, 3.65 GHz, 200 W) per node. No GPUs.
- Memory: DDR5-6400 32 GB RDIMMs: head 2 (64 GB), each compute node 4 (128 GB). Only 2 or 4 of 12 channels are populated, so memory bandwidth
  is far below the platform maximum: use NPS=1 and measure `mem-triad`.
- Storage: 2 x 300 GB SAS 12G 10K HDD per node behind an HPE MR408i-o Gen11 RAID controller (4 GB cache, battery). Disks are only visible
  to Linux as virtual drives you create in the controller (`docs/storage.md`).
- Network: head = Broadcom BCM57412 2-port 10Gb SFP+ (PCIe) + Broadcom BCM5719 4-port 1GbE BASE-T (OCP): the uplink is a 1GbE BASE-T port.
  Compute nodes = BCM57412 2-port 10Gb SFP+ (OCP) only: both ports are mesh ports, there is no other data NIC. 4 x 1 m Aruba 10G SFP+ DAC cables
  (3 for the mesh, 1 spare): the nodes must sit next to each other. Linux drivers: `bnxt_en` (10G), `tg3` (1G).
- Management: iLO 6 with an iLO Advanced licence on every node (remote console and virtual media work). Each node has a dedicated iLO port.

## BIOS / firmware checklist (verify names in iLO on the day)
Performance-oriented workload profile, memory interleaving/NPS mode (try NPS1 vs NPS2/4 for bandwidth-bound codes),
SMT as planned, power/determinism settings, no C-state limits that hurt latency, identical settings on all three nodes.
Record the chosen settings in the repo; `hpc hw detect` stores `lscpu`/`numactl` output for comparison.

## Unverified items in this repo
- Checksums: pinned for OpenBLAS 0.3.28, Prometheus 2.55.1, node_exporter 1.8.2 (downloaded and hashed). **Unpinned:** OpenMPI 5.0.6,
  MPICH 4.2.3, BLIS 1.1, FFTW 3.3.10, Slurm 25.11.6 (hosts unreachable from the authoring sandbox). Builds refuse unpinned sources.
- `aocc`, `aocl` recipes: written from documentation, never run. `grafana-11.4.0` availability and the Slurm RPM build flags
  (`pmix`) are unverified. All Ansible roles are untested on Rocky 9.9.
- Slurm 25.11.6 and the prep repo's overall procedure were taken from `chpc-tech-eval/scc`; its Intel-based performance
  conclusions are **not** reused.
- llama.cpp: checked 2026-12-06, upstream tag `v0.6.0` exists and is commit `d81235049384534c167caea52b85a694f6103d14`
  (`benchmarks/llamacpp/build.sh` verifies it).

## Review notes from the nationals integration (2026-12-06): things to test on the hardware, nothing changed in the roles
The infrastructure was left as it is. These points came up while wiring the benchmarks to it; each is cheap to check on Sunday.

1. **Open MPI over the three /30 links.** `/etc/profile.d/hpc-mpi-net.sh` sets `OMPI_MCA_btl_tcp_if_include` to all three link
   subnets. Every node is on two of them, so each rank advertises two addresses. For a pair of nodes only one of those address
   pairs shares a cable (e.g. head 10.77.1.1 <-> compute1 10.77.1.2); the other pair (head 10.77.2.1, compute1 10.77.3.1) is on
   different subnets. Open MPI's TCP BTL can still try to use that second pair as an extra link; there is no direct route for it
   (it works only through the third node, or not at all), which shows up as a hang at `MPI_Init`/first large message or as
   "connect() ... failed". **Test:** `hpc bench run mpi-pingpong` on every node pair AND a 3-node run, with
   `--arg REPORT_BINDINGS=1`; watch `ip -s link` on the third node for traffic that should not be there.
   **If it misbehaves**, either of these fixes it without touching the cabling:
   - use the identity addresses only: `OMPI_MCA_btl_tcp_if_include=10.77.0.0/24` (the `scc0` /32 addresses; the kernel routes
     each peer over its direct cable, metric 100), or
   - keep the link subnets and add host routes so that every peer link address is reachable
     over the direct cable.
   MPICH (Hydra/ch4:ofi over TCP) resolves peers by hostname -> identity address and is not affected the same way.
2. **Open MPI 5 ignores `OMPI_MCA_oob_tcp_if_include`.** Its runtime is PRRTE: the variable is `PRTE_MCA_oob_tcp_if_include`
   (Open MPI 4.1.x still reads the `OMPI_MCA_` name). Harmless if the default interface choice works; set both if `mpirun`
   cannot start remote daemons.
3. **Failover return path.** The metric-200 routes cover the identity addresses. A packet whose source is a link address
   (e.g. 10.77.3.1) has no return route on the node that is not on that link. Only matters while a cable is down.
4. **`roles/network` on a compute node starts with `dnf`** (NetworkManager prerequisites). That needs the default route that
   `discover-links.py --apply` sets up; without `--apply` the first play on the compute nodes has no internet.
5. **NFS `async` and IO500:** see `benchmarks/io500/README.md`.
6. **Rocky release:** the nationals brief given to this integration says 9.5; this repository says 9.9 everywhere
   (`base_expected_os_version` is empty by default, so nothing breaks, but `gcc-toolset-14` needs >= 9.5: fine either way).
7. **`cluster-design` spreadsheet says star topology**, the repository and the team say full mesh. The repository is right;
   fix the spreadsheet before it is submitted as design documentation.
