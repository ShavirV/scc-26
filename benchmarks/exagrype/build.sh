#!/bin/bash
# ExaHyPE 2 / ExaGRyPE (CCZ4 gauge wave) at the challenge commit: Benchmark 2. A separate Peano checkout with MPI + OpenMP
# (the README's "Peano-Multinode"), core libraries with CMake, then the ccz4 application is generated and compiled.
#
# AT THIS COMMIT THE CCZ4 SOLVER DOES NOT COMPILE OUT OF THE BOX in fd4-rk1-dsl-enclave mode (organisers' README: bugs in
# ccz4.py, rkfd/fd4/kernels.py, SeparateSweeps.py and others). The submission must say whether the team fixed the build or
# used the organisers' patch (released on the last day). Workflow:
#   1. `hpc bench build exagrype --stack S` fails in the generator or the compiler: read build.log.
#   2. Fix in the tree:  $HPC_WORK/build/exagrype/S/install/Peano-Multinode   (git diff shows your changes).
#   3. Save them:  git -C <tree> diff > benchmarks/exagrype/patches/0001-team-fixes.patch ; commit the patch file.
#   4. `hpc bench build exagrype --stack S --force` applies every patches/*.patch to a fresh checkout and builds again.
#   The organisers' patch goes into patches/ as it is (e.g. 0000-exagrype-build-fixes.patch, applied first). Applied patches
#   are recorded in build-info.txt.
# Environment: EXAHYPE_CXXFLAGS (default "$HPC_OPT_FLAGS -std=c++20 -fopenmp"), EXAHYPE_CMAKE (extra cmake arguments),
#   EXAGRYPE_SKIP_VIZ=1 (do not build the 3.0 end-time visualisation executable).
. "$HPC_BENCH_DIR/../_shared/lib.sh"
PEANO_URL=https://gitlab.lrz.de/hpcsoftware/Peano.git
PEANO_COMMIT=60103030c864c95eff55a3f8363b45bdef5bfeb9
GEN_ARGS="-s gauge -impl fd4-rk1-dsl-enclave -maxh 0.05 -plt 0.1 -m release"
cxxflags="${EXAHYPE_CXXFLAGS:-$HPC_OPT_FLAGS -std=c++20 -fopenmp}"
tree="$HPC_INSTALL_DIR/Peano-Multinode"

mkdir -p "$HPC_INSTALL_DIR/apps"
hpc_git_checkout "$PEANO_URL" "$PEANO_COMMIT" "$tree"
[ "$(git -C "$tree" rev-parse HEAD)" = "$PEANO_COMMIT" ] || { echo "Peano is not at the pinned commit" >&2; exit 1; }
applied=()
for p in "$HPC_BENCH_DIR"/patches/*.patch; do
    [ -f "$p" ] || continue
    echo "applying $(basename "$p")"
    git -C "$tree" apply --whitespace=nowarn "$p"
    applied+=("$(basename "$p")")
done

# Peano's generators use `match` statements: Python >= 3.10 (Rocky 9's python3 is 3.9: `sudo dnf install python3.12`).
PYTHON=${PYTHON:-python3.12}
command -v "$PYTHON" >/dev/null || { echo "need $PYTHON (>= 3.10) for Peano: sudo dnf install python3.12" >&2; exit 1; }
"$PYTHON" -m venv "$HPC_INSTALL_DIR/venv"
py="$HPC_INSTALL_DIR/venv/bin/python"
"$py" -m pip install --quiet --upgrade pip
"$py" -m pip install --quiet -r "$tree/requirements.txt"
"$py" -m pip install --quiet vtk
"$py" -m pip freeze > "$HPC_INSTALL_DIR/python-packages.txt"

# Python side of Peano, set BEFORE the core build (README: "export the path and continue on"): `peano4` is in src/, the
# ExaHyPE generators in python/. The venv goes first on PATH so a bare `python3` in Peano's Makefiles is it.
export PYTHONPATH="$tree/python:$tree/src${PYTHONPATH:+:$PYTHONPATH}"
export VIRTUAL_ENV="$HPC_INSTALL_DIR/venv" PATH="$HPC_INSTALL_DIR/venv/bin:$PATH"
"$py" -c 'import peano4.api, exahype2' || { echo "Peano's python packages are not importable (PYTHONPATH=$PYTHONPATH)" >&2; exit 1; }

# shellcheck disable=SC2086  # EXAHYPE_CMAKE is intentionally word-split
cmake -S "$tree" -B "$tree/build" -DCMAKE_BUILD_TYPE=Release -DENABLE_EXAHYPE=ON -DENABLE_BLOCKSTRUCTURED=ON \
    -DENABLE_LOADBALANCING=ON -DWITH_MULTITHREADING=omp -DWITH_MPI=ON -DCMAKE_C_COMPILER="$CC" -DCMAKE_CXX_COMPILER="$CXX" \
    -DCMAKE_CXX_FLAGS="$cxxflags" ${EXAHYPE_CMAKE:-}
cmake --build "$tree/build" -j "$HPC_JOBS"

export PEANO_CMAKE_BUILD_DIR="$tree/build"
dir="$tree/applications/exahype2/ccz4"

# generate_app <name> <executable-name> <extra generator arguments...>
generate_app() {
    local name=$1 exn=$2 out="$HPC_INSTALL_DIR/apps/$1" exe
    shift 2
    ( cd "$dir" || exit 1
      echo "python3 ccz4.py $GEN_ARGS -exn $exn $*" > "GENERATE-COMMAND-$exn.txt"
      # shellcheck disable=SC2086
      "$py" ccz4.py $GEN_ARGS -exn "$exn" "$@"
      [ -x "peano4_$exn" ] || make -j "$HPC_JOBS" )
    exe="$dir/peano4_$exn"
    [ -x "$exe" ] || { echo "no executable $exe was produced" >&2; ls -la "$dir" >&2; return 1; }
    mkdir -p "$out"
    cp "$exe" "$out/"
    cp "$dir/GENERATE-COMMAND-$exn.txt" "$out/GENERATE-COMMAND.txt"
    echo "$out/peano4_$exn" > "$HPC_INSTALL_DIR/EXECUTABLE-$name"
    echo "$name: $out/peano4_$exn"
}

generate_app b2 benchmark2
[ -n "${EXAGRYPE_SKIP_VIZ:-}" ] || generate_app b2viz benchmark2viz -et 3.0

hpc_build_info "peano: $PEANO_COMMIT" "cxxflags: $cxxflags" \
    "cmake: -DENABLE_EXAHYPE=ON -DENABLE_BLOCKSTRUCTURED=ON -DENABLE_LOADBALANCING=ON -DWITH_MULTITHREADING=omp -DWITH_MPI=ON -DCMAKE_BUILD_TYPE=Release ${EXAHYPE_CMAKE:-}" \
    "generator: python3 ccz4.py $GEN_ARGS -exn benchmark2" "patches (build fixes): ${applied[*]:-NONE (the build normally needs fixes: see build.sh)}" \
    "python: $("$py" --version 2>&1)" "cmake version: $(cmake --version | head -n1)"
