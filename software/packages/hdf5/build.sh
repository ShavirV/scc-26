#!/bin/bash
# C + Fortran + high-level libraries. Parallel (MPI-IO) when the stack has an MPI, serial otherwise.
cd "$HPC_SRC_DIR" || exit 1
args=(--prefix="$HPC_PREFIX" --enable-shared --enable-hl --enable-fortran --disable-tests --with-zlib
      --enable-build-mode=production)
fflags="$HPC_OPT_FLAGS"
if [ -n "${MPICC:-}" ]; then
    # shellcheck disable=SC2153  # MPIFC is exported by the stack environment
    args+=(--enable-parallel CC="$MPICC" FC="$MPIFC")
else
    args+=(CC="$CC" FC="$FC")
fi
./configure "${args[@]}" CFLAGS="$HPC_OPT_FLAGS" FCFLAGS="$fflags"
make -j"$HPC_JOBS"
make install
