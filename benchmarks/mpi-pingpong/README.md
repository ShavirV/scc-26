# mpi-pingpong

Run with an MPI stack (`hpc bench stacks mpi-pingpong`). The `two-nodes` preset places one rank per node, so the
numbers describe the inter-node link; on this cluster that is TCP over 10GbE and, for compute1<->compute2, a bridge
through the head node (see the open questions). Use it to compare OpenMPI vs MPICH and to check network tuning.
