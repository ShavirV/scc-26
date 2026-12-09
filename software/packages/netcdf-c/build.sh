#!/bin/bash
cd "$HPC_SRC_DIR" || exit 1
h5="${HPC_DEP_HDF5_ROOT:?netcdf-c needs hdf5 earlier in the stack libs}"
cc="${MPICC:-$CC}"
./configure --prefix="$HPC_PREFIX" --enable-shared --enable-netcdf-4 --disable-dap --disable-byterange \
    --disable-libxml2 --disable-nczarr --disable-testsets \
    CC="$cc" CFLAGS="$HPC_OPT_FLAGS" CPPFLAGS="-I$h5/include" LDFLAGS="-L$h5/lib -Wl,-rpath,$h5/lib"
make -j"$HPC_JOBS"
make install
