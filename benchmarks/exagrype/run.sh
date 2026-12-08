#!/bin/bash
# ExaGRyPE CCZ4 gauge wave (Benchmark 2). The preset selects ranks and threads; BENCH=b2 (default) or b2viz (end time 3.0,
# for the visualisation). Output: RUN_S (wall time of the run), MAX_RSS_PER_NODE_GB (largest resident set summed per node:
# the "RAM usage per node" column), TERMINATED=1 when the log ends with "terminated successfully", solution*/ patch files.
#   --arg TIMEOUT=<s>   stop after <s> seconds (smoke test: proves the build starts time stepping; not a result)
#   --arg PLACES=cores|threads, --arg BIND=close|spread   OMP_PLACES / OMP_PROC_BIND
. "$HPC_BENCH_DIR/../_shared/lib.sh"
bench=${HPC_ARG_BENCH:-b2}
exe=$(cat "$HPC_INSTALL_DIR/EXECUTABLE-$bench" 2>/dev/null)
[ -x "$exe" ] || { echo "no executable recorded for '$bench' (build log: $HPC_BUILD_DIR/build.log)" >&2; exit 2; }
hpc_thread_env
export OMP_PLACES=${HPC_ARG_PLACES:-cores} OMP_PROC_BIND=${HPC_ARG_BIND:-close}
ranks=$(hpc_ranks)
mkdir -p rss
mkdir -p solution            # Peano writes patch files into ./solution/ and does not create it (see exahype2/run.sh)
cat > rss-wrap.sh <<'W'
#!/bin/bash
/usr/bin/time -f '%M' -o "rss/$(hostname).$$" "$@"
W
chmod +x rss-wrap.sh
wrap=()
[ -x /usr/bin/time ] && wrap=("$PWD/rss-wrap.sh")
lim=()
[ -n "${HPC_ARG_TIMEOUT:-}" ] && lim=(timeout "$HPC_ARG_TIMEOUT")
echo "bench=$bench exe=$exe ranks=$ranks ranks/node=${HPC_NTASKS_PER_NODE:-1} threads/rank=$OMP_NUM_THREADS OMP_PLACES=$OMP_PLACES OMP_PROC_BIND=$OMP_PROC_BIND"
cat "$(dirname "$exe")/GENERATE-COMMAND.txt" 2>/dev/null
fwd=()
[ "${HPC_MPI_NAME:-openmpi}" = "openmpi" ] && fwd=(-x OMP_NUM_THREADS -x OMP_PLACES -x OMP_PROC_BIND)
echo "launch: ${MPIRUN:-mpirun} $(hpc_mpi_args) ${fwd[*]} $exe" | tee mpirun-command.txt
# shellcheck disable=SC2046
hpc_timed RUN "${lim[@]}" "${MPIRUN:-mpirun}" $(hpc_mpi_args) "${fwd[@]}" "${wrap[@]}" "$exe"
rc=$?
if [ "$rc" -eq 124 ] && [ -n "${HPC_ARG_TIMEOUT:-}" ]; then
    echo "SMOKE_TIMEOUT=1 (stopped after ${HPC_ARG_TIMEOUT} s as requested)"
    rc=0
fi
# per-node memory: every process wrote its peak RSS (kB) to rss/<host>.<pid>; sum per host, report the largest
for f in rss/*; do [ -f "$f" ] && echo "$(basename "$f" | sed 's/\.[0-9]*$//') $(cat "$f")"; done \
    | awk '{kb[$1] += $2} END {for (h in kb) if (kb[h] > m) m = kb[h]; printf "MAX_RSS_PER_NODE_GB=%.2f\n", m / 1048576}'
grep -q "terminated successfully" stdout.txt 2>/dev/null && echo "TERMINATED=1"
echo "SNAPSHOT_FILES=$(find . -maxdepth 2 -name '*.peano-patch-file' | wc -l)"
du -sh solution* 2>/dev/null
exit $rc
