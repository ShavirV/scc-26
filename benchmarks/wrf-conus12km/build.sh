#!/bin/bash
# WRF v4.7.1, real-data case (wrf.exe, real.exe, ndown.exe, tc.exe). All logic is shared with wrf-supercell.
. "$HPC_BENCH_DIR/../_shared/lib.sh"
. "$HPC_BENCH_DIR/../_shared/wrf-build.sh"
wrf_build em_real
