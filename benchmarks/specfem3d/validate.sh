#!/bin/bash
# The solver must have completed every time step and written the HDF5 seismograms; only the allowed parameters may differ
# from the organisers' DATA; for the heavy run DT must stay below the CFL limit the database generator reports.
fail=0
out=OUTPUT_FILES/output_solver.txt
if ! grep -q 'End of the simulation' "$out" 2>/dev/null; then
    echo "solver did not reach 'End of the simulation'"
    fail=1
fi
nstep=$(awk '/^NSTEP[[:space:]]*=/ {print $3}' DATA/Par_file)
if ! grep -q -E "Time step #[[:space:]]+$nstep\b" "$out" 2>/dev/null; then
    echo "last time step ($nstep) not reported in $out"
    fail=1
fi
[ -s OUTPUT_FILES/seismograms.h5 ] || { echo "OUTPUT_FILES/seismograms.h5 missing"; fail=1; }
if grep -q -i -E 'NaN|blew up|unstable' "$out" 2>/dev/null; then
    echo "solver reports an unstable simulation"
    fail=1
fi

# Parameters that may differ from the organisers' files
allowed='^(NPROC|NPROC_XI|NPROC_ETA)$'
[ "${HPC_ARG_MODE:-baseline}" = "heavy" ] && allowed='^(NPROC|NPROC_XI|NPROC_ETA|NSTEP|DT|MOVIE_SURFACE|CREATE_SHAKEMAP|NEX_XI|NEX_ETA)$'
changed=$(diff -r DATA_baseline DATA | awk '/^[<>]/ && $2 ~ /^[A-Z_]+$/ && $3 == "=" {print $2}' | sort -u)
for k in $changed; do
    if ! echo "$k" | grep -q -E "$allowed"; then
        if [ "$k" = "NSTEP" ] && [ -n "${HPC_ARG_NSTEP:-}" ]; then
            echo "NOTE: NSTEP overridden (smoke test): not a competition result"
        elif [ -n "${HPC_ARG_SMOKE_NEX:-}" ] && { [ "$k" = "NEX_XI" ] || [ "$k" = "NEX_ETA" ]; }; then
            echo "NOTE: $k coarsened (smoke test): not a competition result"
        else
            echo "parameter $k was changed but is not allowed to change in ${HPC_ARG_MODE:-baseline} mode"
            fail=1
        fi
    fi
done
for f in CMTSOLUTION STATIONS meshfem3D_files/interfaces.dat; do
    cmp -s "DATA_baseline/$f" "DATA/$f" || { echo "$f was modified"; fail=1; }
done

if [ "${HPC_ARG_MODE:-baseline}" = "heavy" ]; then
    lim=$(grep -h 'Maximum suggested time step' OUTPUT_FILES/output_generate_databases.txt | tail -n1 | awk '{print $NF}')
    dt=$(awk '/^DT[[:space:]]*=/ {print $3}' DATA/Par_file)
    echo "heavy run: DT=$dt, maximum suggested time step=$lim (README expects about 3.6e-3)"
    awk -v dt="$dt" -v lim="$lim" 'BEGIN {exit !(lim + 0 > 0 && dt + 0 < lim + 0)}' || { echo "DT is not below the suggested limit"; fail=1; }
fi
grep -E 'Total elapsed time|End of the simulation' "$out" 2>/dev/null
exit $fail
