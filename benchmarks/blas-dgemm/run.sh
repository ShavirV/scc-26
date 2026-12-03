#!/bin/bash
# Runs inside the Slurm job, cwd = $HPC_RUN_DIR. Preset args arrive as HPC_ARG_<NAME>,
# preset env is already exported (OMP_NUM_THREADS, ...). Print results to stdout.
"$HPC_INSTALL_DIR/bin/dgemm" "${HPC_ARG_N:-4096}" "${HPC_ARG_REPS:-5}"
