#!/bin/bash
# AOCL archives ship an install.sh; -t = target dir, -i = integer width (lp64).
cd "$HPC_SRC_DIR" || exit 1
installer=$(find . -maxdepth 2 -name install.sh | head -n1)
test -n "$installer" || { echo "no install.sh in AOCL archive" >&2; exit 1; }
bash "$installer" -t "$HPC_PREFIX" -i lp64
# The installer nests <version>/<compiler>/ and makes lib/include symlinks there: link them at {prefix}.
cfg=$(find "$HPC_PREFIX" -maxdepth 4 -name amd-libs.cfg | head -n1)
test -n "$cfg" || { echo "amd-libs.cfg not found under $HPC_PREFIX" >&2; exit 1; }
nested=$(dirname "$cfg")
for d in lib include; do
    [ -e "$HPC_PREFIX/$d" ] || ln -s "$nested/$d" "$HPC_PREFIX/$d"
done
ls "$HPC_PREFIX/lib/" | grep -E 'blis|flame|fftw' | head -n 30
test -e "$HPC_PREFIX/lib/libblis-mt.so" || { echo "libblis-mt.so not found in $HPC_PREFIX/lib" >&2; exit 1; }
