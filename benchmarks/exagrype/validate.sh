#!/bin/bash
# README: "Make sure the log ends with `terminated successfully`". Smoke runs (TIMEOUT) only need to have started.
if grep -q -i -E 'segmentation fault|terminate called|MPI_ABORT|assertion' stdout.txt stderr.txt 2>/dev/null; then
    grep -i -n -E 'segmentation fault|terminate called|MPI_ABORT|assertion' stdout.txt stderr.txt | head -n 5
    exit 1
fi
if [ -n "${HPC_ARG_TIMEOUT:-}" ]; then
    grep -q "SMOKE_TIMEOUT=1\|TERMINATED=1" stdout.txt || { echo "smoke run neither timed out cleanly nor finished"; exit 1; }
    echo "smoke run: started and ran without a crash (not a benchmark result)"
    exit 0
fi
grep -q "TERMINATED=1" stdout.txt || { echo "the log does not contain 'terminated successfully'"; tail -n 8 stdout.txt; exit 1; }
n=$(sed -n 's/^SNAPSHOT_FILES=//p' stdout.txt | tail -n1)
[ "${n:-0}" -ge 1 ] || { echo "no Peano patch files were written"; exit 1; }
echo "terminated successfully, patch files: $n"
exit 0
