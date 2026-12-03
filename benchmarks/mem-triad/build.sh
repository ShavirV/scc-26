#!/bin/bash
mkdir -p "$HPC_INSTALL_DIR/bin"
# shellcheck disable=SC2086  # HPC_OPT_FLAGS is intentionally word-split
$CC $HPC_OPT_FLAGS -fopenmp "$HPC_BENCH_DIR/triad.c" -o "$HPC_INSTALL_DIR/bin/triad"
