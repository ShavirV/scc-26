# Assumptions and open questions

Nothing here has been verified on the real machines. Items marked **DECIDE** change the repo's behaviour.

## Hardware: the two spreadsheets disagree
| | `SCC_UPtime_v8_1.xlsx` (design) | `CSIR_SCC_UPtime.xlsx` (BOM) |
|---|---|---|
| Nodes | 3x DL325 Gen11, 1x EPYC 9135 (16C, 3.65 GHz base) | same |
| Memory | 16 GB DDR5-4800 RDIMMs; head 2, compute 4 | 32 GB DDR5-6400 RDIMMs; head 2, compute 4 |
| Disks | head 1x 600 GB, compute 1x 300 GB (HDD) | 2x 300 GB (head), 2 per compute line |
| Boot | PXE / network boot from head (design notes) | n/a |
**DECIDED:** the organiser BOM is correct (32 GB DDR5-6400; head 2 DIMMs = 64 GB, compute 4 = 128 GB), but the team received upgrades/swaps, so
re-verify with `dmidecode -t memory` and `lsblk`. `slurm_real_memory_mb` stays a required per-host value (take it from `slurmd -C`).
Either way only 4 of 12 memory channels are populated on compute nodes (2 on the head), which limits bandwidth-bound
workloads (HPCG, WRF, llama.cpp, ExaHyPE). Verify DIMM speed supported by the CPU/board on arrival
(`dmidecode -t memory`, `hpc hw detect --full`).

## Other assumptions made
- **Local OS install on every node** (as stated in the brief). The design sheet's PXE/NFS-root idea is not implemented.
- **No switch (decided):** nodes are DAC-linked to the head, which bridges its SFP+ ports (`br-cluster`, STP off, MTU `network_mtu`) and NATs
  the cluster to the WAN. One L2 subnet keeps Slurm/NFS/MPI simple. The cost: compute1<->compute2 traffic crosses the head's CPU and shares
  its links. Mitigation: Slurm partition `workers` (compute1+2 only) vs `compute` (all three), `validate.yml` tests path MTU, and
  `iperf3` should be run early. A direct compute1-compute2 cable (if free SFP+ ports exist) would remove the head from that path, see the
  questions in chat. NIC names, addresses and the WAN port are placeholders until the hardware is seen.
- **The head node is also a compute node** in Slurm (48 cores total).
- **Homogeneous CPUs**: builds happen on the head with `znver5` flags and run everywhere. `hpc hw detect` shows the
  compiler-detected `-march=native` for a sanity check.
- **Rocky is pinned to 9.5 (decided)**, see `docs/os-pinning.md` for the rationale and the offline-mirror fallback. The repo assumes
  `gcc-toolset-14` exists in 9.5 AppStream and that the 9.5 kernel handles Zen 5 (check `lscpu`, THP, NUMA). The VM test bed verifies the
  repository and package assumptions.
- **SMT** stays on (`tuning_smt: "on"`), Slurm sees 2 threads/core. Compare off/on for HPL/HPCG.
- **Nodes have no InfiniBand/RoCE** per the BOM; MPI uses TCP over 10GbE.
- **No GPUs**, so no GPU monitoring.
- **Disabled security by request:** firewalld off, SELinux disabled, passwordless sudo for `hpcadmin`, `mitigations=off`,
  anonymous Grafana admin. Revisit nothing; just don't expose these nodes beyond the competition LAN.
- **IO500 storage** (partitioning, filesystem, which disks) is deliberately not automated.

## BIOS / firmware checklist (verify names in iLO on the day)
Performance-oriented workload profile, memory interleaving/NPS mode (try NPS1 vs NPS2/4 for bandwidth-bound codes),
SMT as planned, power/determinism settings, no C-state limits that hurt latency, identical settings on all three nodes.
Record the chosen settings in the repo; `hpc hw detect` stores `lscpu`/`numactl` output for comparison.

## Unverified items in this repo
- Checksums: pinned for OpenBLAS 0.3.28, Prometheus 2.55.1, node_exporter 1.8.2 (downloaded and hashed). **Unpinned:** OpenMPI 5.0.6,
  MPICH 4.2.3, BLIS 1.1, FFTW 3.3.10, Slurm 25.11.6 (hosts unreachable from the authoring sandbox). Builds refuse unpinned sources.
- `aocc`, `aocl` recipes: written from documentation, never run. `grafana-11.4.0` availability and the Slurm RPM build flags
  (`pmix`) are unverified. All Ansible roles are untested on Rocky 9.5.
- Slurm 25.11.6 and the prep repo's overall procedure were taken from `chpc-tech-eval/scc`; its Intel-based performance
  conclusions are **not** reused.
- The nationals README gives llama.cpp as "v0.6.0, commit d812350"; that does not look like upstream's tag scheme: check before building.
