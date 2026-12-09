#!/bin/bash
# CONUS 12 km: stage the NCAR case + WRF run-time tables in the run directory, launch wrf.exe, report timing.
#   CASE_DIR   the unpacked v4.4_bench_conus12km (default $HPC_ROOT/cache/data/wrf/v4.4_bench_conus12km; prepare-input.sh)
#   VARIANT    dmpar (default) | dm+sm         NPROC_X, NPROC_Y  patch layout (product = ranks)     NUMTILES  tiles per patch
#   IO_QUILT   "<groups>,<tasks per group>" switches on WRF's I/O quilting servers (uses ranks for output)
#   RUN_MINUTES  smoke tests only: shorter simulated period. NEVER for a competition run (the period defines the benchmark).
# Not touched: grid, time step, physics. validate.sh re-checks that against the organisers' namelist.
. "$HPC_BENCH_DIR/../_shared/lib.sh"
. "$HPC_BENCH_DIR/../_shared/wrf-build.sh"
case_dir=${HPC_ARG_CASE_DIR:-$HPC_ROOT/cache/data/wrf/v4.4_bench_conus12km}
[ -f "$case_dir/wrfinput_d01" ] || { echo "case not found in $case_dir: run benchmarks/wrf-conus12km/prepare-input.sh" >&2; exit 2; }
wrf=$(wrf_variant_dir) || exit 2
ranks=$(hpc_ranks)
# the case's own files first (inputs and references are linked, the namelist is copied), then WRF's run-time files
# without overwriting them: the `cp -rLn <WRF>/run/* .` of the instructions, done with links
for f in "$case_dir"/*; do
    b=$(basename "$f")
    case "$b" in namelist.input|rsl.*|*.png|sample-plots) continue ;; esac
    ln -s "$f" "$b"
done
cp "$case_dir/namelist.input" namelist.input
cp "$case_dir/namelist.input" namelist.input.organisers
for f in "$wrf"/run/*; do [ -e "$(basename "$f")" ] || ln -s "$f" .; done
ln -sf "$wrf/main/wrf.exe" wrf.exe
wrf_apply_layout "$ranks" || exit 2
if [ -n "${HPC_ARG_IO_QUILT:-}" ]; then
    wrf_set_or_add namelist_quilt nio_groups "${HPC_ARG_IO_QUILT%,*}"
    wrf_set_or_add namelist_quilt nio_tasks_per_group "${HPC_ARG_IO_QUILT#*,}"
fi
if [ -n "${HPC_ARG_RUN_MINUTES:-}" ]; then
    echo "WARNING: simulated period cut to $HPC_ARG_RUN_MINUTES min: smoke test, not a competition run"
    wrf_set run_hours 0 && wrf_set_or_add time_control run_minutes "$HPC_ARG_RUN_MINUTES"
    for k in end_year end_month end_day end_hour; do sed -i -E "/^[[:space:]]*${k}[[:space:]]*=/d" namelist.input; done
fi
echo "--- namelist changes against the organisers' file ---"
diff namelist.input.organisers namelist.input
hpc_thread_env
[ "${HPC_ARG_VARIANT:-dmpar}" = "dmpar" ] && export OMP_NUM_THREADS=1
echo "launch: ${MPIRUN:-mpirun} $(hpc_mpi_args) ./wrf.exe   (OMP_NUM_THREADS=$OMP_NUM_THREADS)" | tee mpirun-command.txt
hpc_timed WRF hpc_mpirun ./wrf.exe
rc=$?
tail -n 3 rsl.error.0000
wrf_timing
ls -la wrfout_d01_* 2>/dev/null
exit $rc
