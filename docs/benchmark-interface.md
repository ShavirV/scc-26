# Benchmark developer guide

You only ever edit `benchmarks/<your-benchmark>/`. Look at `benchmarks/blas-dgemm/` for a complete working example.

## Directory

```
benchmarks/<name>/
  benchmark.yml   metadata, needs, presets, metrics         (required)
  build.sh        compile/install the application           (required)
  run.sh          run it inside the Slurm job               (required)
  validate.sh     exit 0 only if the output is correct      (strongly recommended)
  README.md       source/version, competition rules, how to interpret results
  (any other files: inputs, patches, helper scripts)
```

## 1. Register a benchmark
```bash
hpc bench new my-app        # copies benchmarks/_template, sets the name
hpc bench check my-app      # validates benchmark.yml (CI runs this for every benchmark)
```
A benchmark is registered by existing as a directory with a valid `benchmark.yml` whose `name` equals the directory name.
No other file in the repository changes.

## 2. Specify dependencies
```yaml
needs: [c, fortran, mpi, blas]     # capabilities: c cxx fortran openmp mpi blas lapack fft hdf5 netcdf
source: {url: https://.../app-1.2.tar.gz, sha256: "<64 hex>"}     # optional; fetched into the shared cache,
                                                                   # unpacked, exposed as $HPC_SRC_DIR
```
Python-only or prebuilt applications: `needs: []`.
If you need a library that no recipe provides yet (e.g. `hdf5`), add a recipe under `software/packages/` (see
`docs/extending.md`); that is infrastructure work, not benchmark work: ask, or open a PR.

## 3. Define supported compiler/library combinations
You don't list compilers. The framework offers every stack whose capabilities cover `needs`. Narrow it if required:
```yaml
class: vendor                    # any | open | vendor
stacks: {allow: ["*aocl*"], deny: ["*mpich*"]}      # globs on stack names
```
`hpc bench stacks my-app` shows the result. Competition rule for HPL/HPCG: an `open` run and a `vendor` run (see
`docs/nationals-benchmarks.md`).

## 4. Build with the shared framework
`build.sh` runs in `$HPC_BUILD_DIR` with the stack environment loaded; install into `$HPC_INSTALL_DIR`.
```bash
hpc bench build my-app --stack os-gcc14-ompi5-openblas     # or --all-stacks (every compatible, installed stack)
```
Available: `$CC $CXX $FC $MPICC $MPICXX $MPIFC`, `$HPC_OPT_FLAGS`, `$HPC_BLAS_LIBS $HPC_BLAS_CFLAGS $HPC_LAPACK_LIBS`,
`$HPC_FFT_LIBS`, `$HPC_SRC_DIR`, `$HPC_JOBS`, `$HPC_STACK`, `$HPC_BENCH_DIR`. Full contract: `docs/software-stacks.md`.
Builds are skipped when neither the benchmark directory nor the stack changed (`--force` to override).
Never write library paths or compiler names into `build.sh`; use the variables so every stack works.

## 5. Submit through Slurm
```yaml
run:
  script: run.sh
  presets:
    full:
      nodes: 3
      ntasks_per_node: 16
      cpus_per_task: 1
      time: "01:00:00"
      partition: compute              # default
      exclusive: true                 # default
      sbatch_extra: ["--hint=nomultithread"]
      args: {SIZE: 100}               # -> $HPC_ARG_SIZE
      env: {OMP_NUM_THREADS: 1}       # exported before run.sh
```
```bash
hpc bench run my-app --stack S --preset full [--arg SIZE=200] [--tag note] [--wait]
hpc bench run my-app --all-stacks --preset full       # one job per compatible, built stack
hpc bench run my-app --stack S --preset smoke --local # no Slurm: run directly (debugging)
```
`run.sh` executes in `$HPC_RUN_DIR` (stdout/stderr captured as `stdout.txt`/`stderr.txt`). Also set:
`$HPC_NODES $HPC_NTASKS_PER_NODE $HPC_CPUS_PER_TASK $HPC_PRESET $HPC_INSTALL_DIR`. Launch MPI with
`srun -n $((HPC_NODES*HPC_NTASKS_PER_NODE)) ...` or `mpirun` (see the stack's `$MPIRUN`).
The generated batch script is saved as `job.sbatch` next to the results: copy it for competition submissions.

## 6. Validate output
`validate.sh` runs after `run.sh` in `$HPC_RUN_DIR`; exit 0 = correct (e.g. `grep -q PASSED stdout.txt`). Its output is
saved to `validation.txt`. Missing script = `validation: skipped`, shown as unvalidated. A failed validation makes the
run **invalid**: invalid runs never win a comparison.

## 7. Collect and compare performance
```yaml
metrics:
  - {name: gflops, file: stdout.txt, regex: '^GFLOPS=([0-9.]+)', unit: GFLOP/s, better: higher, primary: true}
  - {name: runtime_s, regex: 'Total time:\s+([0-9.]+)', better: lower}
```
One capture group per regex; `match: first|last` (default last). Exactly one metric is `primary`. A run is valid when
the job succeeded, validation did not fail and the primary metric was found.
```bash
hpc bench collect my-app                 # list runs   (--export all.json)
hpc bench compare my-app [--preset P] [--metric NAME] [--report report.md]
```
Comparison groups by (preset, args, stack) and ranks the **best** valid run per group (also shows median and run count),
so different problem sizes are never mixed. Each run's `result.json` records the stack components, git commit
(+dirty flag), preset/args, hardware summary of the submit host and Slurm job id.

## Library link verification
After each run the framework checks which BLAS/LAPACK/FFT/MPI libraries `$HPC_INSTALL_DIR/bin/*` resolve (see
`docs/software-stacks.md`). Statically linked or non-standard layouts can adjust it in `benchmark.yml`:
`link_check: {enabled: true, enforce: true}`. Results record `linkcheck: passed|failed|skipped`.

## Reference benchmarks
`blas-dgemm` (BLAS), `mem-triad` (OpenMP memory bandwidth) and `mpi-pingpong` (MPI latency/bandwidth) are small and
also used by `validate.yml --tags perf`. Copy the closest one with `hpc bench new`.

## Rules of thumb
- Keep competition constraints in the benchmark's README (e.g. llama.cpp source must stay unmodified).
- Make a fast `smoke` preset (< 2 min) so changes can be checked before long runs.
- Run each configuration more than once; `compare` shows run counts, so don't trust n=1.
- Don't edit `framework/`, `roles/` or `software/` for benchmark-specific needs; ask instead.
