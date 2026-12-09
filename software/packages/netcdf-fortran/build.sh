#!/bin/bash
cd "$HPC_SRC_DIR" || exit 1
nc="${HPC_DEP_NETCDF_C_ROOT:?netcdf-fortran needs netcdf-c earlier in the stack libs}"
h5="${HPC_DEP_HDF5_ROOT:?netcdf-fortran needs hdf5 earlier in the stack libs}"
fflags="$HPC_OPT_FLAGS"
# gfortran >= 10 rejects the legacy argument mismatches in netcdf-fortran's F77 layer
[ "$HPC_COMPILER_FAMILY" = "gcc" ] && fflags="$fflags -fallow-argument-mismatch"
./configure --prefix="$HPC_PREFIX" --enable-shared --disable-doxygen \
    CC="${MPICC:-$CC}" FC="${MPIFC:-$FC}" F77="${MPIFC:-$FC}" \
    CFLAGS="$HPC_OPT_FLAGS" FCFLAGS="$fflags" FFLAGS="$fflags" \
    CPPFLAGS="-I$nc/include -I$h5/include" \
    LDFLAGS="-L$nc/lib -Wl,-rpath,$nc/lib -L$h5/lib -Wl,-rpath,$h5/lib"
# flang (AOCC) is not recognised by libtool: it passes -soname/--whole-archive to the compiler unwrapped.
# Making libtool use the -Wl, prefix is a no-op for gfortran/GCC, where it is already set.
sed -i 's/^wl=""$/wl="-Wl,"/' libtool
make -j"$HPC_JOBS"
make install
# One prefix with both libraries (what WRF's $NETCDF expects): link the C library's files in.
for sub in include lib bin lib/pkgconfig; do
    [ -d "$nc/$sub" ] || continue
    mkdir -p "$HPC_PREFIX/$sub"
    for f in "$nc/$sub"/*; do
        [ -d "$f" ] && continue
        [ -e "$HPC_PREFIX/$sub/$(basename "$f")" ] || ln -s "$f" "$HPC_PREFIX/$sub/"
    done
done
test -e "$HPC_PREFIX/lib/libnetcdff.so" && test -e "$HPC_PREFIX/lib/libnetcdf.so" && test -e "$HPC_PREFIX/include/netcdf.inc"
