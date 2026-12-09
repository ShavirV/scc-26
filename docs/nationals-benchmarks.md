# Nationals benchmarks: inventory, requirements, build matrix, status

Source of truth: <https://github.com/chpc-tech-eval/scc-nationals26>, read at commit `82174f8` on **2026-12-06**. The organisers
are still editing it ("released soon", "coming soon", "to be decided" appear in several places): re-read each challenge README on the
morning it is run. Every benchmark directory under `benchmarks/` has a README with the rules, commands, tuning levers and its own
status; this page is the overview.

Timetable (from the repository): hardware collection Sun 6 Dec 19:00. Due: HPL, HPCG, IO500 Mon 17:50 - SPECFEM3D, ECsim-X Tue -
WRF, llama.cpp, MATLAB Wed - ExaHyPE 2 Thu 12:00.

## 1. Inventory

| # | Challenge (weight) | Directory | What is run | Nodes |
|---|---|---|---|---|
| 1 | HPL (7 %) | `benchmarks/hpl` | HPL 2.3, one open-source and one AMD build | 3 (48 cores); also 1 and 2 node presets |
| 2 | HPCG (7 %) | `benchmarks/hpcg` | HPCG 3.1, >= 1800 s, open and AMD build | 3 |
| 3 | IO500 (6 %) | `benchmarks/io500` | `io500-isc26_v2` through its `io500.sh`, organisers' ini | >= 2 (rule) |
| 4 | SPECFEM3D (10 %) | `benchmarks/specfem3d` | v4.1.1 Orkney: baseline 7700 steps, visualisation, heavy 6000 steps | 2 or 3 |
| 5 | ECsim-X (10 %) | `benchmarks/ecsim` | branch `CPU`: `two_stream`, `DoubleGEM`, a third case to come; scaling tables | 1 to 3 |
| 6 | WRF (10 %) | `benchmarks/wrf-conus12km`, `benchmarks/wrf-supercell` | v4.7.1: build check, CONUS 12 km, scaled supercell, two figures, write-up | 3 |
| 7 | llama.cpp (10 %) | `benchmarks/llamacpp` | v0.6.0: `llama-bench`, `llama-batched-bench` (1 node), `llama-server` (cluster) | 1 / 3 |
| 8 | MATLAB (10 %) | `benchmarks/matlab` | R2026a + Parallel Computing Toolbox; **workload not published** | unknown |
| 9 | ExaHyPE 2 (10 %) | `benchmarks/exahype2` | Peano @ `6010303`: B1 2-D OpenMP (1 node), B2 3-D MPI+OpenMP (3 nodes), two MP4s | 1 / 3 |

The weights listed in the repository add up to 80 %; it does not say what the remaining 20 % is.
Already in the repository before this work and unchanged: `blas-dgemm`, `mem-triad`, `mpi-pingpong` (stack and network validation).

## 2. Requirements matrix

| Benchmark | Dependencies | Compiler | Libraries | Build system | Execution requirements |
|---|---|---|---|---|---|
| HPL 2.3 | MPI, BLAS | C | OpenBLAS / BLIS (open); AOCL-BLIS (vendor) | generated `Make.<arch>` | `HPL.dat`; residual `PASSED`; N sized to the smallest node's memory x nodes |
| HPCG 3.1 | MPI (OpenMP optional) | C++ | none | generated `setup/Make.<arch>` | `hpcg.dat`; `VALID`; >= 1800 s |
| IO500 isc26_v2 | MPI; `prepare.sh` clones IOR + pfind (internet at build) | C | none | upstream `prepare.sh` | shared persistent POSIX file system on our disks, >= 2 nodes, only `EDIT ME` fields |
| SPECFEM3D 4.1.1 | MPI, **parallel HDF5 <= 1.14.2** (see section 5) | Fortran 2008 + C | HDF5 (Fortran interface) | autoconf `configure` + make | `NPROC = NPROC_XI x NPROC_ETA`; 7700 / 6000 steps; ParaView for the MP4 |
| ECsim-X (CPU) | MPI >= 4, HDF5 >= 1.10.6 (parallel), H5hut >= 2.0, PETSc >= 3.20.1, BLAS/LAPACK | C++ (C) | PETSc, H5hut, HDF5, OpenBLAS or AOCL | CMake | only `XLEN/YLEN/ZLEN` and the rank count change; grid divisible by the layout |
| WRF 4.7.1 | MPI, NetCDF-C + NetCDF-Fortran with NetCDF-4 (HDF5), `csh`, `m4`, `perl` | Fortran + C | NetCDF, HDF5, zlib | WRF `configure` (csh/perl) + `compile` | CONUS input (3 GB, download); `ideal.exe` serial on a 128 GB node; Python (`netCDF4 numpy scipy matplotlib`) for checks and figures |
| llama.cpp 0.6.0 | CMake, C/C++17, OpenMP; BLAS optional | C, C++ | none required | CMake | three GGUF files (12 GB, checksums given); one node for tests 1-2; one URL for test 3 |
| MATLAB R2026a | `mpm`, OS packages of `matlab-deps/r2026a/ubi9`, licence activation per node, `xauth` + X11 forwarding | none | MATLAB's own | none | local install on every node; `matlab -nodisplay -batch` |
| ExaHyPE 2 | MPI >= 3, Python >= 3.9 + `requirements.txt` + `vtk`, autotools or CMake >= 3.20 | C++20 (GCC >= 14) | none | autotools (`configure`), generated application Makefile | B1 one process; B2 one rank per node (+ study); ParaView for the MP4s |

Already supported by the repository before this work: compilers (GCC 14, LLVM, AOCC), MPI (Open MPI 5, MPICH 4), BLAS/LAPACK
(OpenBLAS, distribution OpenBLAS, BLIS, AOCL), FFTW, Lmod modules, the benchmark framework, Slurm.
Added for the nationals: recipes `hdf5`, `netcdf-c`, `netcdf-fortran`, `petsc`, `h5hut`; Open MPI 4.1.8; the `*-apps` and
`*-specfem` stacks; capabilities `petsc`, `h5hut`; OS packages `tcsh perl time git wget unzip bzip2 xorg-x11-xauth`; `X11Forwarding`.
FFT libraries (FFTW, AOCL-FFTW) are in the stacks but **no nationals application uses an external FFT**; oneMKL is not packaged
(AMD CPUs, no application needs it; MATLAB ships its own).

## 3. Stacks

| Stack | Compiler | MPI | Math libraries | I/O and solver libraries | Class |
|---|---|---|---|---|---|
| `os-gcc14-ompi5-openblas`, `-blis`, `os-gcc14-mpich-openblas`, `os-gcc14-openblas`, `os-gcc14-sysopenblas`, `os-llvm-sysopenblas` | GCC 14 / LLVM | Open MPI 5 / MPICH 4 / none | OpenBLAS (source or distribution), BLIS, FFTW | - | open |
| `vendor-gcc14-ompi5-aocl`, `vendor-aocc5-ompi5-aocl` | GCC 14 / AOCC 5 | Open MPI 5 | AOCL | - | vendor |
| `os-gcc14-ompi5-apps` | GCC 14 (`znver5`) | Open MPI 5.0.6 | OpenBLAS, FFTW | HDF5 1.14.6 (parallel), NetCDF-C 4.9.3, NetCDF-Fortran 4.6.2, PETSc 3.22.2, H5hut 2.0.0rc7 | open |
| `os-gcc14-ompi5-apps-z4` | GCC 14 (`znver4`) | Open MPI 5.0.6 | same | same | open |
| `os-gcc14-ompi4-apps` | GCC 14 | Open MPI 4.1.8 (the organisers' WRF version) | same | same | open |
| `os-gcc14-mpich-apps` | GCC 14 | MPICH 4.2.3 | same | same | open |
| `vendor-gcc14-ompi5-aocl-apps` | GCC 14 | Open MPI 5.0.6 | AOCL (PETSc on AOCL-BLIS) | same | vendor |
| `vendor-aocc5-ompi5-aocl-apps` | AOCC 5 (clang/flang) | Open MPI 5.0.6 | AOCL | same | vendor |
| `os-gcc14-ompi5-specfem`, `-specfem-z4`, `os-gcc14-ompi4-specfem`, `os-gcc14-mpich-specfem`, `vendor-aocc5-ompi5-specfem` | GCC 14 / AOCC 5 | Open MPI 5, 4.1.8, MPICH | - | HDF5 **1.14.2** (parallel) | open / vendor |

`hpc bench stacks <benchmark>` lists what a benchmark can use; `allow`/`deny` in each `benchmark.yml` keep duplicates out (HPCG is
not rebuilt for stacks that differ only in BLAS; WRF only sees stacks with NetCDF; SPECFEM3D only the `*-specfem` ones).

## 4. Build matrix per benchmark (what is worth comparing)

The framework builds each benchmark once per selected stack; "variants" below are extra builds inside one stack, switched by an
environment variable at build time or an argument at run time. Nothing here is a full Cartesian product.

| Benchmark | Compilers | MPI | Math library | Variants / run-time axes | Not worth testing, and why |
|---|---|---|---|---|---|
| HPL | GCC 14, AOCC 5 | Open MPI 5, MPICH | OpenBLAS, BLIS, AOCL-BLIS, distribution OpenBLAS | `N`, `NB`, `PxQ`, ranks x threads (48x1, 6x8, 3x16), 2 vs 3 nodes | LLVM (BLAS dominates); FFT; the head has half the memory of the others, so 2-node runs may win |
| HPCG | GCC 14, LLVM, AOCC 5 | Open MPI 5, MPICH | none | `xhpcg-mpi` vs `xhpcg-omp`, local grid, ranks x threads | any BLAS variation (unused) |
| IO500 | GCC 14 | Open MPI 5, MPICH | none | rank count; **storage layout** (the real lever) | compilers and flags (the disks are the bottleneck) |
| SPECFEM3D | GCC 14, AOCC 5 (flang) | Open MPI 5, 4.1.8, MPICH | none | `znver5` vs `znver4`; decomposition 4x8, 6x8, 4x4, 8x6 | BLAS/FFT (unused); OpenMP (not enabled in this configuration) |
| ECsim-X | GCC 14, AOCC 5 | Open MPI 5, 4.1.8, MPICH | PETSc on OpenBLAS vs AOCL-BLIS | rank layout `XLEN x YLEN x ZLEN`; `znver5` vs `znver4` | FFT (unused); threaded BLAS (one rank per core) |
| WRF (both) | GCC 14 (gfortran), AOCC 5 (flang) | Open MPI 5, 4.1.8, MPICH | none | `dmpar` vs `dm+sm`; WRF `-O2` + `-march` vs stack `-O3`; `nproc_x x nproc_y`; `numtiles`; I/O quilting | BLAS/FFT (unused by these physics options) |
| llama.cpp | GCC 14, LLVM, AOCC 5 | none | built-in kernels vs OpenBLAS vs AOCL-BLIS (`bin-blas`) | `GGML_NATIVE`, LTO, threads, SMT, `-fa`, KV-cache types, batch sizes, quantisation; servers per node x slots | MPI variation (unused) |
| ExaHyPE 2 | GCC 14 (AOCC/LLVM if C++20 build works) | Open MPI 5, MPICH (B2) | none | threads 1..16 (+32 SMT), ranks x threads for B2, `OMP_PLACES`/`OMP_PROC_BIND`, optimisation flags | BLAS/FFT (unused) |
| MATLAB | - | - | MATLAB's own | pool type and size, threads per worker | everything else |

AMD-specific notes: no Intel-only flags or MKL switches are used anywhere. `-march=znver5` needs GCC >= 14 / AOCC 5 (the profiles
handle it); `znver4` stacks exist because 256-bit-preferring code is sometimes faster for memory-bound loops; AOCC/AOCL are
candidates to be measured, not assumed winners. `-ffast-math`/`-Ofast` is not in any profile; use it only for a benchmark whose
validation then still passes, and record that.

## 5. Problems found while integrating (all reproduced in a container, not on the cluster)

1. **SPECFEM3D v4.1.1 does not run with current HDF5.**
   - HDF5 >= 1.14.4: `xmeshfem3D` stops with `creating attribute with unusual datatype` (v4.1.1 sets a 13-byte size on an integer
     attribute type in `src/shared/hdf5_manager.F90`; newer HDF5 rejects it).
   - HDF5 1.14.3: `xgenerate_databases` dies with SIGFPE inside `H5T__init_native_float_types` (SPECFEM compiles with
     `-ffpe-trap=invalid,zero,overflow`; 1.14.3 raises floating-point exceptions on purpose while probing types).
   - Hence the `*-specfem` stacks with HDF5 1.14.2 and the version guard in `benchmarks/specfem3d/build.sh`. No source is patched.
2. **WRF instructions**, deliberately broken by the organisers: library order (NetCDF-Fortran before NetCDF-C), the source archive
   without submodules, directory names. And their `compare.py` crashes, `vizqss.py` is a copy of `compare.py`. Details:
   `benchmarks/wrf-conus12km/README.md`.
3. **IO500 vs the NFS export:** the head exports `/home` with `async`, the rules demand that data reaches persistent storage.
   Options are in `benchmarks/io500/README.md`. Team decision; nothing was changed in the `nfs` role.
4. **Head node memory:** 64 GB against 128 GB on the compute nodes. HPL sizes N by the smallest node; WRF's serial `ideal.exe`
   and anything memory-heavy should start on a compute node (presets use the `workers` partition where it matters).

## 6. Status (be precise when reporting)

Levels: **I** implemented (scripts written, manifest valid, lint clean) - **C** compiled by the framework in the authoring container
(Ubuntu 24.04, GCC 13, Open MPI 4.1.6, 4 cores) - **T** a run passed the benchmark's validation there (tiny smoke sizes) -
**P** performance-validated on the cluster.

| Benchmark | I | C | T | P | What exactly ran / what did not |
|---|:-:|:-:|:-:|:-:|---|
| HPL | yes | yes | yes | no | built from the ICL GitHub tree of HPL 2.3 (netlib unreachable) with distribution OpenBLAS; 4-rank smoke run (N = 8000) `PASSED`. Memory-based N and multi-node launch never run. |
| HPCG | yes | yes | yes | no | built from the GitHub tag (same 3.1 source), 4-rank smoke run `VALID`, link check passed. |
| IO500 | yes | yes | partly | no | `prepare.sh` build; run reached ior-easy-write and mdtest-easy-write, then the sandbox disk was full. No score yet. |
| SPECFEM3D | yes | yes | yes (coarse smoke) | no | on HDF5 1.14.2: 4 ranks, mesh coarsened to 48 x 32, 200 steps; mesher + databases + solver completed, validation and link check passed. The real mesh did not fit the container's memory. Heavy mode never built. |
| ECsim-X | yes | no | no | no | PETSc and H5hut hosts unreachable: recipes `petsc`, `h5hut` and the benchmark are unbuilt. |
| WRF supercell (build check) | yes | yes | yes (build check) | no | `dmpar` `em_quarter_ss` from the release tarball on the recipe-built NetCDF; stock case, 4 ranks: `SUCCESS COMPLETE WRF`, validation passed, figure produced. The scaled 657 x 657 case, `dm+sm` and flang never ran. |
| WRF CONUS 12 km | yes | no | no | no | same build helper as the supercell, but `em_real` itself was not compiled; data host unreachable, case never staged. |
| llama.cpp | yes | yes | smoke only | no | default and OpenBLAS builds; tools start and report `0.6.0 (d812350)`. No model available: no inference has run. Balancer + client tested against stub servers. |
| ExaHyPE 2 | yes | no | no | no | `gitlab.lrz.de` unreachable: never built. Several unknowns listed in its README. |
| MATLAB | yes | n/a | no | no | no MATLAB available. Challenge not published. |

Library recipes: `hdf5` 1.14.6 and 1.14.2, `netcdf-c` 4.9.3, `netcdf-fortran` 4.6.2 built in the container (NetCDF from the git
tags, because the release host was unreachable); `petsc`, `h5hut`, Open MPI 4.1.8 never built. **Nothing has run on Rocky 9, on
GCC 14, on AOCC, on Zen 5, under Slurm with these scripts, or on more than one node.**

## 7. Outstanding work, in the order it should be done on the cluster

1. `hpc sw build --stack os-gcc14-ompi5-apps --trust-first-use` on the head node; pin the printed sha256 values of `petsc`,
   `h5hut`, `netcdf-c`, `netcdf-fortran`, `openmpi` 4.1.8, HPL and HPCG in the recipes/manifests. Expect to fix `petsc`/`h5hut`.
2. `hpc bench build <b> --stack <s>` and the `smoke`/`check` preset of every benchmark; fix what the first real build shows
   (ExaHyPE 2 first: it has the most unknowns and the latest deadline is no reason to find them late).
3. Check the MPI launch line once per MPI (`--arg REPORT_BINDINGS=1`): ranks land on distinct physical cores, on all nodes.
   The mesh network has its own open point: see "Review notes" in `docs/assumptions-and-open-questions.md` (Open MPI `btl_tcp_if_include` over three /30 links).
4. Download inputs on the head: `benchmarks/llamacpp/fetch-models.sh`, `benchmarks/wrf-conus12km/prepare-input.sh`.
5. Install and activate MATLAB on every node (`benchmarks/matlab/install.sh`, then the interactive activation).
6. Decide the IO500 storage layout before anything else is put on the disks.
7. Only then tune: `hpc bench experiment <b> --preset <p> --repeat 3`, `hpc bench compare <b>`.
8. Vendor builds (AOCC/AOCL archives must be in `$HPC_ROOT/cache/vendor`): HPL and HPCG need one each; for the applications they
   are optional comparisons. flang builds of HDF5/NetCDF-Fortran/WRF/SPECFEM are the most likely to need work.

## 8. Ambiguities and questions for the organisers

| Topic | Question |
|---|---|
| OS | The brief for this work says Rocky 9.5, this repository pins 9.9 (`base_expected_os_version`). Confirm which image is installed. |
| HPL/HPCG "AMD equivalent" | Is GCC + AOCL a vendor build, or must the compiler be AOCC? (`vendor-gcc14-ompi5-aocl` vs `vendor-aocc5-ompi5-aocl`.) |
| IO500 | Is an `async` NFS export acceptable? May the head node's own disks hold the file system while it also runs ranks? |
| SPECFEM3D | Is a one-line source fix allowed (it would permit current HDF5), or must v4.1.1 stay untouched? We assume untouched. |
| ECsim-X | No version is given for branch `CPU` (we pin the head of 2026-12-06). Case 3 is not released. |
| WRF | Reference file for benchmark 2; the "reasonable" standard-deviation range; how speed is marked ("to be decided"). |
| llama.cpp | Scope of the banned `-W` flag; whether the head may serve in test 3; whether the PPL baseline is supplied. |
| MATLAB | The whole challenge. Single node or cluster (MATLAB Parallel Server is not in the product list)? |
| ExaHyPE 2 | Executable name (`acoustic_release` vs `Acoustic.Release`); whether >1 rank per node counts for B2's table. |
| Compilers | The organisers test with GCC 15.2; this repository provides GCC 14 (`gcc-toolset-14`). Nothing requires 15.2. |
