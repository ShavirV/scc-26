#!/bin/bash
# Convert the Peano patch files of one run to VTK (.vtu + .pvd) for ParaView, with the converter shipped in Peano.
#     bash benchmarks/exahype2/render.sh <result directory> <stack>
# Then open the .pvd in ParaView and use File -> Save Animation to produce the MP4 (manual step; ParaView is not
# installed by this repository: use a laptop, or build a headless ParaView + pvserver).
set -euo pipefail
rdir=${1:?result directory}
stack=${2:?stack name}
inst="${HPC_WORK:?}/build/exahype2/$stack/install"
tree="$inst/Peano"
cd "$rdir"
main=$(find . -maxdepth 2 -name 'solution*.peano-patch-file' ! -name '*-tree-*' | head -n1)
[ -n "$main" ] || { echo "no solution.peano-patch-file under $rdir"; exit 1; }
PYTHONPATH="$tree/python:$tree/src" "$inst/venv/bin/python" -m tarch.plotter.api.render "$main" --filter-fine-grid --split-unknowns -j "$(nproc)"
find . -name '*.pvd' | head
