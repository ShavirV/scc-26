#!/bin/bash
# SPECFEM3D_Cartesian v4.1.1 with MPI and parallel HDF5, configured as in the organisers' README.
# The HDF5 of the stack was built with the stack's MPI wrappers (the README's requirement).
. "$HPC_BENCH_DIR/../_shared/lib.sh"
: "${HPC_HDF5_ROOT:?the stack has no hdf5 component}"
# SPECFEM3D v4.1.1 needs HDF5 <= 1.14.2 (both failures reproduced, see README):
#   >= 1.14.4  xmeshfem3D stops with "creating attribute with unusual datatype" (h5_add_attribute_i sets a 13-byte integer type)
#   1.14.3     SIGFPE in H5T__init_native_float_types, because SPECFEM is compiled with -ffpe-trap=invalid,zero,overflow
# The *-specfem stacks carry HDF5 1.14.2. No source is patched.
h5min=$(awk '$2 == "H5_VERS_MINOR" {print $3}' "$HPC_HDF5_ROOT/include/H5public.h")
h5rel=$(awk '$2 == "H5_VERS_RELEASE" {print $3}' "$HPC_HDF5_ROOT/include/H5public.h")
if [ "${h5min:-0}" -gt 14 ] || { [ "${h5min:-0}" -eq 14 ] && [ "${h5rel:-0}" -ge 3 ]; }; then
    echo "HDF5 1.$h5min.$h5rel does not work with SPECFEM3D v4.1.1 (needs <= 1.14.2): build on a *-specfem stack" >&2
    exit 1
fi
hpc_git_checkout https://github.com/SPECFEM/specfem3d.git v4.1.1 "$HPC_BUILD_DIR/specfem3d" \
    --recurse-submodules --shallow-submodules
cd "$HPC_BUILD_DIR/specfem3d" || exit 1
fcflags="$HPC_OPT_FLAGS"
# gfortran >= 10: SPECFEM passes mismatched argument types to MPI in a few places
[ "$HPC_COMPILER_FAMILY" = "gcc" ] && fcflags="$fcflags -fallow-argument-mismatch"
# directory holding mpif.h/mpi.h: the MPI prefix, or whatever the wrapper reports (distro MPI packages keep it elsewhere)
mpi_inc="${MPI_HOME:+$MPI_HOME/include}"
if [ ! -f "$mpi_inc/mpif.h" ]; then
    mpi_inc=$("$MPIFC" -show 2>/dev/null | tr ' ' '\n' | sed -n 's/^-I//p' | while read -r d; do
        [ -f "$d/mpif.h" ] && { echo "$d"; break; }; done)
fi
./configure FC="$FC" CC="$CC" MPIFC="$MPIFC" \
    --with-mpi ${mpi_inc:+MPI_INC="$mpi_inc"} \
    --with-hdf5 HDF5_INC="$HPC_HDF5_ROOT/include" \
    HDF5_LIBS="-L$HPC_HDF5_ROOT/lib -Wl,-rpath,$HPC_HDF5_ROOT/lib" \
    FCFLAGS="$fcflags" CFLAGS="$HPC_OPT_FLAGS"
make -j"$HPC_JOBS" xmeshfem3D
make -j"$HPC_JOBS" xgenerate_databases
make -j"$HPC_JOBS" xspecfem3D
mkdir -p "$HPC_INSTALL_DIR/bin"
cp bin/xmeshfem3D bin/xgenerate_databases bin/xspecfem3D "$HPC_INSTALL_DIR/bin/"
cp config.log "$HPC_BENCH_DIR/build.sh" "$HPC_INSTALL_DIR/"
hpc_build_info "specfem3d: v4.1.1" "fcflags: $fcflags"
