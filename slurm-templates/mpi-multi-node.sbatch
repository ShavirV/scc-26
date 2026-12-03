#!/bin/bash
#SBATCH --job-name=mpi-run
#SBATCH --nodes=3                 # EDIT
#SBATCH --ntasks-per-node=16      # EDIT: ranks per node
#SBATCH --cpus-per-task=1
#SBATCH --exclusive
#SBATCH --time=00:30:00
#SBATCH --output=%x-%j.out

STACK=${STACK:-os-gcc14-ompi5-openblas}   # must contain an MPI component
module purge
module load "stack/$STACK"

export OMP_NUM_THREADS=1
export OPENBLAS_NUM_THREADS=1 BLIS_NUM_THREADS=1

echo "stack=$STACK nodes=$SLURM_JOB_NODELIST ranks=$SLURM_NTASKS"
# OpenMPI: --bind-to core --report-bindings;  MPICH: -bind-to core
mpirun -np "$SLURM_NTASKS" --map-by ppr:"$SLURM_NTASKS_PER_NODE":node --bind-to core --report-bindings ./my_binary   # EDIT
