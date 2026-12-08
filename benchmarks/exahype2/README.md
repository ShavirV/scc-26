# ExaHyPE 2: Benchmark 1, acoustic point explosion (nationals, 10 % together with Benchmark 2)

Rules: `ExaHyPe 2/README.md` in <https://github.com/chpc-tech-eval/scc-nationals26> (re-read 2026-12-07; Benchmark 2 changed to
ExaGRyPE, see `benchmarks/exagrype`).

| | |
|---|---|
| Source | Peano, `https://gitlab.lrz.de/hpcsoftware/Peano.git` at commit `60103030c864c95eff55a3f8363b45bdef5bfeb9` |
| Needs | C++20 compiler (GCC >= 14), autotools (default) or CMake >= 3.20, Python >= 3.9 + `requirements.txt` + `vtk` (venv). MPI is not needed for Benchmark 1 |
| Benchmark 1 | 2-D, one node, OpenMP: `--solver RusanovGlobalFixedFV --dimensions 2 --end-time 3.0 --min-depth 4 --amr-levels 0 --patch-size 16 --number-of-snapshots 20`; thread-scaling study, **at least 5 configurations** |
| Submit | best log; table (MPI ranks, ranks per node, threads per rank, RAM per node, run time); MP4 (ParaView); toolchain, versions, flags, run command; bonus: `python/exahype2/postprocessing/plot-scaling.py` |

## Commands
```bash
hpc bench build exahype2 --stack os-gcc14-ompi5-openblas        # head node, needs internet (git clone, pip). Long.
hpc bench run   exahype2 --stack os-gcc14-ompi5-openblas --preset smoke --wait      # the README's verification run
for t in 1 2 4 8 12 16; do hpc bench run exahype2 --stack os-gcc14-ompi5-openblas --preset b1-t$t; done
hpc bench run   exahype2 --stack os-gcc14-ompi5-openblas --preset b1-t32-smt
python3 benchmarks/exahype2/scaling-table.py                    # tables for both exahype2 and exagrype
bash benchmarks/exahype2/render.sh <result dir> <stack>         # patch files -> .vtu/.pvd for ParaView
```
The build (autotools, option A of the README, by default; `EXAHYPE_BUILD=cmake` for option B) keeps one tree, `Peano/`, under `$HPC_WORK/build/exahype2/<stack>/install/`, a Python
venv, and two generated applications under `apps/`: `verify` (default arguments) and `b1`. The generator is run in place, then
`make`. Each application directory keeps `GENERATE-COMMAND.txt` and the generated Makefile. `run.sh` wraps the process in
`/usr/bin/time` (package `time` must be installed) and reports the peak memory as `max_rss_gb` (the "RAM usage per node" column).

## Build matrix
| Axis | Values | How |
|---|---|---|
| Compiler | GCC 14; AOCC 5 / LLVM (C++20 support to be confirmed on the real build) | stack |
| Flags | default `$HPC_OPT_FLAGS -std=c++20 -fopenmp` (`-O3 -march=znver5`); alternatives via `EXAHYPE_CXXFLAGS` | `-Ofast`/`-ffast-math` only with a result comparison |
| Threads | 1..16 physical cores, 32 with SMT (`b1-t32-smt`); `OMP_PLACES` cores/threads, `OMP_PROC_BIND` close/spread | presets, `--arg PLACES=`, `--arg BIND=` |
| Source fixes | `patches/*.patch`, applied with `git apply` to a fresh checkout and recorded in `build-info.txt` | `--force` rebuilds |

## Status: IMPLEMENTED, NEVER BUILT
`gitlab.lrz.de` was not reachable from the authoring environment. The run script, the memory accounting and `validate.sh` were
exercised with a stand-in executable only. To settle on the first real build: (1) the executable name produced by the generator
(`Acoustic.Release` per the README; `build.sh` takes whichever executable the generator and `make` leave); (2) whether the
generator, run in place, needs `PEANO_CMAKE_BUILD_DIR` (exported by `build.sh`); (3) the flags `cmake` needs: record them, they
are part of the submission; (4) time limits in `benchmark.yml` are guesses.
