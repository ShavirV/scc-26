# HPL (nationals, 7 %)

Source of the rules: `HPL_HPCG/README.md` in <https://github.com/chpc-tech-eval/scc-nationals26> (read 2026-12-06).

| | |
|---|---|
| Version | HPL 2.3 (`https://www.netlib.org/benchmark/hpl/hpl-2.3.tar.gz`), double precision only. No HPL-MxP / HPL-AI. |
| Two builds are required | **open**: GCC + OpenMPI or MPICH + OpenBLAS/BLIS. **vendor**: "the AMD equivalent (AOCC, AOCL)". |
| Valid | residual check `PASSED`. Result = Rmax in GFLOPS from the output. Best valid run per build; say which run it is. |
| Prebuilt binaries | allowed (e.g. AMD's Zen HPL binary); the README must say where it came from, the version and how it was obtained. |
| Submit, per build | `README.md` (compiler, MPI, BLAS, versions, exact commands), the build script/Makefile, `HPL.dat`, the output of the best run, the `xhpl` binary. |

## Commands
```bash
hpc bench stacks hpl                                         # candidate stacks (open and vendor)
hpc bench build hpl --stack os-gcc14-ompi5-openblas
hpc bench run   hpl --stack os-gcc14-ompi5-openblas --preset smoke --wait
hpc bench run   hpl --stack os-gcc14-ompi5-openblas --preset cluster-48x1 --arg NB=232
hpc bench experiment hpl --preset single-node --repeat 2     # every built stack, one job at a time, then the ranking
hpc bench compare hpl --preset cluster-48x1
```
Arguments (`--arg K=V`): `N` (0 = from memory), `NB`, `P`, `Q`, `MEM_FRACTION`, `PFACT`, `NBMIN`, `NDIV`, `RFACT`, `BCAST`, `DEPTH`, `SWAP`,
`MPI_FLAGS`, `BIND=none`, `REPORT_BINDINGS=1`.

## What to submit from a run directory
`~/hpc-work/results/hpl/<stack>/<preset>-<id>/` holds `HPL.dat`, `HPL.out`, `job.sbatch` (the exact commands) and `result.json`.
The binary, `build.sh`, the generated `Makefile` and `config.log` are in `~/hpc-work/build/hpl/<stack>/install/`; `build-info.txt` there
lists compiler, MPI and BLAS for the README.

## Build matrix
| Stack | Class | Compiler | MPI | BLAS | Question it answers |
|---|---|---|---|---|---|
| `os-gcc14-ompi5-openblas` | open | GCC 14 | OpenMPI 5 | OpenBLAS 0.3.28 (source) | baseline |
| `os-gcc14-ompi5-blis` | open | GCC 14 | OpenMPI 5 | BLIS 1.1 | BLIS vs OpenBLAS kernels on Zen 5 |
| `os-gcc14-mpich-openblas` | open | GCC 14 | MPICH 4.2 | OpenBLAS | MPI implementation over TCP |
| `vendor-gcc14-ompi5-aocl` | vendor | GCC 14 | OpenMPI 5 | AOCL-BLIS | library effect alone |
| `vendor-aocc5-ompi5-aocl` | vendor | AOCC 5 | OpenMPI 5 | AOCL-BLIS | the full AMD toolchain (the build the rules name) |

More points on the matrix are stack files, not code: an OpenBLAS `target` (`options: {openblas: {target: SKYLAKEX}}`), a BLIS `config`,
OpenBLAS `threading: pthreads`. HPL spends its time in DGEMM, so rank the BLAS candidates first with `blas-dgemm` (minutes), then run HPL
only on the best two or three.

## Hardware facts that decide the configuration
- 3 nodes x 16 cores (EPYC 9135, Zen 5, AVX-512), two 8-core L3 domains per node. Rpeak in the design sheet: 5606 GFLOPS.
- **Memory is uneven: head 64 GB, compute nodes 128 GB each.** HPL gives every rank the same share, so with equal ranks per node the head
  limits N: `N=0` uses `3 x 64 GB x MEM_FRACTION`. The `workers-32x1` preset uses only the two 128 GB nodes (larger N, 32 instead of 48
  cores). Measure both; more cores normally wins. Keep the head's page cache small before a run (it also serves NFS).
- 10 GbE TCP, no RDMA: prefer fewer, larger ranks if communication shows up (`cluster-6x8`, `cluster-3x16` use a threaded BLAS).
- SMT: presets request one task per physical core (`--hint=nomultithread`). SMT off in the BIOS/OS is a separate experiment
  (`tuning-profiles/hpl-smt-off.yml`).
- Long runs heat the nodes: `result.json` records CPU MHz and temperatures before and after (`system`).

## Open points
- "Vendor build" for AMD is defined as AOCC + AOCL. Whether GCC + AOCL also counts as vendor is **not stated: ask before submitting it**.
- The netlib tarball's sha256 is not pinned (host unreachable when this was written).

## Status
- **Compiled and smoke-validated** in the authoring container (GCC 13, Open MPI 4.1.6, distribution OpenBLAS): the `smoke` preset
  (N = 8000, NB = 192, 2 x 2 ranks) ended with the residual check `PASSED`; GFLOPS, time and N were parsed from `HPL.out`.
  The source there was the HPL 2.3 tree from <https://github.com/icl-utk-edu/hpl> (netlib was unreachable), not the netlib tarball.
- **Never run:** the automatic N (memory-based, needs `srun` across the job's nodes), any multi-node run, BLIS, AOCL, AOCC, the
  cluster. No performance number exists.
