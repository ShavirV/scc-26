#!/bin/bash
# Competition rule: the output must say the result is VALID, and an official run lasts at least 1800 s.
if ! grep -q 'HPCG result is VALID' hpcg-summary.txt 2>/dev/null; then
    echo "no 'HPCG result is VALID' line in the HPCG report"
    exit 1
fi
grep -E 'Final Summary|Benchmark Time Summary::Total|Total memory used' hpcg-summary.txt
requested=${HPC_ARG_TIME:-1800}
if [ "$requested" -lt 1800 ]; then
    echo "NOTE: ${requested} s run: valid for tuning, NOT submittable (minimum 1800 s)"
elif grep -q 'Results are valid but execution time' hpcg-summary.txt; then
    echo "run was shorter than the official minimum"
    exit 1
fi
