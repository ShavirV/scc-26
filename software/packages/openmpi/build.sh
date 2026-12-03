#!/bin/bash
cd "$HPC_SRC_DIR" || exit 1
extra=()
[ "$HPC_OPT_SLURM" = "yes" ] && extra+=(--with-slurm)
./configure --prefix="$HPC_PREFIX" "${extra[@]}" \
    CFLAGS="$HPC_OPT_FLAGS" CXXFLAGS="$HPC_OPT_FLAGS" FCFLAGS="$HPC_OPT_FLAGS"
make -j"$HPC_JOBS"
make install
