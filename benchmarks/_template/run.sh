#!/bin/bash
# Execute the application inside the Slurm job (cwd = $HPC_RUN_DIR). Print results to stdout.
# MPI example: srun -n $((HPC_NODES * HPC_NTASKS_PER_NODE)) "$HPC_INSTALL_DIR/bin/app" ...
"$HPC_INSTALL_DIR/bin/app"
