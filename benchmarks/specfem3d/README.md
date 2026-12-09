# SPECFEM3D_Cartesian (nationals, 10 %: baseline 2 %, visualisation 4 %, heavy run 4 %)

Rules and inputs: `SPECFEM3D_Cartesian/` in <https://github.com/chpc-tech-eval/scc-nationals26>. `orkney/DATA/` here is a copy of that
repository's `orkney/DATA` at commit `82174f8` (2026-12-06). **Compare it with the copy handed out on the day**; run with
`--arg CASE_DIR=/path/to/orkney` to use another copy. The base map (`orkney_map_clean.png`, 2.7 MB) is not copied: take it from the
nationals repository for the visualisation.

| | |
|---|---|
| Version | `v4.1.1` (`git clone --branch v4.1.1 --recurse-submodules`) |
| Needs | Fortran + C compiler, MPI, HDF5 built `--enable-parallel` with the same MPI wrappers. **HDF5 must be <= 1.14.2** (see below) |
| Baseline | all 7700 steps; only `NPROC`, `NPROC_XI`, `NPROC_ETA` may change. Keep `seismograms.h5` and `output_*.txt`. |
| Visualisation | ParaView animation (`.mp4`) of `movie_surface.xmf` over the base map with stations and epicentre; shown live to an organiser. |
| Heavy | `NSTEP 6000`, `DT 0.00275`, movie and shakemap off, `NEX_XI 288`, `NEX_ETA 192`, region lines doubled; minimise **solver** run time. Check that the "Maximum suggested time step" is about 3.6e-3. |
| Never edit | `CMTSOLUTION`, `STATIONS`, `interfaces.dat`, `flat1-5.dat`, any physics parameter. |
| Submit | README (compilers, MPI, HDF5 version, build process, flags, decomposition, exact `mpirun` commands), build scripts, the three binaries, baseline and heavy `seismograms.h5` + `output_*.txt`, the `.mp4`. |

## Commands
```bash
hpc sw build --stack os-gcc14-ompi5-specfem                      # MPI + parallel HDF5 (once)
hpc bench build specfem3d --stack os-gcc14-ompi5-specfem
hpc bench run   specfem3d --stack os-gcc14-ompi5-specfem --preset smoke --wait      # 200 steps, minutes
hpc bench run   specfem3d --stack os-gcc14-ompi5-specfem --preset baseline-48
hpc bench run   specfem3d --stack os-gcc14-ompi5-specfem --preset heavy-48
hpc bench compare specfem3d --preset heavy-48
```
Arguments: `MODE=baseline|heavy`, `NPROC_XI`, `NPROC_ETA`, `CASE_DIR`, `KEEP_DATABASES=1`, `MPI_FLAGS`, `BIND=none`; `NSTEP` and `SMOKE_NEX` for smoke tests only.
`run.sh` copies `DATA`, applies the edits with `sed`, prints the diff against the organisers' files, and `validate.sh` fails the run if
any other parameter differs. The run directory (`~/hpc-work/results/specfem3d/<stack>/<preset>-<id>/`) holds `DATA/`, `OUTPUT_FILES/`
(the files to submit) and `job.sbatch`.

## Decomposition
The mesh is regular (`USE_REGULAR_MESH = .true.`, no doublings), so `NEX_XI` (144, heavy 288) must be a multiple of `2 x NPROC_XI` and
`NEX_ETA` (96, heavy 192) of `2 x NPROC_ETA`. With 48 cores that allows 6x8, 8x6, 4x12, 12x4, 3x16; with 32: 4x8 (shipped), 8x4, 2x16.
Elements per rank should be as square as possible in the horizontal: 144x96 elements over 6x8 gives 24x12 per rank, over 8x6 gives
18x16, which has less halo. Try both:
```bash
hpc bench run specfem3d --stack S --preset baseline-48 --arg NPROC_XI=8 --arg NPROC_ETA=6
```

## Build matrix
| Stack | What it tests |
|---|---|
| `os-gcc14-ompi5-specfem` | baseline: GCC 14 `-O3 -march=znver5`, OpenMPI 5 |
| `os-gcc14-ompi4-specfem` | OpenMPI 4.1.8 |
| `os-gcc14-mpich-specfem` | MPICH 4.2 |
| `os-gcc14-ompi5-specfem-z4` | `-march=znver4` instead of `znver5` (different vector-width preference and tuning) |
| `vendor-aocc5-ompi5-specfem` | AOCC flang; expect configure/compile issues, untested |

SPECFEM uses no BLAS or FFT library, so there is no GCC + AOCL variant: it would be the same binary.

Do not add `-ffast-math`/`-Ofast`: seismograms are compared with a reference. The solver is explicit and memory-bandwidth bound; the
compute nodes have 4 of 12 memory channels populated, so also time 12 ranks per node (copy a preset) before settling on 16.

## Visualisation (manual)
ParaView is not installed by this repository. Simplest route: copy `OUTPUT_FILES/movie_surface.xmf`, `movie_surface.h5` and
`orkney_map_clean.png` to a laptop with a ParaView binary release and follow the organisers' five steps (XDMF Reader, not Xdmf3Reader).
Map extent (EPSG:32735): W 429731, E 528929, S 6982352, N 7082200.

## HDF5 version: use 1.14.2 (the `*-specfem` stacks)
Found while testing, both reproduced:

| HDF5 | What happens with unmodified v4.1.1 |
|---|---|
| 1.14.4, 1.14.5, 1.14.6 (tested: 1.14.6) | `xmeshfem3D` stops while writing `Database.h5`: `H5O__attr_create(): creating attribute with unusual datatype`. `h5_add_attribute_i` in `src/shared/hdf5_manager.F90` copies `H5T_NATIVE_INTEGER` and sets its size to the length of the attribute *name* (13 bytes); HDF5 >= 1.14.4 refuses such types. |
| 1.14.3 | `xgenerate_databases` gets SIGFPE in `H5T__init_native_float_types` during `h5open_f`: SPECFEM's default flags include `-ffpe-trap=invalid,zero,overflow`, and this HDF5 release raises floating-point exceptions on purpose while probing types. |
| **1.14.2** | mesher, database generation and solver run (smoke preset below). |

`build.sh` refuses HDF5 >= 1.14.3, and `benchmark.yml` only allows the `*-specfem` stacks (parallel HDF5 1.14.2 built with the same
MPI wrappers, as the organisers require). Nothing in SPECFEM is patched. If the organisers accept a source fix, removing the
`h5tset_size_f` call would allow current HDF5; ask before doing that.
State "HDF5 1.14.2, built with `--enable-parallel --enable-fortran` using the stack's `mpicc`/`mpifort`" in the submission README.

## Status
- **Compiled:** all three binaries in the authoring container (GCC 13, Open MPI 4.1.6, parallel HDF5 1.14.2 from the recipe).
- **Validated (smoke only):** the `smoke` preset there: 2 x 2 ranks, mesh coarsened to 48 x 32 elements, 200 steps. Mesher,
  database generation and solver completed, `seismograms.h5` was written, `validate.sh` and the link check passed. The real mesh
  (144 x 96) could not run there: database generation needs about 3 GB per rank at 4 ranks and the container has 15 GB.
- **Never run:** the full 7700-step baseline, the heavy configuration (`MODE=heavy` edits are checked by `validate.sh` but no heavy
  mesh has been built), any multi-node run, GCC 14, AOCC/flang, the cluster.
- The visualisation (ParaView, base map, MP4) is manual; nothing here automates it.
