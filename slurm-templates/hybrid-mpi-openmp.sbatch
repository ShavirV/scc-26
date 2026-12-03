#!/bin/bash
#SBATCH --job-name=hybrid-run
#SBATCH --nodes=3                 # EDIT
#SBATCH --ntasks-per-node=2       # EDIT: ranks per node
#SBATCH --cpus-per-task=8         # EDIT: threads per rank; ranks x threads = 16 physical cores
#SBATCH --exclusive
#SBATCH --time=00:30:00
#SBATCH --output=%x-%j.out

STACK=${STACK:-os-gcc14-ompi5-openblas}
module purge
module load "stack/$STACK"

export OMP_NUM_THREADS=$SLURM_CPUS_PER_TASK
export OMP_PROC_BIND=close OMP_PLACES=cores
export OPENBLAS_NUM_THREADS=$OMP_NUM_THREADS BLIS_NUM_THREADS=$OMP_NUM_THREADS

mpirun -np "$SLURM_NTASKS" --map-by ppr:"$SLURM_NTASKS_PER_NODE":node:PE="$SLURM_CPUS_PER_TASK" \
    --bind-to core --report-bindings ./my_binary   # EDIT
