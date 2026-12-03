#!/bin/bash
# Runs in $HPC_BUILD_DIR with the stack environment loaded. Install into $HPC_INSTALL_DIR.
# Use only the stack contract: $CC, $HPC_OPT_FLAGS, $HPC_BLAS_CFLAGS, $HPC_BLAS_LIBS ...
mkdir -p "$HPC_INSTALL_DIR/bin"
# shellcheck disable=SC2086  # flag variables are intentionally word-split
$CC $HPC_OPT_FLAGS -fopenmp $HPC_BLAS_CFLAGS "$HPC_BENCH_DIR/dgemm.c" \
    -o "$HPC_INSTALL_DIR/bin/dgemm" $HPC_BLAS_LIBS -lm
