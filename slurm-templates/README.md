# Slurm job templates

Copy, edit the marked lines, `sbatch` them. Benchmark developers normally do **not** need these: `hpc bench run`
generates the job script from `benchmark.yml` presets. Use these for ad-hoc experiments (placement, binding).

| Template | Use |
|---|---|
| `openmp-single-node.sbatch` | one process, N threads, pinned to cores |
| `mpi-multi-node.sbatch` | MPI ranks across nodes, `mpirun` with binding report |
| `hybrid-mpi-openmp.sbatch` | ranks per node x threads per rank, one rank per L3/NUMA domain (edit counts) |
| `stack-check.sbatch` | prints the stack/modules and which libs a binary really loads |

All templates `module load stack/<name>`, so the compiler/MPI/BLAS set is explicit in the script. Changing the stack is
changing one variable.
