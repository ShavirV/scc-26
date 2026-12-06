#!/bin/bash
# 1. the run completed; 2. grid, time step, period and physics are the organisers'; 3. diffwrf.py against NCAR's GNU
# reference ran. The pass/fail limits of diffwrf.py are the table in the case README (not machine-readable): the
# output is saved in diffwrf.txt and MUST be compared with that table before a result is submitted.
tail -n 5 rsl.error.0000 | grep -q 'SUCCESS COMPLETE WRF' || { echo "no 'SUCCESS COMPLETE WRF' in rsl.error.0000"; exit 1; }
# only layout / tiling / quilting keys may differ from the organisers' namelist
bad=$(diff <(sed 's/[[:space:]]//g' namelist.input.organisers) <(sed 's/[[:space:]]//g' namelist.input) | grep '^[<>]' \
      | grep -v -E '^[<>](nproc_x|nproc_y|numtiles|nio_groups|nio_tasks_per_group|tile_sz_x|tile_sz_y)=' || true)
if [ -n "${HPC_ARG_RUN_MINUTES:-}" ]; then
    echo "NOTE: shortened smoke run: not comparable with the reference, not submittable"
    exit 0
fi
[ -z "$bad" ] || { echo "namelist differs from the organisers' beyond layout/tiling/IO:"; echo "$bad"; exit 1; }
steps=$(sed -n 's/^STEPS=//p' stdout.txt | tail -n1)
[ "${steps:-0}" -ge 599 ] || { echo "only ${steps:-0} timed steps (expected 600 less the first)"; exit 1; }
out=wrfout_d01_2019-11-27_00:00:00
[ -f "$out" ] || { echo "$out missing"; exit 1; }
if [ "${HPC_ARG_SKIP_DIFF:-0}" = "1" ]; then
    echo "NOTE: SKIP_DIFF=1: correctness NOT checked, tuning run only"
    exit 0
fi
py=${HPC_ARG_PYTHON:-$HPC_ROOT/cache/venv/wrf/bin/python}
if [ ! -x "$py" ] || [ ! -f diffwrf.py ] || [ ! -e "$out.gnu" ]; then
    echo "cannot check correctness: need $py (prepare-input.sh), diffwrf.py and $out.gnu from the case"
    exit 1
fi
mkdir -p diffwrf
( cd diffwrf && "$py" ../diffwrf.py "../$out.gnu" "../$out" ) > diffwrf.txt 2>&1 || { tail -n 20 diffwrf.txt; echo "diffwrf.py failed"; exit 1; }
cat diffwrf.txt
echo "CHECK BY EYE: averages about zero, standard deviations no larger than the table in the case README"
"$py" "$HPC_BENCH_DIR/viz.py" "$out" && echo "visualisation: conus12km.png"
exit 0
