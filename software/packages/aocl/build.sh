#!/bin/bash
# AOCL archives ship an install.sh; -t = target dir, -i = integer width (lp64).
cd "$HPC_SRC_DIR" || exit 1
installer=$(find . -maxdepth 2 -name install.sh | head -n1)
test -n "$installer" || { echo "no install.sh in AOCL archive" >&2; exit 1; }
bash "$installer" -t "$HPC_PREFIX" -i lp64
# The installer nests a versioned directory; flatten it so {prefix}/lib and {prefix}/include exist.
nested=$(find "$HPC_PREFIX" -maxdepth 2 -type d -name 'lib' -printf '%h\n' | head -n1)
if [ -n "$nested" ] && [ "$nested" != "$HPC_PREFIX" ]; then
    cp -a "$nested"/. "$HPC_PREFIX"/
fi
test -d "$HPC_PREFIX/lib" || { echo "AOCL layout unexpected under $HPC_PREFIX" >&2; exit 1; }
