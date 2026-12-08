#!/bin/bash
# The README's success criterion: the run terminates cleanly at the configured end time and writes patch files into
# solution/. No reference solution is published, so numerical agreement cannot be checked here.
n=$(sed -n 's/^SNAPSHOT_FILES=//p' stdout.txt | tail -n1)
[ "${n:-0}" -ge 1 ] || { echo "no Peano patch files were written"; exit 1; }
# Peano's own log lines have the form "<n> <hh:mm:ss> rank:<r> core:<c> error <where> <message>"
if grep -q -E 'rank:[0-9]+ +core:[0-9]+ +error ' stdout.txt stderr.txt 2>/dev/null; then
    echo "Peano logged errors:"; grep -h -E 'rank:[0-9]+ +core:[0-9]+ +error ' stdout.txt stderr.txt | head -n 3
    exit 1
fi
if grep -q -i -E 'segmentation fault|terminate called|MPI_ABORT|assertion' stdout.txt stderr.txt 2>/dev/null; then
    grep -i -n -E 'segmentation fault|terminate called|MPI_ABORT|assertion' stdout.txt stderr.txt | head -n 5
    exit 1
fi
if grep -q -i -E '(^|[^a-z])(nan|inf)([^a-z]|$)' stdout.txt; then
    echo "WARNING: NaN/Inf appears in the log:"; grep -i -n -E '(^|[^a-z])(nan|inf)([^a-z]|$)' stdout.txt | head -n 3
    exit 1
fi
echo "patch files: $n; last lines of the log:"
tail -n 5 stdout.txt
echo "NOTE: check in the log that the final time step reaches the configured end time (3.0 for B1, 5.0 for B2)"
exit 0
