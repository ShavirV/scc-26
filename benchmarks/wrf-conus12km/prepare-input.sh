#!/bin/bash
# One-off, on the head node (needs internet): the NCAR CONUS 12 km case (about 3 GB) and the Python environment for
# diffwrf.py / viz.py. Both land on the shared software tree so every node sees them.
#     bash benchmarks/wrf-conus12km/prepare-input.sh
set -euo pipefail
root=${HPC_ROOT:-/opt/hpc}
data="$root/cache/data/wrf"
url=https://www2.mmm.ucar.edu/wrf/users/benchmark/v44/v4.4_bench_conus12km.tar.gz
mkdir -p "$data"
if [ ! -f "$data/v4.4_bench_conus12km/wrfinput_d01" ]; then
    curl -fL --retry 5 -C - -o "$data/conus12km.tar.gz" "$url"
    sha256sum "$data/conus12km.tar.gz" | tee "$data/conus12km.tar.gz.sha256"     # not published by NCAR: recorded, not checked
    tar -xzf "$data/conus12km.tar.gz" -C "$data"
fi
find "$data/v4.4_bench_conus12km" -maxdepth 1 -printf '%s\t%f\n' | sort -k2 | head -n 40
# keep the sample plots: diffwrf.py writes PNGs with the same names
mkdir -p "$data/v4.4_bench_conus12km/sample-plots"
cp -n "$data"/v4.4_bench_conus12km/*.png "$data/v4.4_bench_conus12km/sample-plots/" 2>/dev/null || true
venv="$root/cache/venv/wrf"
if [ ! -x "$venv/bin/python" ]; then
    python3 -m venv "$venv"
    "$venv/bin/pip" install --quiet --upgrade pip
    "$venv/bin/pip" install --quiet netCDF4 numpy scipy matplotlib
fi
"$venv/bin/python" -c "import netCDF4, numpy, scipy, matplotlib; print('python environment ok:', netCDF4.__version__)"
echo "case: $data/v4.4_bench_conus12km    python: $venv/bin/python"
