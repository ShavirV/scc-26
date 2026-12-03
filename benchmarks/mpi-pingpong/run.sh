#!/bin/bash
mpirun -np $((HPC_NODES * HPC_NTASKS_PER_NODE)) "$HPC_INSTALL_DIR/bin/pingpong"
