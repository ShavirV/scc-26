#!/bin/bash
cd "$HPC_SRC_DIR" || exit 1
./configure --prefix="$HPC_PREFIX" -t "$HPC_OPT_THREADING" --enable-cblas "$HPC_OPT_CONFIG"
make -j"$HPC_JOBS"
make install
