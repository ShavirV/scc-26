#!/bin/bash
cd "$HPC_SRC_DIR" || exit 1
args=(PREFIX="$HPC_PREFIX" NUM_THREADS=64 NO_STATIC=0)
[ "$HPC_OPT_THREADING" = "openmp" ] && args+=(USE_OPENMP=1) || args+=(USE_THREAD=1)
[ "$HPC_OPT_TARGET" != "auto" ] && args+=(TARGET="$HPC_OPT_TARGET")
[ "$HPC_OPT_FORTRAN" = "no" ] && args+=(NOFORTRAN=1 C_LAPACK=1)
make -j"$HPC_JOBS" "${args[@]}"
make "${args[@]}" install
