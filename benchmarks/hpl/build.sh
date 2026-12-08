#!/bin/bash
# HPL 2.3 with the stack's MPI compiler wrapper and BLAS. The same script serves every stack: OpenBLAS, BLIS, AOCL.
. "$HPC_BENCH_DIR/../_shared/lib.sh"
cd "$HPC_SRC_DIR" || exit 1
# -fopenmp at link time: the threaded BLAS libraries (OpenBLAS/BLIS/AOCL-BLIS OpenMP builds) need the OpenMP runtime.
# shellcheck disable=SC2086  # flag variables are intentionally word-split
./configure --prefix="$HPC_INSTALL_DIR" CC="$MPICC" \
    CFLAGS="$HPC_OPT_FLAGS ${HPC_BLAS_CFLAGS:-}" LDFLAGS="-fopenmp" LIBS="-lm"
# configure's own BLAS search can pick the system OpenBLAS: force the stack's BLAS into the Makefile
sed -i "s|^BLAS_LIBS *=.*|BLAS_LIBS = $HPC_BLAS_LIBS|; s|^LIBS *=.*|LIBS = $HPC_BLAS_LIBS -lm|" Makefile
case "${HPC_BLAS_NAME:-}" in
    *openblas*) ;;
    *) if grep -q -- '-lopenblas' Makefile; then echo "xhpl would link system OpenBLAS" >&2; exit 1; fi ;;
esac
make -j"$HPC_JOBS"
make install
test -x "$HPC_INSTALL_DIR/bin/xhpl"
# Competition deliverables: the build script and what configure decided.
cp "$HPC_BENCH_DIR/build.sh" config.log Makefile "$HPC_INSTALL_DIR/"
hpc_build_info "hpl: 2.3 (netlib)"
