#!/bin/bash
cd "$HPC_SRC_DIR" || exit 1
: "${HPC_LAPACK_LIBS:?petsc needs a BLAS+LAPACK library (openblas or aocl) earlier in the stack libs}"
if [ "${HPC_BLAS_NAME:-}" != "$HPC_OPT_BLAS" ]; then
    echo "petsc option blas=$HPC_OPT_BLAS but the stack's BLAS is '${HPC_BLAS_NAME:-none}':" \
         "set options: {petsc: {blas: ${HPC_BLAS_NAME:-?}}} in the stack file" >&2
    exit 1
fi
unset PETSC_DIR PETSC_ARCH          # a loaded petsc module must not leak into configure
python3 ./configure --prefix="$HPC_PREFIX" PETSC_ARCH=arch-hpc \
    --with-cc="$MPICC" --with-cxx="$MPICXX" --with-fc=0 \
    --with-debugging=0 --with-shared-libraries=1 --with-x=0 \
    --with-blaslapack-lib="$HPC_LAPACK_LIBS" \
    COPTFLAGS="$HPC_OPT_FLAGS" CXXOPTFLAGS="$HPC_OPT_FLAGS"
make PETSC_DIR="$PWD" PETSC_ARCH=arch-hpc MAKE_NP="$HPC_JOBS" all
make PETSC_DIR="$PWD" PETSC_ARCH=arch-hpc install
