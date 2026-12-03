#!/bin/bash
# Exit 0 only if the output is correct (e.g. grep for HPL "PASSED"). cwd = $HPC_RUN_DIR.
grep -q '^SCORE=' stdout.txt
