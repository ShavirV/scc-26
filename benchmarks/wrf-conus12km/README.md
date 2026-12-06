# WRF benchmark 1: CONUS 12 km (nationals, 3 % + 1 % visualisation + 2 % documentation shared with benchmark 2)

Rules: `WRF/WRF.md` in <https://github.com/chpc-tech-eval/scc-nationals26> (read 2026-12-06).

| | |
|---|---|
| Version | WRF **v4.7.1** (not master, not 4.8.0), `em_real`, `dmpar` or `dm+sm` |
| Case | NCAR `v4.4_bench_conus12km`: 425 x 300, 72 s steps, 12 h = 600 steps; input provided (about 3 GB) |
| May change | compiler flags, MPI/OpenMP settings, decomposition, tiling, pinning, I/O settings, build configuration |
| May NOT change | grid, time step, simulated period, physics options |
| Result | total wall time and mean s/step (`grep 'Timing for main' rsl.out.0000 \| tail -n +2 \| awk ...`) |
| Correctness | `diffwrf.py wrfout_d01_2019-11-27_00:00:00.gnu wrfout_d01_2019-11-27_00:00:00`: averages about 0, standard deviations no larger than the case README's table. **A run that fails earns nothing.** |
| Submit | `configure.wrf`, `compile.log`, versions; `namelist.input`, exact `mpirun` command, `rsl.out.0000`, wall time, `diffwrf.py` output, `conus12km.png` + script; write-up incl. what was broken in the instructions |

## Commands
```bash
bash benchmarks/wrf-conus12km/prepare-input.sh          # head node, once: case data + Python venv (netCDF4, numpy, scipy, matplotlib)
hpc bench build wrf-conus12km --stack os-gcc14-ompi5-apps                      # ~25-40 min
WRF_VARIANTS="dmpar dm+sm" hpc bench build wrf-conus12km --stack os-gcc14-ompi5-apps --force   # both parallel variants
hpc bench run   wrf-conus12km --stack os-gcc14-ompi5-apps --preset smoke --wait
hpc bench run   wrf-conus12km --stack os-gcc14-ompi5-apps --preset cluster-48
hpc bench run   wrf-conus12km --stack os-gcc14-ompi5-apps --preset cluster-48 --arg NPROC_X=6 --arg NPROC_Y=8
hpc bench experiment wrf-conus12km --preset cluster-48 --stacks '*-apps*' --repeat 2
```
Run arguments: top of `run.sh`. Build switches (`WRF_VARIANTS`, `WRF_OPT`, `WRF_FCOPTIM`): top of `../_shared/wrf-build.sh`.
Each run directory keeps what must be submitted: `namelist.input`, `mpirun-command.txt`, `rsl.out.0000`, `diffwrf.txt`,
`conus12km.png`; `configure.wrf` and `compile.log` are in `$HPC_WORK/build/wrf-conus12km/<stack>/install/<variant>/`.

## What was broken in the organisers' instructions (found so far)
1. **Library order.** They list "HDF5, NetCDF-Fortran, NetCDF-C". NetCDF-Fortran needs NetCDF-C first. (Stack `libs:` order here:
   `hdf5`, `netcdf-c`, `netcdf-fortran`.)
2. **Source tarball.** `archive/refs/tags/v4.7.1.tar.gz` is GitHub's auto-generated archive and contains no submodules
   (`phys/noahmp` is empty), so the build fails. The release asset `releases/download/v4.7.1/v4.7.1.tar.gz` is complete; it is the
   one pinned (sha256) in `benchmark.yml`.
3. **Directory names.** The archive unpacks to `WRF-4.7.1` (the release asset to `WRFV4.7.1`), yet section 4 says `cp -r WRF WRF-ideal`.
4. `$NETCDF` must be ONE prefix containing both NetCDF libraries. Our `netcdf-fortran` recipe links the C library into its prefix.
5. Helper scripts: `scripts/compare.py` stops with a format error (header has 5 columns, 4 titles) and `scripts/vizqss.py` is a
   copy of `compare.py`. See `../wrf-supercell/`.

Record anything else found during the first real build in this list: it is part of the 2 % documentation mark.

## Build matrix
| Axis | Values | How |
|---|---|---|
| Compiler | GCC 14 (`os-gcc14-*-apps`); AOCC 5 flang (`vendor-aocc5-ompi5-aocl-apps`, WRF's "AMD (flang/clang)" entry) | stack |
| MPI | Open MPI 5, Open MPI 4.1.8 (the organisers' tested version), MPICH 4 | `os-gcc14-ompi5-apps`, `-ompi4-apps`, `-mpich-apps` |
| CPU target | `znver5` (the EPYC 9135) vs `znver4` (`os-gcc14-ompi5-apps-z4`: 256-bit-preferring code can be faster for memory-bound loops) | stack profile |
| Parallel model | `dmpar` 48 x 1; `dm+sm` 24 x 2, 6 x 8 | `WRF_VARIANTS`, presets `hybrid-*` |
| Optimisation | WRF's own `-O2 -ftree-vectorize -funroll-loops` + `-march` (default) vs the stack's `-O3` (`WRF_OPT=stack`) | each needs `diffwrf.py` to pass |
| Layout | WRF's automatic choice vs `NPROC_X x NPROC_Y` (8x6, 6x8, 4x12, 12x4), `NUMTILES` | `--arg` |
| I/O | history written by rank 0 (default) vs quilting (`--arg IO_QUILT=1,2`) | changes I/O only, allowed |

No BLAS/FFT library is used by this configuration, so AOCL vs OpenBLAS is irrelevant for WRF.

## Status
- **Build helper tested** in the authoring container through `wrf-supercell` (same `wrf_build`, case `em_quarter_ss`): GCC 13,
  Open MPI 4.1.6, HDF5 1.14.6, NetCDF-C 4.9.3, NetCDF-Fortran 4.6.2 from this repository's recipes; the build check passed there.
  The `em_real` case itself was **not compiled** (a second 40-minute build), so `real.exe`/`ndown.exe`/`tc.exe` are unconfirmed.
- **Never run:** the CONUS case (data host unreachable there). `prepare-input.sh`, the staging in `run.sh` and the `diffwrf.py`
  step have never executed; the file names inside the NCAR tarball are taken from the organisers' text.
- Nothing has run on the cluster.
