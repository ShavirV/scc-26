#!/bin/bash
#SBATCH --job-name=omp-run
#SBATCH --nodes=1
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=16        # EDIT: threads (16 = all physical cores of an EPYC 9135)
#SBATCH --exclusive
#SBATCH --time=00:30:00
#SBATCH --output=%x-%j.out

STACK=${STACK:-os-gcc14-openblas}  # EDIT or: sbatch --export=ALL,STACK=... this.sbatch
module purge
module load "stack/$STACK"

export OMP_NUM_THREADS=$SLURM_CPUS_PER_TASK
export OMP_PROC_BIND=close        # try spread for bandwidth-bound codes
export OMP_PLACES=cores           # threads (not cores) if you run SMT-on with 2x threads
export OPENBLAS_NUM_THREADS=$OMP_NUM_THREADS BLIS_NUM_THREADS=$OMP_NUM_THREADS

echo "stack=$STACK host=$(hostname) threads=$OMP_NUM_THREADS"
srun --cpu-bind=cores ./my_binary   # EDIT
