#!/bin/bash
# Competition rule: the run only counts if the residual check says PASSED. A fast run that fails scores zero.
if grep -q 'FAILED' HPL.out; then
    echo "residual check FAILED"
    exit 1
fi
passed=$(grep -c 'PASSED' HPL.out)
echo "residual checks passed: $passed"
grep -E '^W[RC]|\|\|Ax-b\|\|' HPL.out
[ "$passed" -ge 1 ]
