#!/bin/bash
mkdir -p "$HPC_INSTALL_DIR/bin"
# shellcheck disable=SC2086  # HPC_OPT_FLAGS is intentionally word-split
$MPICC $HPC_OPT_FLAGS "$HPC_BENCH_DIR/pingpong.c" -o "$HPC_INSTALL_DIR/bin/pingpong"
