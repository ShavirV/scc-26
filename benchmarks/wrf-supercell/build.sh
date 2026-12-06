#!/bin/bash
# WRF v4.7.1, idealised supercell case (wrf.exe, ideal.exe): the build check and benchmark 2.
. "$HPC_BENCH_DIR/../_shared/lib.sh"
. "$HPC_BENCH_DIR/../_shared/wrf-build.sh"
wrf_build em_quarter_ss
