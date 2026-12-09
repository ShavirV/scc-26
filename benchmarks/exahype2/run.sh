#!/bin/bash
# BENCH=verify | b1 selects the executable generated at build time; the preset selects the thread count (one process).
# Benchmark 2 (MPI) is the benchmark `exagrype`.
#   PLACES   OMP_PLACES (default cores)        BIND   OMP_PROC_BIND (default close)
# Output: RUN_S (wall time), MAX_RSS_PER_NODE_GB (peak resident memory of the process: the "RAM usage per node" column),
# SNAPSHOT_FILES, solution/ with the Peano patch files (render.sh converts them for ParaView).
. "$HPC_BENCH_DIR/../_shared/lib.sh"
bench=${HPC_ARG_BENCH:?}
[ "$bench" != "b2" ] || { echo "Benchmark 2 is the benchmark 'exagrype'" >&2; exit 2; }
exe=$(cat "$HPC_INSTALL_DIR/EXECUTABLE-$bench" 2>/dev/null)
[ -x "$exe" ] || { echo "no executable recorded for '$bench' (build log: $HPC_BUILD_DIR/build.log)" >&2; exit 2; }
hpc_thread_env
export OMP_PLACES=${HPC_ARG_PLACES:-cores} OMP_PROC_BIND=${HPC_ARG_BIND:-close}
[ "$(hpc_ranks)" -eq 1 ] || { echo "$bench is a single-process benchmark: use a preset with one task" >&2; exit 2; }
mkdir -p rss
# Peano writes its patch files into ./solution/ but does not create it: without it the first snapshot fails with
# "have not been able to open file solution/solution-Acoustic.peano-patch-file" and the run aborts after a second.
mkdir -p solution
cat > rss-wrap.sh <<'W'
#!/bin/bash
/usr/bin/time -f '%M' -o "rss/$(hostname).$$" "$@"
W
chmod +x rss-wrap.sh
wrap=()
[ -x /usr/bin/time ] && wrap=("$PWD/rss-wrap.sh")
echo "bench=$bench exe=$exe threads=$OMP_NUM_THREADS OMP_PLACES=$OMP_PLACES OMP_PROC_BIND=$OMP_PROC_BIND"
cat "$(dirname "$exe")/GENERATE-COMMAND.txt" 2>/dev/null
echo "launch: OMP_NUM_THREADS=$OMP_NUM_THREADS OMP_PROC_BIND=$OMP_PROC_BIND OMP_PLACES=$OMP_PLACES $exe" | tee command.txt
hpc_timed RUN "${wrap[@]}" "$exe"
rc=$?
for f in rss/*; do [ -f "$f" ] && echo "$(basename "$f" | sed 's/\.[0-9]*$//') $(cat "$f")"; done \
    | awk '{kb[$1] += $2} END {for (h in kb) if (kb[h] > m) m = kb[h]; printf "MAX_RSS_PER_NODE_GB=%.2f\n", m / 1048576}'
echo "SNAPSHOT_FILES=$(find . -maxdepth 2 -name '*.peano-patch-file' | wc -l)"
du -sh solution 2>/dev/null
exit $rc
