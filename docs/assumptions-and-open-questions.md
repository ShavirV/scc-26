# Assumptions and open questions

Nothing here has been verified on the real machines. Items marked **DECIDE** change the repo's behaviour.

## Hardware: the two spreadsheets disagree
| | `SCC_UPtime_v8_1.xlsx` (design) | `CSIR_SCC_UPtime.xlsx` (BOM) |
|---|---|---|
| Nodes | 3x DL325 Gen11, 1x EPYC 9135 (16C, 3.65 GHz base) | same |
| Memory | 16 GB DDR5-4800 RDIMMs; head 2, compute 4 | 32 GB DDR5-6400 RDIMMs; head 2, compute 4 |
| Disks | head 1x 600 GB, compute 1x 300 GB (HDD) | 2x 300 GB (head), 2 per compute line |
| Boot | PXE / network boot from head (design notes) | n/a |
**DECIDE:** which is real. The repo makes `slurm_real_memory_mb` a required per-host value and assumes nothing else.
Either way only 4 of 12 memory channels are populated on compute nodes (2 on the head), which limits bandwidth-bound
workloads (HPCG, WRF, llama.cpp, ExaHyPE). Verify DIMM speed supported by the CPU/board on arrival
(`dmidecode -t memory`, `hpc hw detect --full`).

## Other assumptions made
- **Local OS install on every node** (as stated in the brief). The design sheet's PXE/NFS-root idea is not implemented.
- **No switch:** nodes are DAC-linked to the head. The repo bridges the head's SFP+ ports (`br-cluster`) so compute-to-compute
  traffic crosses the head at L2. **DECIDE:** bridge vs routed vs getting a switch; bridging costs head CPU and caps
  2-hop MPI traffic at one 10G link. Measure with `iperf3` early. NIC names, addresses and the WAN port are placeholders.
- **The head node is also a compute node** in Slurm (48 cores total).
- **Homogeneous CPUs**: builds happen on the head with `znver5` flags and run everywhere. `hpc hw detect` shows the
  compiler-detected `-march=native` for a sanity check.
- **Rocky stays on 9.5**: `base_dnf_releasever` is empty by default, so `dnf` may move to a later 9.x. **DECIDE** (and
  verify the vault mirrors) if exact 9.5 matters. The repo assumes `gcc-toolset-14` exists in 9.5 AppStream and that the 9.5
  kernel handles Zen 5 (check `cpupower frequency-info`, `lscpu` model name, THP, NUMA).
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
