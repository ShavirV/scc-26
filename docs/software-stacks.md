# Software stacks and packages

## Recipe: `software/packages/<name>/package.yml`

```yaml
name: openblas
kind: library                 # compiler | mpi | library | tool
provides: [blas, lapack]      # capabilities (c cxx fortran openmp mpi blas lapack fft hdf5 netcdf ...)
requires: {compiler: true, mpi: false}      # mpi: true | false | optional (use the stack's MPI if it has one)
compilers: [gcc, aocc]        # optional: restrict supported compilers
tuned: false                  # true (default): profile is part of the variant; false: install ignores the profile
versions:
  "0.3.28":
    url: https://...tar.gz    # or vendor_file: <archive in $HPC_ROOT/cache/vendor>, or system_prefix: /opt/rh/...
    sha256: <64 hex>          # empty = unpinned (build refused without --trust-first-use)
options:                      # recipe-specific switches; non-default values become part of the variant
  threading: {default: openmp, values: [openmp, pthreads]}
env:                          # rendered into env.json + the Lmod modulefile; {prefix} is substituted
  setenv: {HPC_BLAS_LIBS: "-L{prefix}/lib -Wl,-rpath,{prefix}/lib -lopenblas"}
  prepend_path: {LD_LIBRARY_PATH: "{prefix}/lib"}
```

`build.sh` receives: `HPC_PREFIX`, `HPC_SRC_DIR` (extracted source), `HPC_BUILD_DIR` (scratch), `HPC_JOBS`,
`HPC_VERSION`, `HPC_OPT_<OPTION>`, `HPC_OPT_FLAGS` (profile flags), `HPC_COMPILER_FAMILY`, `HPC_DEP_<PKG>_ROOT`, and
the environment of the already-built stack components (`CC`, `MPICC`, ...). It must install into `$HPC_PREFIX`.
Recipes run with `bash -e -o pipefail`; logs go to `$HPC_ROOT/sw/.logs/`.

Recipes shipped: `gcc` (gcc-toolset-14 from the OS), `openmpi`, `mpich`, `openblas`, `blis`, `fftw`, and the
vendor-staged **unverified** `aocc` and `aocl` (see below). To add one, copy the closest recipe. Planned gaps, needed by
nationals benchmarks: parallel `hdf5` (SPECFEM3D), `netcdf-c`/`netcdf-fortran` (WRF). Intel oneMKL is not packaged: add a
`mkl` vendor recipe if a benchmark justifies testing it (it runs on AMD; compare, do not assume).

### Vendor archives (AOCC, AOCL)
AOCC and AOCL are **free** (no purchase, no account needed as far as AMD's pages show) but the downloads sit behind a click-through EULA
on amd.com, and AMD's terms restrict redistribution: download once per person in a browser, accept the EULA, and put the file in
`$HPC_ROOT/cache/vendor/` (`/opt/hpc/cache/vendor/`) under the name the recipe expects (`aocc-compiler-5.0.0.tar`,
`aocl-linux-gcc-5.0.0.tar.gz`, `aocl-linux-aocc-5.0.0.tar.gz`). Do not commit them to Git. The framework verifies a pinned `sha256` when the
recipe has one (AOCC 5.0.0 is pinned from AMD's published checksum; AOCL is not yet: the build prints the hash of what you supplied, pin it).
AMD has newer releases (AOCC 5.1/5.2; AOCL 5.x): for Zen 5 prefer a version that documents Zen 5 support, then copy the recipe and edit the
version/filename. AOCL's core libraries (BLIS, libFLAME, FFTW fork) also have open-source repositories on github.com/amd if the binary
package is inconvenient. Intel oneMKL is a separate, also free, download with its own licence.

## Stack: `software/stacks/<name>.yml`

```yaml
name: os-gcc14-ompi5-openblas      # must equal the file name
class: open                        # open | vendor   (nationals HPL/HPCG: one run of each)
compiler: gcc@14
profile: znver5                    # key in software/profiles.yml
mpi: openmpi@5.0.6                 # optional
libs: [openblas@0.3.28, fftw@3.3.10]
options: {openblas: {target: SKYLAKEX}}   # optional per-package overrides
```

Shipped stacks cover: open (GCC + OpenMPI/MPICH + OpenBLAS/BLIS + FFTW), vendor (AOCC + OpenMPI + AOCL) and
GCC + AOCL (separates the library effect from the compiler effect). **None of these is "the best": they are the
candidates to measure.** Create more by copying a file, e.g. an OpenBLAS `target` comparison or a `znver4`-profile stack.

Application stacks for the nationals (table in `docs/nationals-benchmarks.md`, section 3):
- `*-apps`: the same compiler/MPI/BLAS choices plus `hdf5` (parallel), `netcdf-c`, `netcdf-fortran`, `petsc`, `h5hut`, for WRF and
  ECsim-X. **The order of `libs:` is the build order within the libraries**: `hdf5` before `netcdf-c` before `netcdf-fortran`;
  `hdf5` before `h5hut`; the BLAS before `petsc`.
- `*-specfem`: only parallel HDF5 **1.14.2**, because SPECFEM3D v4.1.1 fails with 1.14.3 and with 1.14.4 or newer.
- `petsc` has an option `blas:` that must name the stack's BLAS (`options: {petsc: {blas: aocl-blis}}` in the AOCL stacks); it makes
  the OpenBLAS and the AOCL builds of PETSc separate installations.
- Recipes whose `sha256` is still empty (`petsc`, `h5hut`, `netcdf-c`, `netcdf-fortran`, `openmpi` 4.1.8) need
  `--trust-first-use` once; pin the hash it prints.

```bash
hpc sw check                          # validate all stacks/recipes
hpc sw plan --stack S                 # what is installed / missing
hpc sw fetch --stack S [--trust-first-use]
hpc sw build --stack S [-j 16] [--force] [--trust-first-use]
hpc env --stack S                     # shell exports equal to `module load stack/S`
module load stack/S                   # interactive use (also: compiler/MPI/library modules individually)
```

## The environment contract (what benchmarks may rely on)

| Variable | Meaning |
|---|---|
| `CC CXX FC F77 F90`, `HPC_COMPILER_FAMILY` (`gcc`\|`llvm`) | compiler of the stack |
| `HPC_OPT_FLAGS`, `HPC_PROFILE` | profile flags for that family |
| `MPICC MPICXX MPIFC MPIRUN`, `MPI_HOME`, `HPC_MPI_NAME` | MPI (only if the stack has one) |
| `HPC_BLAS_CFLAGS HPC_BLAS_LIBS HPC_LAPACK_LIBS HPC_BLAS_NAME` | BLAS/LAPACK link line |
| `HPC_FFT_CFLAGS HPC_FFT_LIBS HPC_FFT_NAME` | FFT link line |
| `HPC_HDF5_ROOT HPC_HDF5_CFLAGS HPC_HDF5_LIBS HPC_HDF5_FLIBS`, `HDF5_ROOT` | HDF5 prefix and C / Fortran link lines (parallel when the stack has an MPI) |
| `HPC_NETCDF_ROOT HPC_NETCDF_CFLAGS HPC_NETCDF_LIBS`, `NETCDF` | one prefix holding NetCDF-C and NetCDF-Fortran (what WRF's `configure` expects) |
| `HPC_PETSC_ROOT`, `PETSC_DIR` (`PETSC_ARCH` empty: prefix install) | PETSc |
| `HPC_H5HUT_ROOT`, `H5HUT_HOME`, `H5HUT_DIR` | H5hut |
| `HPC_STACK`, `HPC_STACK_CLASS` | identity of the stack |

Do not hard-code library names in a benchmark; use these. Add a new variable by setting it in the recipes that provide it.

## Verifying what is really linked
Environment variables only say what *should* be used. `hpc verify-links --stack S <binary...>` runs `ldd` under the
stack environment; `--install-dir D` checks every executable in `D/bin`; `--run "cmd args"` also runs the command with
`LD_DEBUG=libs` to catch `dlopen`ed plugins. BLAS/LAPACK/FFT/MPI libraries must resolve inside the prefix of the stack
component providing that capability; a system copy shadowing the stack, a missing library, or a library with no
providing component fails the check. `hpc bench run` does this automatically after every run (`linkcheck.json`) and marks
the result INVALID on failure (`link_check: {enforce: false}` in `benchmark.yml` downgrades it; `enabled: false` skips it).
Limits: a statically linked BLAS is invisible to `ldd`; `LD_DEBUG` only sees the process it launches (rank 0 under `mpirun`).

## System packages as stack components
`gcc`, `llvm` (Clang, C/C++ only) and `openblas-system` use `system_prefix:` recipes: nothing is built, `roles/hpc_software`
installs the RPMs, and `hpc sw build` just registers the module. This is how the distribution OpenBLAS is compared with the
source build (`os-gcc14-sysopenblas` vs `os-gcc14-openblas`) and distro Clang with GCC (`os-llvm-sysopenblas`).

## Zen 5 notes
- Rocky 9.9's system GCC 11 does not know `-march=znver5`; `gcc-toolset-14` does, hence it is the baseline compiler.
- Which BLAS wins on Zen 5, and whether OpenBLAS 0.3.28's kernels for it are good, is an open question.
  Measure with `blas-dgemm` (OpenBLAS `target` values, BLIS `config`, AOCL) before choosing for HPL.
- Nothing measured on Intel in the preparation round is assumed to hold here.
