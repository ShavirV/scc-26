#!/bin/bash
# Install the pre-built AOCC tree. HPC_SRC_DIR is the extracted vendor archive.
cp -a "$HPC_SRC_DIR"/. "$HPC_PREFIX"/
test -x "$HPC_PREFIX/bin/clang" || { echo "AOCC layout unexpected: no bin/clang in $HPC_PREFIX" >&2; exit 1; }
