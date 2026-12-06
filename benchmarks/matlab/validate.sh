#!/bin/bash
# `matlab -batch` exits non-zero when the code throws, which already fails the run. Here: no licence or error text in
# the output. The challenge's own correctness criteria are not published yet.
if grep -q -i -E 'License checkout failed|License Manager Error|^Error using|^Error in' stdout.txt stderr.txt 2>/dev/null; then
    grep -i -n -E 'License checkout failed|License Manager Error|^Error using|^Error in' stdout.txt stderr.txt | head -n 5
    exit 1
fi
grep -q '^MATLAB_S=' stdout.txt || { echo "MATLAB did not finish"; exit 1; }
tail -n 5 stdout.txt
exit 0
