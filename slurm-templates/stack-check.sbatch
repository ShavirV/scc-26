#!/bin/bash
#SBATCH --job-name=stack-check
#SBATCH --nodes=1
#SBATCH --ntasks=1
#SBATCH --time=00:05:00
#SBATCH --output=%x-%j.out
# usage: sbatch --export=ALL,STACK=vendor-gcc14-ompi5-aocl,BIN=/path/to/binary slurm-templates/stack-check.sbatch
module purge
module load "stack/${STACK:?set STACK}"
module list 2>&1
hpc verify-links --stack "$STACK" "${BIN:?set BIN}"
