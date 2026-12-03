#!/bin/bash
# Exit 0 only if the run is correct. Runs in $HPC_RUN_DIR after run.sh.
grep -q '^CHECK PASSED' stdout.txt
