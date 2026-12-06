#!/bin/bash
# Runs one ECsim-X case with the preset's rank count. cwd = $HPC_RUN_DIR.
#   CASE              two_stream | DoubleGEM | /path/to/case.inp (test case 3 when it is released)
#   XLEN, YLEN, ZLEN  rank layout; the product must equal the rank count. Default: all ranks along X.
#   NCYCLES           smoke tests only: fewer cycles. Never for a competition run.
# The rules allow changing ONLY XLEN/YLEN/ZLEN and the rank count; everything else in the input stays as shipped.
. "$HPC_BENCH_DIR/../_shared/lib.sh"
ranks=$(hpc_ranks)
case=${HPC_ARG_CASE:-two_stream}
if [ -f "$case" ]; then src="$case"; else src="$HPC_INSTALL_DIR/inputfiles/$case.inp"; fi
[ -f "$src" ] || { echo "no input file for CASE=$case ($src)" >&2; exit 2; }
inp=$(basename "$src")
cp "$src" "$inp.orig"
cp "$src" "$inp"

x=${HPC_ARG_XLEN:-$ranks} y=${HPC_ARG_YLEN:-1} z=${HPC_ARG_ZLEN:-1}
if [ $((x * y * z)) -ne "$ranks" ]; then
    echo "XLEN x YLEN x ZLEN = $x x $y x $z is not the $ranks ranks of this preset" >&2
    exit 2
fi
sed -i -E -e "s|^(XLEN[[:space:]]*=[[:space:]]*)[0-9]+|\1$x|" -e "s|^(YLEN[[:space:]]*=[[:space:]]*)[0-9]+|\1$y|" \
    -e "s|^(ZLEN[[:space:]]*=[[:space:]]*)[0-9]+|\1$z|" "$inp"
# the grid has to divide evenly across the ranks in every direction
check_div() {           # check_div <cells key> <subdomains>
    local cells
    cells=$(awk -v k="$1" '$1 == k {print $3; exit}' "$inp")
    if [ -n "$cells" ] && [ $((cells % $2)) -ne 0 ]; then
        echo "$1=$cells is not divisible by $2 subdomains" >&2
        exit 2
    fi
}
if [ -n "${HPC_ARG_NCYCLES:-}" ]; then
    echo "WARNING: ncycles overridden to $HPC_ARG_NCYCLES: smoke test, not a competition run"
    sed -i -E "s|^(ncycles[[:space:]]*=[[:space:]]*)[0-9]+|\\1$HPC_ARG_NCYCLES|" "$inp"
fi
check_div nxc "$x"
check_div nyc "$y"
check_div nzc "$z"
echo "--- changes against the shipped input (only XLEN/YLEN/ZLEN are allowed) ---"
diff "$inp.orig" "$inp"
# output directory named in the input file, relative to the run directory
save=$(awk '$1 == "SaveDirName" {print $3; exit}' "$inp")
save=${save:-data}
mkdir -p "$save"
echo "ECSIM case=$case ranks=$ranks layout=${x}x${y}x${z} output=$save"

export HPC_ARG_REPORT_BINDINGS=1
hpc_timed ECSIM hpc_mpirun "$HPC_INSTALL_DIR/bin/ECsim" "$inp"
rc=$?
find "$save" -maxdepth 1 -type f | head -n 30
exit $rc
