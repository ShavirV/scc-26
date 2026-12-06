#!/bin/bash
# BENCH=verify | b1 | b2 selects the executable generated at build time; the preset selects ranks and threads.
#   PLACES   OMP_PLACES (default cores)        BIND   OMP_PROC_BIND (default close)
# Output: RUN_S (wall time of the solver), MAX_RSS_PER_NODE_GB (largest resident set summed per node: the "RAM usage per
# node" column of the submission table), solution/ with the Peano patch files (render.sh converts them for ParaView).
. "$HPC_BENCH_DIR/../_shared/lib.sh"
bench=${HPC_ARG_BENCH:?}
exe=$(cat "$HPC_INSTALL_DIR/EXECUTABLE-$bench" 2>/dev/null)
[ -x "$exe" ] || { echo "no executable recorded for '$bench' (build log: $HPC_BUILD_DIR/build.log)" >&2; exit 2; }
hpc_thread_env
export OMP_PLACES=${HPC_ARG_PLACES:-cores} OMP_PROC_BIND=${HPC_ARG_BIND:-close}
ranks=$(hpc_ranks)
# every process reports its peak memory into rss/<host>.<pid>; summed per host below
mkdir -p rss
cat > rss-wrap.sh <<'W'
#!/bin/bash
/usr/bin/time -f '%M' -o "rss/$(hostname).$$" "$@"
W
chmod +x rss-wrap.sh
wrap=()
[ -x /usr/bin/time ] && wrap=("$PWD/rss-wrap.sh")
echo "bench=$bench exe=$exe ranks=$ranks threads/rank=$OMP_NUM_THREADS OMP_PLACES=$OMP_PLACES OMP_PROC_BIND=$OMP_PROC_BIND"
cat "$(dirname "$exe")/GENERATE-COMMAND.txt"
if [ "$bench" = "b2" ]; then
    fwd=()
    [ "${HPC_MPI_NAME:-openmpi}" = "openmpi" ] && fwd=(-x OMP_NUM_THREADS -x OMP_PLACES -x OMP_PROC_BIND)
    echo "launch: ${MPIRUN:-mpirun} $(hpc_mpi_args) ${fwd[*]} $exe" | tee mpirun-command.txt
    # shellcheck disable=SC2046
    hpc_timed RUN "${MPIRUN:-mpirun}" $(hpc_mpi_args) "${fwd[@]}" "${wrap[@]}" "$exe"
    rc=$?
else
    [ "$ranks" -eq 1 ] || { echo "$bench is a single-process benchmark: use a preset with one task" >&2; exit 2; }
    echo "launch: OMP_NUM_THREADS=$OMP_NUM_THREADS OMP_PROC_BIND=$OMP_PROC_BIND OMP_PLACES=$OMP_PLACES $exe" | tee mpirun-command.txt
    hpc_timed RUN "${wrap[@]}" "$exe"
    rc=$?
fi
cat rss/* > /dev/null 2>&1 && for f in rss/*; do echo "$(basename "$f" | sed 's/\.[0-9]*$//') $(cat "$f")"; done \
    | awk '{kb[$1] += $2} END {for (h in kb) if (kb[h] > m) m = kb[h]; printf "MAX_RSS_PER_NODE_GB=%.2f\n", m / 1048576}'
echo "SNAPSHOT_FILES=$(find . -maxdepth 2 -name '*.peano-patch-file' | wc -l)"
du -sh solution 2>/dev/null
exit $rc
