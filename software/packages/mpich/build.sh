#!/bin/bash
cd "$HPC_SRC_DIR" || exit 1
fflags="$HPC_OPT_FLAGS"
# gfortran >= 10 rejects legacy argument mismatches that MPICH's Fortran tests contain
[ "$HPC_COMPILER_FAMILY" = "gcc" ] && fflags="$fflags -fallow-argument-mismatch"
./configure --prefix="$HPC_PREFIX" --with-device="$HPC_OPT_DEVICE" \
    CFLAGS="$HPC_OPT_FLAGS" CXXFLAGS="$HPC_OPT_FLAGS" FCFLAGS="$fflags" FFLAGS="$fflags"
make -j"$HPC_JOBS"
make install
