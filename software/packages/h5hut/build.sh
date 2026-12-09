#!/bin/bash
# Flags from the ECsim-X README: --enable-parallel --enable-large-indices --enable-shared --enable-static.
cd "$HPC_SRC_DIR" || exit 1
h5="${HPC_DEP_HDF5_ROOT:?h5hut needs (parallel) hdf5 earlier in the stack libs}"
[ -x ./configure ] || ./autogen.sh          # tag archives ship without a generated configure
./configure --prefix="$HPC_PREFIX" --with-hdf5="$h5" --enable-parallel --enable-large-indices \
    --enable-shared --enable-static CC="$MPICC" CXX="$MPICXX" CFLAGS="$HPC_OPT_FLAGS -fPIC"
make -j"$HPC_JOBS"
make install
test -e "$HPC_PREFIX/include/H5hut.h"
