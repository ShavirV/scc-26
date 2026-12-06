# ECsim-X (nationals, 10 %: case 1 2 %, case 2 3 %, case 3 3 %, toolchain documentation 2 %)

Rules: `ECsim/README.md` in <https://github.com/chpc-tech-eval/scc-nationals26> (read 2026-12-06).

| | |
|---|---|
| Source | <https://github.com/implicitPICcommunity/ECsim-X>, branch `CPU`, **no version given**. `build.sh` pins commit `8e9f629` (head on 2026-12-06); override with `ECSIM_REF=<commit> hpc bench build ecsim ...`. |
| Needs | C/C++ compiler, MPI >= 4.0, HDF5 >= 1.10.6, H5hut >= 2.0.0, PETSc >= 3.20.1, CMake; OpenBLAS (or another BLAS/LAPACK) for PETSc |
| Organisers' proven combination | GCC 15.2. We build with GCC 14 (`gcc-toolset-14`); nothing in the rules requires 15.2. |
| Cases | 1 `two_stream.inp`, 2 `DoubleGEM.inp`, 3 "coming soon" |
| May change | only `XLEN`, `YLEN`, `ZLEN` and `mpirun -np`; the grid must divide evenly across the ranks. Same timing method for every run. |
| Submit | ONE `.md` file: versions of everything (extra points for dependency configure flags), the results table per case, plus the output files of the final runs of all 3 cases. Keep all logs. |

## Commands
```bash
hpc sw build --stack os-gcc14-ompi5-apps                      # MPI, OpenBLAS, HDF5, PETSc, H5hut (once; PETSc takes a while)
hpc bench build ecsim --stack os-gcc14-ompi5-apps
for p in np1 np2 np4 np8 np16 np32; do hpc bench run ecsim --stack os-gcc14-ompi5-apps --preset $p --wait; done
hpc bench run ecsim --stack os-gcc14-ompi5-apps --preset np32 --arg CASE=DoubleGEM --arg XLEN=8 --arg YLEN=4
python3 benchmarks/ecsim/scaling-table.py two_stream          # the organisers' table, filled in from the recorded runs
```
Arguments: `CASE`, `XLEN`, `YLEN`, `ZLEN`, `MPI_FLAGS`, `BIND=none`. Timing method (state it in the submission): wall-clock time of the
`mpirun` command, measured by `run.sh` (`ECSIM_S=` in `stdout.txt`). Bindings are printed (`--report-bindings`) into `stderr.txt`.
Dependency configure flags for the submission are in `~/hpc-work/build/ecsim/<stack>/install/build-info.txt`.

## Rank counts that are possible
| Case | Grid (nxc x nyc x nzc) | Shipped layout | Usable rank counts |
|---|---|---|---|
| `two_stream` | 128 x 1 x 1 | 1 x 1 x 1 | 1, 2, 4, 8, 16, 32, 64 (X only) |
| `DoubleGEM` | 256 x 128 x 1 | 8 x 1 x 1 | powers of two; e.g. 32 = 8x4, 16x2, 32x1, 4x8 |

48 ranks (all cores) divides neither grid. The largest clean run is 32 ranks on the two compute nodes (`np32`, partition `workers`),
or 64 ranks with SMT (not provided as a preset; copy `np32` with `ntasks_per_node: 32` and drop `--hint=nomultithread`). Test case 3 may
differ: `np48` is there for it.

## Build matrix
| Stack | PETSc BLAS | What it tests |
|---|---|---|
| `os-gcc14-ompi5-apps` | OpenBLAS 0.3.28 (source) | baseline |
| `os-gcc14-mpich-apps` | OpenBLAS | MPI implementation |
| `os-gcc14-ompi4-apps` | OpenBLAS | OpenMPI 4.1 |
| `vendor-gcc14-ompi5-aocl-apps` | AOCL (BLIS + libFLAME) | "which BLAS for PETSc" (one of the organisers' questions) |
| `os-gcc14-ompi5-apps-z4` | OpenBLAS | compiler flags for PETSc and ECsim-X |

The organisers ask where the time goes (particles, PETSc solve, communication, output). ECsim-X has a `-DPROFILING=ON` cmake option
that prints stage times; it is not switched on in `build.sh`: add it there for an analysis build, never for the timed runs.

## Open points
- `validate.sh` cannot compare against the reference output (not published); it checks completion, output files and that only the
  layout changed. "Results must match the reference output" is checked by the organisers.
- Status: **never built**. PETSc and H5hut sources were unreachable from the authoring machine, so the `petsc` and `h5hut` recipes and
  this build are untested. The H5hut recipe uses release candidate 2.0.0rc7 (upstream has no final 2.0.0 tag); `autogen.sh` needs
  autoconf/automake/libtool, which `roles/hpc_software` installs.
