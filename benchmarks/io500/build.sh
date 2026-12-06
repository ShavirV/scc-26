#!/bin/bash
# IO500 at the tag the organisers require. prepare.sh downloads pinned IOR/mdtest and pfind commits from GitHub and
# builds everything with the stack's mpicc: internet is needed on the build host. No source is modified.
. "$HPC_BENCH_DIR/../_shared/lib.sh"
rm -rf "$HPC_INSTALL_DIR"
hpc_git_checkout https://github.com/IO500/io500.git io500-isc26_v2 "$HPC_INSTALL_DIR/io500"
cd "$HPC_INSTALL_DIR/io500" || exit 1
CC="$MPICC" NPROC="$HPC_JOBS" ./prepare.sh
test -x io500 && test -x bin/ior && test -x bin/mdtest
# the framework's link check looks at <install>/bin
mkdir -p "$HPC_INSTALL_DIR/bin"
ln -sf "$HPC_INSTALL_DIR/io500/io500" "$HPC_INSTALL_DIR/bin/io500"
hpc_build_info "io500: tag io500-isc26_v2 ($(git rev-parse HEAD))"
