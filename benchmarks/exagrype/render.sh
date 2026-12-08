#!/bin/bash
# Convert the patch files of an ExaGRyPE run to VTK (.vtu + .pvd) with the converter shipped in Peano (README: Visualization).
#     bash benchmarks/exagrype/render.sh <result directory of a b2viz run> <stack name>
# Then open the .pvd in ParaView and use File -> Save Animation to produce the MP4 (manual: ParaView is not installed here).
set -euo pipefail
rdir=${1:?result directory}
stack=${2:?stack name}
inst="${HPC_WORK:?}/build/exagrype/$stack/install"
tree="$inst/Peano-Multinode"
cd "$rdir"
main=$(find . -maxdepth 2 -name 'solution-CCZ4.peano-patch-file' | head -n1)
[ -n "$main" ] || { echo "no solution-CCZ4.peano-patch-file under $rdir (run the b2viz executable: --arg BENCH=b2viz)"; exit 1; }
PYTHONPATH="$tree/python:$tree/src" "$inst/venv/bin/python" "$tree/src/peano4/api/visualisation/render.py" "$main" -j "$(nproc)"
find . -name '*.pvd' | head
