# ExaHyPE 2: acoustic point explosion (nationals, 10 %)

Rules: `ExaHyPe 2/README.md` in <https://github.com/chpc-tech-eval/scc-nationals26> (read 2026-12-06).

| | |
|---|---|
| Source | Peano, `https://gitlab.lrz.de/hpcsoftware/Peano.git` at commit `60103030c864c95eff55a3f8363b45bdef5bfeb9` |
| Needs | C++20 compiler (GCC >= 14 recommended), CMake >= 3.20 or autotools, MPI >= 3.0, Python >= 3.9 + `requirements.txt` + `vtk` |
| Benchmark 1 | 2-D, one node, OpenMP: `--solver RusanovGlobalFixedFV --dimensions 2 --end-time 3.0 --min-depth 4 --amr-levels 0 --patch-size 16 --number-of-snapshots 20`; thread-scaling study, **at least 5 configurations** |
| Benchmark 2 | 3-D, three nodes, MPI + OpenMP: `--solver RusanovGlobalAdaptiveFV --dimensions 3 --end-time 5.0 --min-depth 5 --amr-levels 2 --patch-size 16 --number-of-snapshots 20`; one rank per node in the README, plus a rank/thread study of **at least 5 configurations** |
| Submit | best log of each benchmark; both tables (ranks, ranks/node, threads/rank, RAM per node, run time); an MP4 per benchmark (ParaView); toolchain, versions, flags, Slurm script or `mpirun` line; bonus: scaling plot with `python/exahype2/postprocessing/plot-scaling.py` |

## Commands
```bash
hpc bench build exahype2 --stack os-gcc14-ompi5-openblas        # head node: needs internet (git clone, pip)
hpc bench run   exahype2 --stack os-gcc14-ompi5-openblas --preset smoke --wait
for t in 1 2 4 8 12 16; do hpc bench run exahype2 --stack os-gcc14-ompi5-openblas --preset b1-t$t; done
for c in 3x4 3x8 3x12 3x16 6x8 12x4 24x2; do hpc bench run exahype2 --stack os-gcc14-ompi5-openblas --preset b2-$c; done
python3 benchmarks/exahype2/scaling-table.py                     # the two submission tables from the recorded runs
bash benchmarks/exahype2/render.sh <result dir> <stack>          # patch files -> .vtu/.pvd for ParaView
```
The build keeps two Peano trees (`Peano-omp`, `Peano-mpi`) and three generated applications (`verify`, `b1`, `b2`) under
`$HPC_WORK/build/exahype2/<stack>/install/`; the benchmark arguments are fixed in `build.sh` and recorded in each application's
`GENERATE-COMMAND.txt`. `run.sh` wraps every process in `/usr/bin/time` and reports the largest per-node memory sum as
`max_rss_gb`, which is the "RAM usage per node" column.

## Build matrix
| Axis | Values | How |
|---|---|---|
| Compiler | GCC 14; AOCC 5 / LLVM (C++20 support to be confirmed on the real build) | stack |
| MPI (B2) | Open MPI 5, MPICH 4 | stack |
| Flags | default `$HPC_OPT_FLAGS -std=c++20 -fopenmp` (`-O3 -march=znver5`); alternatives through `EXAHYPE_CXXFLAGS` | `-Ofast`/`-ffast-math` only with a result comparison against a default-flags run |
| Threads | 1..16 physical cores, 32 with SMT (`b1-t32-smt`); `OMP_PLACES` cores/threads, `OMP_PROC_BIND` close/spread | presets, `--arg PLACES=`, `--arg BIND=` |
| Ranks x threads (B2) | 3x16, 3x12, 3x8, 3x4, 6x8, 12x4, 24x2 | presets |

No BLAS/FFT library is involved.

## Status: IMPLEMENTED, NEVER BUILT
`gitlab.lrz.de` was not reachable from the authoring environment, so the build has never run. `run.sh`, the per-node memory
accounting and `validate.sh` were exercised only with a stand-in executable (1 process, and 2 MPI ranks). Known unknowns, to be
settled on the first build on the head node (then update this section and `build.sh`):
1. The executable name. The README uses both `./acoustic_release` and `./Acoustic.Release`; `build.sh` takes whichever executable
   file the generator leaves in the application directory.
2. Whether `point-explosion.py` compiles the application itself (the README implies it) or leaves a `Makefile` to run.
3. Whether the generator can be run in a sibling copy of the application directory (`point-explosion-b1` ...). If it needs the
   original path, generate B1/B2 in place, one after the other.
4. The compiler flags `./configure` needs (`-std=c++20 -fopenmp` is our starting point; "the flags required to make the build
   work" are part of the submission).
5. Whether more than one rank per node is supported by the load balancing for this setup (presets `b2-6x8`, `b2-12x4`, `b2-24x2`).
6. Run times and memory: time limits in `benchmark.yml` are guesses.

The MP4 files are produced by hand in ParaView (File -> Save Animation) from the `.pvd` that `render.sh` writes; ParaView is not
installed by this repository.
