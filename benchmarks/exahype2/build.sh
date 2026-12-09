#!/bin/bash
# ExaHyPE 2 / Peano at the challenge commit, OpenMP only (autotools by default, CMake with EXAHYPE_BUILD=cmake).
# Benchmark 1 (acoustic point explosion, 2-D, one node). Benchmark 2 (ExaGRyPE) is the separate benchmark `exagrype`.
#
# Layout under $HPC_INSTALL_DIR (the generated applications link against the Peano build tree, so it stays here):
#   Peano/   source + build/ (core libraries, -DWITH_MULTITHREADING=omp)
#   venv/    Python environment: Peano's requirements.txt + vtk (generator and VTK converter)
#   apps/<name>/   the generated application: executable, GENERATE-COMMAND.txt, generated Makefile and sources
# Build-time experiments (environment): EXAHYPE_BUILD (autotools|cmake, default autotools), EXAHYPE_CXXFLAGS (default
#   "$HPC_OPT_FLAGS -std=c++20 -fopenmp"), EXAHYPE_CONFIGURE / EXAHYPE_CMAKE (extra configure / cmake arguments).
# Source fixes: every *.patch in benchmarks/exahype2/patches/ is applied with `git apply`, in name order, and recorded.
. "$HPC_BENCH_DIR/../_shared/lib.sh"
PEANO_URL=https://gitlab.lrz.de/hpcsoftware/Peano.git
PEANO_COMMIT=60103030c864c95eff55a3f8363b45bdef5bfeb9
APP=applications/exahype2/acoustic/point-explosion
B1_ARGS="--solver RusanovGlobalFixedFV --dimensions 2 --end-time 3.0 --min-depth 4 --amr-levels 0 --patch-size 16 --number-of-snapshots 20"
cxxflags="${EXAHYPE_CXXFLAGS:-$HPC_OPT_FLAGS -std=c++20 -fopenmp}"
tree="$HPC_INSTALL_DIR/Peano"

mkdir -p "$HPC_INSTALL_DIR/apps"
hpc_git_checkout "$PEANO_URL" "$PEANO_COMMIT" "$tree"
[ "$(git -C "$tree" rev-parse HEAD)" = "$PEANO_COMMIT" ] || { echo "Peano is not at the pinned commit" >&2; exit 1; }
applied=()
for p in "$HPC_BENCH_DIR"/patches/*.patch; do
    [ -f "$p" ] || continue
    git -C "$tree" apply --whitespace=nowarn "$p"
    applied+=("$(basename "$p")")
done

# Peano's generators use `match` statements: Python >= 3.10 (the README's "3.9" is wrong for this commit; Rocky 9's
# default python3 is 3.9: `sudo dnf install python3.12`). Override with PYTHON=python3.11 etc.
PYTHON=${PYTHON:-python3.12}
command -v "$PYTHON" >/dev/null || { echo "need $PYTHON (>= 3.10) for Peano: sudo dnf install python3.12" >&2; exit 1; }
"$PYTHON" -m venv "$HPC_INSTALL_DIR/venv"
py="$HPC_INSTALL_DIR/venv/bin/python"
"$py" -m pip install --quiet --upgrade pip
"$py" -m pip install --quiet -r "$tree/requirements.txt"
"$py" -m pip install --quiet vtk
"$py" -m pip freeze > "$HPC_INSTALL_DIR/python-packages.txt"

# The Python side of Peano, set BEFORE the core build (README: "export the path and continue on"): the `peano4` package is
# in src/, the ExaHyPE generators in python/. The venv goes first on PATH so a bare `python3` in Peano's Makefiles is it.
export PYTHONPATH="$tree/python:$tree/src${PYTHONPATH:+:$PYTHONPATH}"
export VIRTUAL_ENV="$HPC_INSTALL_DIR/venv" PATH="$HPC_INSTALL_DIR/venv/bin:$PATH"
"$py" -c 'import peano4.api, exahype2' || { echo "Peano's python packages are not importable (PYTHONPATH=$PYTHONPATH)" >&2; exit 1; }

# Core libraries. autotools (README option A) is the default: it built cleanly on the head node. EXAHYPE_BUILD=cmake selects option B.
mode=${EXAHYPE_BUILD:-autotools}
if [ "$mode" = cmake ]; then
    # shellcheck disable=SC2086  # EXAHYPE_CMAKE is intentionally word-split
    cmake -S "$tree" -B "$tree/build" -DCMAKE_BUILD_TYPE=Release -DENABLE_EXAHYPE=ON -DENABLE_BLOCKSTRUCTURED=ON \
        -DENABLE_LOADBALANCING=ON -DWITH_MULTITHREADING=omp -DCMAKE_C_COMPILER="$CC" -DCMAKE_CXX_COMPILER="$CXX" \
        -DCMAKE_CXX_FLAGS="$cxxflags" ${EXAHYPE_CMAKE:-}
    cmake --build "$tree/build" -j "$HPC_JOBS"
    export PEANO_CMAKE_BUILD_DIR="$tree/build"
else
    ( cd "$tree" || exit 1
      libtoolize && aclocal && autoconf && autoheader && cp src/config.h.in . && automake --add-missing
      # shellcheck disable=SC2086  # EXAHYPE_CONFIGURE is intentionally word-split
      ./configure --enable-exahype --enable-blockstructured --enable-loadbalancing --with-multithreading=omp \
          CXX="$CXX" CC="$CC" CXXFLAGS="$cxxflags" LDFLAGS="-fopenmp" ${EXAHYPE_CONFIGURE:-}
      make -j "$HPC_JOBS" )
fi

# generate_app <name> <point-explosion.py arguments...>: generate in place, run make, keep the result under apps/<name>
generate_app() {
    local name=$1 dir="$tree/$APP" out exe
    shift
    out="$HPC_INSTALL_DIR/apps/$name"
    ( cd "$dir" || exit 1
      make clean >/dev/null 2>&1 || true
      rm -f Acoustic.Release
      echo "python3 point-explosion.py $*" > GENERATE-COMMAND.txt
      "$py" point-explosion.py "$@"
      make -j "$HPC_JOBS" )
    exe=$(find "$dir" -maxdepth 1 -type f -perm -u+x ! -name '*.py' ! -name '*.sh' ! -name '*.o' -newer "$dir/GENERATE-COMMAND.txt" | head -n1)
    [ -n "$exe" ] || { echo "no executable was produced in $dir" >&2; ls -la "$dir" >&2; return 1; }
    mkdir -p "$out"
    cp "$exe" "$out/"
    cp "$dir/GENERATE-COMMAND.txt" "$dir/Makefile" "$out/" 2>/dev/null || true
    echo "$out/$(basename "$exe")" > "$HPC_INSTALL_DIR/EXECUTABLE-$name"
    echo "$name: $out/$(basename "$exe")"
}

generate_app verify                      # the README's verification run: default arguments
# shellcheck disable=SC2086
generate_app b1 $B1_ARGS

hpc_build_info "peano: $PEANO_COMMIT" "cxxflags: $cxxflags" "build system: $mode" \
    "configure: --enable-exahype --enable-blockstructured --enable-loadbalancing --with-multithreading=omp ${EXAHYPE_CONFIGURE:-} (autotools) / cmake -DENABLE_EXAHYPE=ON ... -DWITH_MULTITHREADING=omp ${EXAHYPE_CMAKE:-}" \
    "b1: $B1_ARGS" "patches: ${applied[*]:-none}" "python: $("$py" --version 2>&1)" "cmake version: $(cmake --version | head -n1)"
