#!/bin/bash
# Build every stack that is meant to exist on the cluster, one stack at a time, and keep going when one fails.
# Run on the head node as the build user (teamlead):   scripts/build-all-stacks.sh [-j N] [stack ...]
# Already-built components are skipped (stamps), so re-running only retries what failed.
# Vendor stacks (AOCL/AOCC) need licence-gated archives in $HPC_ROOT/cache/vendor: they fail with a clear message until supplied.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
hpc=./bin/hpc

jobs=()
if [ "${1:-}" = "-j" ]; then jobs=(-j "${2:?-j needs a number}"); shift 2; fi

if [ "$#" -gt 0 ]; then
    stacks=("$@")
else
    stacks=(
        os-gcc14-openblas            # single node, no MPI
        os-gcc14-ompi5-openblas      # MPI + OpenBLAS (mpi-pingpong, HPL)
        os-gcc14-ompi5-specfem       # SPECFEM3D
        os-gcc14-ompi5-apps          # HDF5, NetCDF, PETSc, H5hut
        os-gcc14-ompi5-sysopenblas   # distribution OpenBLAS comparison
        os-gcc14-ompi5-blis          # BLIS comparison
        vendor-gcc14-ompi5-aocl      # AOCL (needs vendor archive)
        vendor-aocc5-ompi5-aocl      # AOCC + AOCL (needs vendor archive)
        vendor-aocc5-ompi5-hpcg      # HPCG with AOCC
    )
fi

"$hpc" sw check || exit 1
ok=(); failed=()
for s in "${stacks[@]}"; do
    echo "=================== $s ==================="
    if "$hpc" sw build --stack "$s" --trust-first-use "${jobs[@]}"; then ok+=("$s"); else failed+=("$s"); fi
done
echo
echo "built:  ${ok[*]:-none}"
echo "failed: ${failed[*]:-none}   (logs: \$HPC_ROOT/sw/.logs/)"
[ "${#failed[@]}" -eq 0 ]
