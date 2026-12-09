#!/bin/bash
# cwd = $HPC_RUN_DIR. Arguments: NX NY NZ (local grid per rank), TIME (seconds; 1800 for an official run),
# VARIANT (mpi = one rank per core, omp = threads inside each rank).
. "$HPC_BENCH_DIR/../_shared/lib.sh"
variant=${HPC_ARG_VARIANT:-mpi}
if [ "$variant" = "mpi" ] && [ "${HPC_CPUS_PER_TASK:-1}" -gt 1 ]; then
    echo "VARIANT=mpi ignores the ${HPC_CPUS_PER_TASK} cores per rank of this preset: use VARIANT=omp" >&2
    exit 2
fi
hpc_thread_env
cat > hpcg.dat <<EOF
HPCG benchmark input file
Sandia National Laboratories; University of Tennessee, Knoxville
${HPC_ARG_NX:-104} ${HPC_ARG_NY:-104} ${HPC_ARG_NZ:-104}
${HPC_ARG_TIME:-1800}
EOF
echo "HPCG variant=$variant ranks=$(hpc_ranks) threads_per_rank=$OMP_NUM_THREADS grid=$(sed -n 3p hpcg.dat) time=$(sed -n 4p hpcg.dat)"
hpc_mpirun "$HPC_INSTALL_DIR/bin/xhpcg-$variant"
rc=$?
# HPCG names its report HPCG-Benchmark_3.1_<timestamp>.txt: keep it, and give the framework a fixed name to parse.
# shellcheck disable=SC2012  # HPCG names its own report files
summary=$(ls -t HPCG-Benchmark_*.txt 2>/dev/null | head -n1)
[ -n "$summary" ] && cp "$summary" hpcg-summary.txt && grep -E 'Final Summary' hpcg-summary.txt
exit $rc
