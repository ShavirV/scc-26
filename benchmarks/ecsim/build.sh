#!/bin/bash
# ECsim-X, branch CPU, with the PETSc solver and H5hut output switched on (the organisers' cmake line).
# The organisers name no version: ECSIM_REF pins the commit that was the head of `CPU` on 2026-12-06. Check on the day
# whether they expect a newer one (`git ls-remote https://github.com/implicitPICcommunity/ECsim-X CPU`).
. "$HPC_BENCH_DIR/../_shared/lib.sh"
ECSIM_REF=${ECSIM_REF:-8e9f629ce920357d3223244b5f647a7720f9d7b3}
: "${HPC_H5HUT_ROOT:?the stack has no h5hut component}" "${HPC_PETSC_ROOT:?the stack has no petsc component}"
hpc_git_checkout https://github.com/implicitPICcommunity/ECsim-X.git "$ECSIM_REF" "$HPC_BUILD_DIR/ECsim-X"
mkdir -p "$HPC_BUILD_DIR/ECsim-X/build"
cd "$HPC_BUILD_DIR/ECsim-X/build" || exit 1
export PETSC_DIR="$HPC_PETSC_ROOT" PETSC_ARCH="" H5HUT_DIR="$HPC_H5HUT_ROOT"
cmake .. -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_C_COMPILER="$MPICC" -DCMAKE_CXX_COMPILER="$MPICXX" \
    -DCMAKE_C_FLAGS="$HPC_OPT_FLAGS" -DCMAKE_CXX_FLAGS="$HPC_OPT_FLAGS" \
    -DHDF5_ROOT="$HPC_HDF5_ROOT" -DHDF5_PREFER_PARALLEL=ON \
    -DIPIC_PETSC_SOLVER=ON -DIPIC_H5HUT_OUTPUT=ON -DH5HUT_HOME="$HPC_H5HUT_ROOT" \
    -DCMAKE_BUILD_RPATH="$HPC_H5HUT_ROOT/lib;$HPC_PETSC_ROOT/lib;$HPC_HDF5_ROOT/lib"
make -j"$HPC_JOBS"
mkdir -p "$HPC_INSTALL_DIR/bin"
cp ECsim "$HPC_INSTALL_DIR/bin/"
cp -R ../inputfiles "$HPC_INSTALL_DIR/"
cp CMakeCache.txt "$HPC_BENCH_DIR/build.sh" "$HPC_INSTALL_DIR/"
hpc_build_info "ecsim-x: branch CPU, commit $ECSIM_REF" \
    "petsc_config: --with-fc=0 --with-debugging=0 --with-blaslapack-lib=<stack BLAS> COPTFLAGS/CXXOPTFLAGS=$HPC_OPT_FLAGS" \
    "h5hut_config: --enable-parallel --enable-large-indices --enable-shared --enable-static" \
    "hdf5_config: --enable-parallel --enable-hl --enable-shared --enable-fortran"
