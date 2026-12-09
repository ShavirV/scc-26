#!/bin/bash
# 1. the run completed and wrote wrfout; 2. for SIZE=scaled the namelist is the stock one plus exactly the six
# prescribed edits (layout/tiling/IO keys excepted); 3. the step count matches; 4. compare.py against a reference
# file when one is given (--arg REFERENCE=<wrfout>). The organisers have not said where the reference comes from.
tail -n 5 rsl.error.0000 | grep -q 'SUCCESS COMPLETE WRF' || { echo "no 'SUCCESS COMPLETE WRF' in rsl.error.0000"; exit 1; }
out=wrfout_d01_0001-01-01_00:00:00
[ -f "$out" ] || { echo "$out missing"; exit 1; }
strip() { sed 's/[[:space:]]//g' "$1"; }
changed=$(diff <(strip namelist.input.stock) <(strip namelist.input) | sed -n 's/^> //p' \
          | grep -v -E '^(nproc_x|nproc_y|numtiles|nio_groups|nio_tasks_per_group|tile_sz_x|tile_sz_y)=' | cut -d= -f1 | sort | tr '\n' ' ')
size=${HPC_ARG_SIZE:-stock}
if [ -n "${HPC_ARG_RUN_MINUTES:-}" ]; then
    echo "NOTE: shortened run: not submittable"
    exit 0
fi
if [ "$size" = "scaled" ]; then
    want="dx dy e_sn e_we run_minutes time_step time_step_fract_den time_step_fract_num "
    [ "$changed" = "$want" ] || { echo "namelist edits are '$changed', expected exactly '$want'"; exit 1; }
    grep -q -E '^[[:space:]]*e_we[[:space:]]*=[[:space:]]*657,[[:space:]]*43,' namelist.input || { echo "e_we: only the first value may change"; exit 1; }
    expect=9599
else
    [ -z "$changed" ] || { echo "stock build check must not change the namelist (changed: $changed)"; exit 1; }
    expect=299
fi
steps=$(sed -n 's/^STEPS=//p' stdout.txt | tail -n1)
[ "${steps:-0}" -ge "$expect" ] || { echo "only ${steps:-0} timed steps, expected at least $expect"; exit 1; }
py=${HPC_ARG_PYTHON:-$HPC_ROOT/cache/venv/wrf/bin/python}
if [ -n "${HPC_ARG_REFERENCE:-}" ]; then
    [ -x "$py" ] || { echo "no python environment at $py (benchmarks/wrf-conus12km/prepare-input.sh creates it)"; exit 1; }
    "$py" "$HPC_BENCH_DIR/compare.py" "$HPC_ARG_REFERENCE" "$out" | tee compare.txt || { echo "compare.py failed"; exit 1; }
    echo "CHECK BY EYE: averages about zero, standard deviations 'within a reasonable range' (no numeric limit published)"
else
    echo "NOTE: no REFERENCE given: correctness against a reference NOT checked"
fi
[ -x "$py" ] && "$py" "$HPC_BENCH_DIR/vizqss.py" "$out" && echo "visualisation: supercell.png"
exit 0
