#!/bin/bash
# Run one MATLAB function non-interactively, exactly in the form the organisers give:
#     matlab -nodisplay -batch "cd('<SCRIPT_DIR>'); <FUNCTION>(<ARGS>);"
#   SCRIPT_DIR  folder with the .m file (default: this benchmark directory, which holds scc_smoke.m)
#   FUNCTION    function or script name without .m          ARGS  argument list, e.g. "1000, 'fast'"
#   WORKERS     size of the parallel pool the code may open (exported as SCC_WORKERS; default: cores of the preset)
#   MATLAB_BIN  path of the matlab executable (default /usr/local/MATLAB/R2026a/bin/matlab)
# MATLAB uses its own threads and process pool; Slurm's cpuset keeps them on the allocated cores.
. "$HPC_BENCH_DIR/../_shared/lib.sh"
matlab=${HPC_ARG_MATLAB_BIN:-${MATLAB_BIN:-/usr/local/MATLAB/R2026a/bin/matlab}}
[ -x "$matlab" ] || { echo "MATLAB not found at $matlab on $(hostname): benchmarks/matlab/install.sh" >&2; exit 2; }
dir=${HPC_ARG_SCRIPT_DIR:-}
[ -n "$dir" ] || dir=$HPC_BENCH_DIR
fn=${HPC_ARG_FUNCTION:?give --arg FUNCTION=<name>}
export SCC_WORKERS=${HPC_ARG_WORKERS:-${HPC_CPUS_PER_TASK:-1}}
export SCC_RUN_DIR=$PWD
cmd="cd('$dir'); $fn(${HPC_ARG_ARGS:-});"
echo "launch: $matlab -nodisplay -batch \"$cmd\"   (SCC_WORKERS=$SCC_WORKERS)" | tee matlab-command.txt
hpc_timed MATLAB "$matlab" -nodisplay -batch "$cmd"
