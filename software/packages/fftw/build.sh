#!/bin/bash
cd "$HPC_SRC_DIR" || exit 1
mpi=()
[ -n "${MPICC:-}" ] && mpi=(--enable-mpi MPICC="$MPICC")
# double precision, then single precision, into the same prefix
for prec in "" "--enable-float"; do
    ./configure --prefix="$HPC_PREFIX" --enable-shared --enable-threads --enable-openmp \
        --enable-sse2 --enable-avx --enable-avx2 --enable-avx512 $prec "${mpi[@]}" \
        CFLAGS="$HPC_OPT_FLAGS"
    make -j"$HPC_JOBS"
    make install
    make distclean
done
