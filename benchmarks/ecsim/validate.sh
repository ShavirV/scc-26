#!/bin/bash
# What can be checked without the organisers' reference output: the run finished, produced output files, and nothing but
# the rank layout differs from the shipped input. Agreement with the reference results is checked by the organisers.
fail=0
inp=$(find . -maxdepth 1 -name '*.inp' | head -n1)
[ -n "$inp" ] || { echo "no input file in the run directory"; exit 1; }
allowed='^(XLEN|YLEN|ZLEN)$'
if [ -n "${HPC_ARG_NCYCLES:-}" ]; then
    echo "NOTE: shortened smoke run (ncycles=$HPC_ARG_NCYCLES): not submittable"
    allowed='^(XLEN|YLEN|ZLEN|ncycles)$'
fi
bad=$(diff "$inp.orig" "$inp" | awk '/^[<>]/ {print $2}' | sort -u | grep -v -E "$allowed")
if [ -n "$bad" ]; then
    echo "input parameters other than XLEN/YLEN/ZLEN were changed: $bad"
    fail=1
fi
save=$(awk '$1 == "SaveDirName" {print $3; exit}' "$inp")
n=$(find "${save:-data}" -type f 2>/dev/null | wc -l)
echo "output files in ${save:-data}: $n"
[ "$n" -ge 1 ] || { echo "no output files were written"; fail=1; }
if grep -q -i -E 'segmentation fault|MPI_ABORT|[^a-z]nan[^a-z]' stdout.txt stderr.txt 2>/dev/null; then
    echo "errors or NaN in the output:"
    grep -i -n -E 'segmentation fault|MPI_ABORT|[^a-z]nan[^a-z]' stdout.txt stderr.txt | head -n 5
    fail=1
fi
ncycles=$(awk '$1 == "ncycles" {print $3; exit}' "$inp")
echo "cycles requested: $ncycles (compare with the last cycle printed in stdout.txt)"
tail -n 5 stdout.txt
exit $fail
