# ExaHyPE 2: Benchmark 2, ExaGRyPE CCZ4 gauge wave on the two compute nodes

Rules: `ExaHyPe 2/README.md` in <https://github.com/chpc-tech-eval/scc-nationals26> (re-read 2026-12-07).
FD4 finite-difference CCZ4 solver, Runge-Kutta 1, enclave tasking, 59 unknowns per volume, periodic 3-D gauge wave. Two nodes
with 16 cores each: **find the MPI x OpenMP decomposition that uses both nodes best**, total core budget fixed at 32.

| | |
|---|---|
| Source | the same Peano commit as Benchmark 1, in a separate checkout (`Peano-Multinode`) |
| Core libraries | `cmake -DENABLE_EXAHYPE=ON -DENABLE_BLOCKSTRUCTURED=ON -DENABLE_LOADBALANCING=ON -DWITH_MULTITHREADING=omp -DWITH_MPI=ON -DCMAKE_BUILD_TYPE=Release` |
| Generate | in `applications/exahype2/ccz4`: `python3 ccz4.py -s gauge -impl fd4-rk1-dsl-enclave -maxh 0.05 -plt 0.1 -exn benchmark2 -m release` -> `peano4_benchmark2` (needs `PEANO_CMAKE_BUILD_DIR`, `PYTHONPATH=python:src`) |
| Run | `mpirun -np <ranks> ./peano4_benchmark2`, `OMP_NUM_THREADS` = threads per rank. Default end time 1.0 (about ten minutes or more); the movie needs `-et 3.0` (our `b2viz`) |
| Valid | the log ends with `terminated successfully` |
| Submit | best log; table with at least 5 decompositions (MPI ranks, ranks per node, threads per rank, RAM per node, run time); MP4; toolchain; **say whether the build was fixed by the team or with the organisers' patch**; bonus: scaling plot |

## The build does not work out of the box
At this commit `fd4-rk1-dsl-enclave` does not compile on CPU-only builds (upstream bugs in `ccz4.py`, `rkfd/fd4/kernels.py`,
`SeparateSweeps.py` and others: generator errors, missing or wrongly referenced symbols, duplicated declarations, GPU-only
code in CPU builds). The organisers release `exagrype-build-fixes.patch` on the last day. Workflow with this benchmark:
```bash
hpc bench build exagrype --stack os-gcc14-ompi5-openblas        # fails: read $HPC_WORK/build/exagrype/<stack>/build.log
cd $HPC_WORK/build/exagrype/os-gcc14-ompi5-openblas/install/Peano-Multinode      # edit, re-run the generator by hand:
export PEANO_CMAKE_BUILD_DIR=$PWD/build PYTHONPATH=$PWD/python:$PWD/src
cd applications/exahype2/ccz4 && ../../../../venv/bin/python ccz4.py -s gauge -impl fd4-rk1-dsl-enclave -maxh 0.05 -plt 0.1 -exn benchmark2 -m release
git -C $HPC_WORK/build/exagrype/os-gcc14-ompi5-openblas/install/Peano-Multinode diff > benchmarks/exagrype/patches/0001-team-fixes.patch
hpc bench build exagrype --stack os-gcc14-ompi5-openblas --force   # fresh checkout + every patches/*.patch + build
```
Commit the patch file: it is the proof that the team fixed the build itself. The organisers' patch (when released) goes into
`patches/` as it is (name it so it sorts first, for example `0000-exagrype-build-fixes.patch`); applied patches are listed in
`build-info.txt`.

## Running
```bash
hpc bench run exagrype --stack os-gcc14-ompi5-openblas --preset smoke --wait     # 3 minutes on one node: proves time stepping
for p in e-2x1x16 e-4x2x8 e-8x4x4 e-16x8x2 e-32x16x1; do hpc bench run exagrype --stack os-gcc14-ompi5-openblas --preset $p; done
hpc bench run exagrype --stack os-gcc14-ompi5-openblas --preset e-2x1x32-smt     # both hardware threads
hpc bench run exagrype --stack os-gcc14-ompi5-openblas --preset viz --wait       # end time 3.0, for the movie
python3 benchmarks/exahype2/scaling-table.py                                      # the submission tables
bash benchmarks/exagrype/render.sh <viz result dir> <stack>                       # .vtu/.pvd for ParaView
```
Presets run on the `workers` partition (the two compute nodes, 128 GB each). While a job runs, `ssh compute1 top` shows how many
cores are really busy (the README asks for this analysis). Ranks/threads: `e-<ranks>x<ranks per node>x<threads>`.

## Status: IMPLEMENTED, NEVER BUILT
`gitlab.lrz.de` was not reachable from the authoring environment, so nothing here has compiled Peano. The run script, memory
accounting and validation were exercised with a stand-in executable (1 rank). Unknowns: where the generated executable is left
(`peano4_benchmark2` per the README), whether the generator needs a compiler wrapper for MPI, how the 3.0 end-time build
interacts with `-plt`, and time limits in `benchmark.yml` (guesses).
