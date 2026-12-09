# HPCG (nationals, 7 %)

Rules: `HPL_HPCG/README.md` in <https://github.com/chpc-tech-eval/scc-nationals26> (read 2026-12-06).

| | |
|---|---|
| Version | HPCG 3.1 or newer, standard double precision. No reduced-precision variants. |
| Two builds are required | **open** (GCC + OpenMPI/MPICH) and **vendor** (AMD: AOCC). Prebuilt/vendor-optimised binaries are allowed if the README says where they came from. |
| Valid | the report says `HPCG result is VALID`, run time at least **1800 s**. Result = the GFLOP/s rating in the final summary. |
| Submit, per build | `README.md` (compiler, MPI, versions, exact commands), the setup file (`Make.hpc_*`) or build script, `hpcg.dat`, the report of the best valid run, the binary. |

## Commands
```bash
hpc bench build hpcg --stack os-gcc14-ompi5-openblas
hpc bench run   hpcg --stack os-gcc14-ompi5-openblas --preset smoke --wait
hpc bench experiment hpcg --preset tune-48x1 --repeat 2      # 5-minute runs over every built MPI stack
hpc bench run   hpcg --stack <best> --preset official-48x1   # the 1800 s submission run
hpc bench compare hpcg --preset official-48x1
```
Arguments: `NX NY NZ` (local grid per rank; multiples of 8), `TIME`, `VARIANT=mpi|omp`, `MPI_FLAGS`, `BIND=none`.
Run directory: `hpcg.dat`, `HPCG-Benchmark_3.1_*.txt` (the report to submit), `hpcg-summary.txt` (same file, fixed name), `job.sbatch`.
Binaries and the generated setup files: `~/hpc-work/build/hpcg/<stack>/install/`.

## Build matrix
HPCG has no BLAS; what differs between stacks is the C++ compiler, the MPI library and the flags.

| Stack | Class | What it tests |
|---|---|---|
| `os-gcc14-ompi5-openblas` | open | GCC 14 `-O3 -march=znver5`, OpenMPI 5 |
| `os-gcc14-mpich-openblas` | open | MPICH over TCP |
| `vendor-gcc14-ompi5-aocl` | vendor | same compiler as the open build: expect the same number (a control) |
| `vendor-aocc5-ompi5-aocl` | vendor | AOCC code generation |

Each stack yields two binaries: `xhpcg-mpi` (`-DHPCG_NO_OPENMP`) and `xhpcg-omp`. The reference symmetric Gauss-Seidel smoother is not
threaded, so one rank per core (`VARIANT=mpi`) is normally the faster choice; `tune-6x8` exists to check that here.

## Sizing
- HPCG is limited by memory bandwidth, and only 4 of 12 memory channels are populated on the compute nodes (2 on the head): expect the
  head to be the slowest node and scaling within a node to flatten early. Try fewer ranks per node (copy a preset with
  `ntasks_per_node: 8` or `12`) before assuming 16 is best.
- Memory per rank is roughly 0.8 GB at 104^3 and 2.1 GB at 144^3. The head has 64 GB for 16 ranks: stay at or below about 160^3 with one
  rank per core. An official run should use a realistic share of memory; do not shrink the grid to raise the rating.
- No `-ffast-math` in the build: the rules require a standard FP64 run that validates.

## Open points
- The sha256 of the tarball is not pinned yet.
- AMD publishes an optimised HPCG binary; using it is allowed but must be documented. Not packaged here.
- Status: **build and run scripts were exercised in the authoring container** with the HPCG source from GitHub (GCC 13 + Open MPI 4.1,
  4 ranks, 32^3 grid); nothing has run on the cluster.
