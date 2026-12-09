#!/bin/bash
# em_quarter_ss: SIZE=stock is the build check (section 4), SIZE=scaled is benchmark 2 with exactly the six namelist
# edits of the instructions (first value of each list only):
#   run_minutes 120 | e_we, e_sn 657 | dx, dy 125 | time_step 0 | time_step_fract_num 3 | time_step_fract_den 4
#   VARIANT, NPROC_X, NPROC_Y, NUMTILES, IO_QUILT   as in wrf-conus12km
#   RUN_MINUTES   smoke/tuning only: shorter simulated period (not submittable)
# ideal.exe is serial and builds the whole 657 x 657 x 41 grid in memory: the job script runs on the first node of the
# allocation, so use presets that start on a compute node (128 GB) or pass --arg IDEAL_NODE=<host>.
. "$HPC_BENCH_DIR/../_shared/lib.sh"
. "$HPC_BENCH_DIR/../_shared/wrf-build.sh"
wrf=$(wrf_variant_dir) || exit 2
ranks=$(hpc_ranks)
size=${HPC_ARG_SIZE:-stock}
# fresh run directory from the test case (the `cp -rL test/em_quarter_ss supercell` of the instructions)
for f in "$wrf"/run/*; do ln -s "$f" .; done
cp "$wrf/case/input_sounding" input_sounding
cp "$wrf/case/namelist.input" namelist.input
cp "$wrf/case/namelist.input" namelist.input.stock
ln -sf "$wrf/main/wrf.exe" wrf.exe
ln -sf "$wrf/main/ideal.exe" ideal.exe
if [ "$size" = "scaled" ]; then
    wrf_set run_minutes 120 && wrf_set e_we 657 && wrf_set e_sn 657 && wrf_set dx 125 && wrf_set dy 125 \
        && wrf_set time_step 0 && wrf_set time_step_fract_num 3 && wrf_set time_step_fract_den 4 || exit 3
elif [ "$size" != "stock" ]; then
    echo "SIZE must be stock or scaled" >&2; exit 2
fi
cp namelist.input namelist.input.benchmark          # the benchmark definition, before any layout tuning
if [ -n "${HPC_ARG_RUN_MINUTES:-}" ]; then
    echo "WARNING: simulated period cut to $HPC_ARG_RUN_MINUTES min: not a competition run"
    wrf_set run_minutes "$HPC_ARG_RUN_MINUTES"
    wrf_set end_minute "$HPC_ARG_RUN_MINUTES"
    wrf_set history_interval "$HPC_ARG_RUN_MINUTES"
fi
echo "--- namelist changes against the stock em_quarter_ss file ---"
diff namelist.input.stock namelist.input
grep -E '^[[:space:]]*(run_minutes|e_we|e_sn|dx|dy|time_step|time_step_fract_num|time_step_fract_den)[[:space:]]*=' namelist.input

# ideal.exe: one process. A dmpar build still needs the MPI launcher for it.
ideal=(./ideal.exe)
[ "${HPC_ARG_VARIANT:-dmpar}" != "smpar" ] && ideal=("${MPIRUN:-mpirun}" -np 1 ./ideal.exe)
if [ -n "${HPC_ARG_IDEAL_NODE:-}" ] && [ -n "${SLURM_JOB_ID:-}" ]; then
    ideal=(srun --nodes=1 --ntasks=1 -w "$HPC_ARG_IDEAL_NODE" ./ideal.exe)
fi
echo "ideal.exe on $(hostname): MemAvailable $(awk '/MemAvailable/ {printf "%.0f GB", $2 / 1048576}' /proc/meminfo)"
OMP_NUM_THREADS=1 hpc_timed IDEAL "${ideal[@]}" > ideal.log 2>&1
grep '^IDEAL_S=' ideal.log
[ -f wrfinput_d01 ] || { tail -n 20 ideal.log rsl.error.0000 2>/dev/null; echo "ideal.exe produced no wrfinput_d01"; exit 10; }
mkdir -p ideal-rsl && mv rsl.* ideal-rsl/ 2>/dev/null
# layout edits after ideal.exe: it runs on one rank and rejects a multi-rank nproc_x/nproc_y
wrf_apply_layout "$ranks" || exit 2
if [ -n "${HPC_ARG_IO_QUILT:-}" ]; then
    wrf_set_or_add namelist_quilt nio_groups "${HPC_ARG_IO_QUILT%,*}"
    wrf_set_or_add namelist_quilt nio_tasks_per_group "${HPC_ARG_IO_QUILT#*,}"
fi
hpc_thread_env
[ "${HPC_ARG_VARIANT:-dmpar}" = "dmpar" ] && export OMP_NUM_THREADS=1
echo "launch: ${MPIRUN:-mpirun} $(hpc_mpi_args) ./wrf.exe   (OMP_NUM_THREADS=$OMP_NUM_THREADS)" | tee mpirun-command.txt
hpc_timed WRF hpc_mpirun ./wrf.exe
rc=$?
tail -n 20 rsl.error.0000 > rsl.error.0000.tail20      # the build-check submission item
tail -n 3 rsl.error.0000
wrf_timing
ls -la wrfout_d01_* 2>/dev/null
exit $rc
