#!/bin/bash
cd "$HPC_SRC_DIR" || exit 1
# shellcheck source=detect-target.sh
. "$HPC_RECIPE_DIR/detect-target.sh"

target="$HPC_OPT_TARGET"
if [ "$target" = "auto" ]; then
    target=$(hpc_openblas_detect_target)
fi
echo "OpenBLAS: TARGET=$target (option target=$HPC_OPT_TARGET), host: $(grep -m1 'model name' /proc/cpuinfo || echo unknown)"

# GEMM_MULTITHREAD_THRESHOLD is normally defined by Makefile.system; pass it explicitly (4 is the upstream default)
# so interface/gemm.c always sees it. NUM_THREADS=32 = 16 cores x 2 threads on the EPYC 9135 nodes.
args=(PREFIX="$HPC_PREFIX" NUM_THREADS=32 NO_STATIC=0 TARGET="$target" DYNAMIC_ARCH=0
      GEMM_MULTITHREAD_THRESHOLD=4 CC="${CC:-gcc}" HOSTCC="${HOSTCC:-gcc}")
[ "$HPC_OPT_THREADING" = "openmp" ] && args+=(USE_OPENMP=1) || args+=(USE_THREAD=1)
if [ "$HPC_OPT_FORTRAN" = "no" ]; then
    args+=(NOFORTRAN=1 C_LAPACK=1)
else
    args+=(FC="${FC:-gfortran}")
fi
echo "make args: ${args[*]}"
make -j"$HPC_JOBS" "${args[@]}"
make "${args[@]}" install
