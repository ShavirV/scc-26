#!/bin/bash
# Runs the unmodified io500.sh of the release (the rules require it) from $HPC_RUN_DIR.
# Only what the rules allow is changed: the ini path, the MPI launcher and its arguments, the two directories in the ini
# and (extend-only) the drop-caches command.
#   DATADIR   directory ON THE FILE SYSTEM UNDER TEST (shared, persistent, POSIX). Default: $HPC_WORK/io500-data (NFS /home)
#   DROP_ALL  1 (default) = also drop the page cache on every node of the job, not only where rank 0 runs
. "$HPC_BENCH_DIR/../_shared/lib.sh"
datadir=${HPC_ARG_DATADIR:-$HPC_WORK/io500-data}
mkdir -p "$datadir" results
echo "IO500_DATADIR=$datadir"
df -hT "$datadir" | tee datadir-filesystem.txt
findmnt -T "$datadir" -o TARGET,SOURCE,FSTYPE,OPTIONS | tee -a datadir-filesystem.txt

sed -e "s|^datadir = .*# EDIT ME|datadir = $datadir   # EDIT ME|" \
    -e "s|^resultdir = .*# EDIT ME|resultdir = $PWD/results   # EDIT ME|" \
    "$HPC_BENCH_DIR/config-scc26.ini" > config-scc26.ini

if [ "${HPC_ARG_DROP_ALL:-1}" = "1" ] && [ -n "${SLURM_JOB_NODELIST:-}" ]; then
    # extend-only: the organisers' command stays first, then the same on every node of the job (clients and server)
    cat > drop-caches-all.sh <<EOF
#!/bin/bash
for h in \$(scontrol show hostnames "$SLURM_JOB_NODELIST"); do
    ssh -o BatchMode=yes "\$h" 'sync; sudo -n bash -c "echo 3 > /proc/sys/vm/drop_caches"' &
done
wait
EOF
    chmod +x drop-caches-all.sh
    sed -i "s|^\(drop-caches-cmd = .*drop_caches\"\)\( *# EDIT ME.*\)|\1 \&\& $PWD/drop-caches-all.sh\2|" config-scc26.ini
fi

cp "$HPC_INSTALL_DIR/io500/io500.sh" io500.sh
ln -sf "$HPC_INSTALL_DIR/io500/io500" io500          # io500.sh starts \$PWD/io500
sed -i -e "s|^io500_mpirun=.*|io500_mpirun=\"${MPIRUN:-mpirun}\"|" \
       -e "s|^io500_mpiargs=.*|io500_mpiargs=\"$(hpc_mpi_args)\"|" io500.sh
grep -E '^io500_(mpirun|mpiargs)=' io500.sh
diff <(sed 's/#.*//' "$HPC_BENCH_DIR/config-scc26.ini") <(sed 's/#.*//' config-scc26.ini) > config-changes.diff
echo "--- changes to the organisers' ini (must only touch EDIT ME fields) ---"
cat config-changes.diff

bash ./io500.sh "$PWD/config-scc26.ini"
rc=$?
ls -1 results/*.tgz results 2>/dev/null
exit $rc
