#!/bin/bash
# Nothing is compiled. The "build" records which MATLAB the nodes have, so a missing installation is reported at build
# time and not in the middle of a job. Installing MATLAB is install.sh (root, on every node, plus a manual licence step).
. "$HPC_BENCH_DIR/../_shared/lib.sh"
mkdir -p "$HPC_INSTALL_DIR"
matlab=${MATLAB_BIN:-/usr/local/MATLAB/R2026a/bin/matlab}
{
    echo "matlab: $matlab"
    if [ -x "$matlab" ]; then
        echo "present on $(hostname): yes"
        cat "$(dirname "$(dirname "$matlab")")/VersionInfo.xml" 2>/dev/null
    else
        echo "present on $(hostname): NO (run benchmarks/matlab/install.sh on every node, then activate the licence)"
    fi
} | tee "$HPC_INSTALL_DIR/matlab-info.txt"
