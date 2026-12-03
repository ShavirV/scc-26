# Nationals workloads mapped to the framework

Source of truth: <https://github.com/chpc-tech-eval/scc-nationals26> (read 2026-12-02; re-check, it may have changed).
Schedule from the repo's timetable PDF: hardware collection Sun 6 Dec 19:00; competition starts Mon 7 Dec 08:00.
Deadlines: HPL/HPCG/IO500 Mon 17:50; SPECFEM3D and ECsim Tue; WRF, llama.cpp, MATLAB Wed; ExaHyPE2 Thu 12:00.
**Verify every date and rule against the original documents.**

| Benchmark | Facts taken from the nationals repo | Framework `needs` / notes | Missing in this scaffold |
|---|---|---|---|
| HPL | one run with open-source stack and one with the AMD equivalent (AOCC/AOCL); submit binary, Makefile, HPL.dat, output | `[c, mpi, blas]`, run once with `class: open`, once `class: vendor` | benchmark dir |
| HPCG | same open/vendor split; minimum 1800 s run | `[cxx, mpi, openmp]` | benchmark dir |
| IO500 | version isc26_v2; needs a shared persistent filesystem across >= 2 nodes; config `config-scc26.ini` | `[c, mpi]`; **storage layout is a team decision** (not automated) | benchmark dir, filesystem plan |
| SPECFEM3D Cartesian | v4.1.1; MPI-parallel HDF5; baseline decomposition in Par_file uses 32 ranks (we have 48 cores) | `[c, fortran, mpi, hdf5]` | `hdf5` recipe, benchmark dir |
| ECsim / OPEM | v1.4, Python | `[]` plus a Python environment | benchmark dir |
| WRF | input provided; the challenge README is a stub | `[c, fortran, mpi, netcdf]` | `netcdf-c`/`netcdf-fortran` recipes, benchmark dir |
| llama.cpp | source must not be modified, build flags are free, CPU only; test 3 serves across the cluster | `[c, cxx, openmp]` (system cmake); `llama-server --metrics` | benchmark dir; models are supplied on the day |
| ExaHyPE 2 | Peano from gitlab, CPU only; case details incomplete | `[cxx, mpi, openmp]` | benchmark dir |
| MATLAB | listed in scoring, **no instructions in the repo** | unknown | ask the organisers |

Scoring weights are given in the repo only for some tasks (HPL 7, HPCG 7, IO500 6, SPECFEM3D 10 across its parts);
spend preparation time accordingly and confirm the rest.
