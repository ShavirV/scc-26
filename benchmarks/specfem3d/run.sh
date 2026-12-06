#!/bin/bash
# Stages the Orkney case in $HPC_RUN_DIR and runs mesher -> database generation -> solver, timing each.
#   MODE       baseline | heavy   (heavy applies exactly the edits listed in the organisers' README, stage 3)
#   NPROC_XI, NPROC_ETA   MPI decomposition; their product must equal the rank count of the preset
#   CASE_DIR   directory holding DATA/ (default: the copy in this benchmark directory; use the USB copy on the day)
#   NSTEP      smoke tests only: fewer time steps. Never set it for a competition run.
#   SMOKE_NEX  smoke tests only: "<NEX_XI>x<NEX_ETA>" coarser mesh (the real mesh needs about 3 GB per rank at 4 ranks)
. "$HPC_BENCH_DIR/../_shared/lib.sh"
ranks=$(hpc_ranks)
xi=${HPC_ARG_NPROC_XI:?} eta=${HPC_ARG_NPROC_ETA:?}
if [ $((xi * eta)) -ne "$ranks" ]; then
    echo "NPROC_XI x NPROC_ETA = $xi x $eta is not the $ranks ranks of this preset" >&2
    exit 2
fi
case_dir=${HPC_ARG_CASE_DIR:-$HPC_BENCH_DIR/orkney}
mode=${HPC_ARG_MODE:-baseline}
rm -rf DATA OUTPUT_FILES DATABASES_MPI bin
cp -R "$case_dir/DATA" DATA
cp -R "$case_dir/DATA" DATA_baseline
mkdir -p OUTPUT_FILES DATABASES_MPI
ln -s "$HPC_INSTALL_DIR/bin" bin

setpar() {              # setpar <file> <key> <value>: replace the value, keep the layout
    grep -q -E "^$2[[:space:]]*=" "$1" || { echo "key $2 not found in $1" >&2; exit 3; }
    sed -i -E "s|^($2[[:space:]]*=[[:space:]]*)[^#[:space:]]+|\1$3|" "$1"
}
# set_nex <NEX_XI> <NEX_ETA>: horizontal element counts, and the five region lines under NREGIONS that span them
# (the vertical bounds and material ids of those lines are kept)
set_nex() {
    setpar "$mesh" NEX_XI "$1"
    setpar "$mesh" NEX_ETA "$2"
    sed -i -E "s/^1[[:space:]]+144[[:space:]]+1[[:space:]]+96([[:space:]]+[0-9]+[[:space:]]+[0-9]+[[:space:]]+[0-9]+[[:space:]]*)\$/1  $1  1  $2\\1/" "$mesh"
    [ "$(grep -c -E "^1[[:space:]]+$1[[:space:]]+1[[:space:]]+$2[[:space:]]" "$mesh")" -eq 5 ] || { echo "region lines not rewritten" >&2; exit 3; }
}
par=DATA/Par_file
mesh=DATA/meshfem3D_files/Mesh_Par_file
setpar $par NPROC "$ranks"
setpar $mesh NPROC_XI "$xi"
setpar $mesh NPROC_ETA "$eta"
if [ "$mode" = "heavy" ]; then
    setpar $par NSTEP 6000
    setpar $par DT 0.00275
    setpar $par MOVIE_SURFACE .false.
    setpar $par CREATE_SHAKEMAP .false.
    set_nex 288 192
elif [ "$mode" != "baseline" ]; then
    echo "MODE must be baseline or heavy" >&2
    exit 2
fi
if [ -n "${HPC_ARG_SMOKE_NEX:-}" ]; then
    echo "WARNING: mesh coarsened to $HPC_ARG_SMOKE_NEX elements: this is a smoke test, not a competition run"
    set_nex "${HPC_ARG_SMOKE_NEX%x*}" "${HPC_ARG_SMOKE_NEX#*x}"
fi
if [ -n "${HPC_ARG_NSTEP:-}" ]; then
    echo "WARNING: NSTEP overridden to $HPC_ARG_NSTEP: this is a smoke test, not a competition run"
    setpar $par NSTEP "$HPC_ARG_NSTEP"
fi
echo "--- changes against the organisers' DATA ---"
diff -r DATA_baseline DATA
echo "SPECFEM mode=$mode ranks=$ranks decomposition=${xi}x${eta}"

t0=$(date +%s.%N)
hpc_timed MESHER hpc_mpirun ./bin/xmeshfem3D || exit 10
hpc_timed DATABASES hpc_mpirun ./bin/xgenerate_databases || exit 11
grep -h 'Maximum suggested time step' OUTPUT_FILES/output_generate_databases.txt OUTPUT_FILES/output_meshfem3D.txt 2>/dev/null
hpc_timed SOLVER hpc_mpirun ./bin/xspecfem3D || exit 12
awk -v a="$t0" -v b="$(date +%s.%N)" 'BEGIN {printf "TOTAL_S=%.3f\n", b - a}'
ls -la OUTPUT_FILES/seismograms.h5 OUTPUT_FILES/movie_surface.* OUTPUT_FILES/shakemap.* 2>/dev/null
# DATABASES_MPI is large and can be regenerated: drop it so result directories stay small
[ "${HPC_ARG_KEEP_DATABASES:-0}" = "1" ] || rm -rf DATABASES_MPI
exit 0
