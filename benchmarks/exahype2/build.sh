#!/bin/bash
# ExaHyPE 2 / Peano at the challenge commit, autotools build (option A of the organisers' README).
# NOT YET BUILT ANYWHERE: gitlab.lrz.de was unreachable from the authoring environment. Expect to adjust flags on the
# first real build and record them (the flags that make the build work are part of the submission).
#
# Layout (everything stays under $HPC_INSTALL_DIR because the generated application Makefiles point into the tree):
#   Peano-omp/   --with-multithreading=omp                      -> applications .../point-explosion-verify, -b1
#   Peano-mpi/   the same plus --with-mpi=<the stack's mpicxx>  -> application  .../point-explosion-b2
#   venv/        Python environment: Peano's requirements.txt + vtk (for the generator and the VTK converter)
# Environment (build-time experiments):
#   EXAHYPE_CXXFLAGS   default "$HPC_OPT_FLAGS -std=c++20 -fopenmp" (GCC/Clang). No -Ofast/-ffast-math by default.
#   EXAHYPE_CONFIGURE  extra ./configure arguments
. "$HPC_BENCH_DIR/../_shared/lib.sh"
PEANO_URL=https://gitlab.lrz.de/hpcsoftware/Peano.git
PEANO_COMMIT=60103030c864c95eff55a3f8363b45bdef5bfeb9
APP=applications/exahype2/acoustic/point-explosion
B1_ARGS="--solver RusanovGlobalFixedFV --dimensions 2 --end-time 3.0 --min-depth 4 --amr-levels 0 --patch-size 16 --number-of-snapshots 20"
B2_ARGS="--solver RusanovGlobalAdaptiveFV --dimensions 3 --end-time 5.0 --min-depth 5 --amr-levels 2 --patch-size 16 --number-of-snapshots 20"
cxxflags="${EXAHYPE_CXXFLAGS:-$HPC_OPT_FLAGS -std=c++20 -fopenmp}"

mkdir -p "$HPC_INSTALL_DIR"
hpc_git_checkout "$PEANO_URL" "$PEANO_COMMIT" "$HPC_INSTALL_DIR/Peano-omp"
[ "$(git -C "$HPC_INSTALL_DIR/Peano-omp" rev-parse HEAD)" = "$PEANO_COMMIT" ]

python3 -m venv "$HPC_INSTALL_DIR/venv"
py="$HPC_INSTALL_DIR/venv/bin/python"
"$py" -m pip install --quiet --upgrade pip
"$py" -m pip install --quiet -r "$HPC_INSTALL_DIR/Peano-omp/requirements.txt"
"$py" -m pip install --quiet vtk
"$py" -m pip freeze > "$HPC_INSTALL_DIR/python-packages.txt"

# autotools bootstrap once, then copy the tree for the MPI build (autotools builds in-tree)
( cd "$HPC_INSTALL_DIR/Peano-omp" \
  && libtoolize && aclocal && autoconf && autoheader && cp src/config.h.in . && automake --add-missing )
cp -R "$HPC_INSTALL_DIR/Peano-omp" "$HPC_INSTALL_DIR/Peano-mpi"

build_tree() {          # $1 = tree, rest = extra configure arguments
    local tree=$1
    shift
    ( cd "$tree" || exit 1
      # shellcheck disable=SC2086
      ./configure --enable-exahype --enable-blockstructured --enable-loadbalancing --with-multithreading=omp \
          CXX="$CXX" CC="$CC" CXXFLAGS="$cxxflags" LDFLAGS="-fopenmp" "$@" ${EXAHYPE_CONFIGURE:-}
      make -j "$HPC_JOBS" )
}

# Generate one application directory and find the executable it built (the README calls it both ./acoustic_release
# and ./Acoustic.Release; whichever file appears is recorded in EXECUTABLE).
generate() {            # $1 = tree, $2 = name, rest = point-explosion.py arguments
    local tree=$1 name=$2 dir exe
    shift 2
    dir="$tree/$APP-$name"
    cp -R "$tree/$APP" "$dir"
    ( cd "$dir" || exit 1
      echo "python3 point-explosion.py $*" > GENERATE-COMMAND.txt
      PYTHONPATH="$tree/python" "$py" point-explosion.py "$@" )
    exe=$(find "$dir" -maxdepth 1 -type f -perm -u+x ! -name '*.py' ! -name '*.sh' -newer "$dir/GENERATE-COMMAND.txt" | head -n1)
    [ -n "$exe" ] || { echo "no executable was produced in $dir (does the generator need 'make' to be run here?)"; ls -la "$dir"; return 1; }
    echo "$exe" > "$HPC_INSTALL_DIR/EXECUTABLE-$name"
    echo "$name: $exe"
}

build_tree "$HPC_INSTALL_DIR/Peano-omp"
generate "$HPC_INSTALL_DIR/Peano-omp" verify
# shellcheck disable=SC2086
generate "$HPC_INSTALL_DIR/Peano-omp" b1 $B1_ARGS

build_tree "$HPC_INSTALL_DIR/Peano-mpi" --with-mpi="$MPICXX"
# shellcheck disable=SC2086
generate "$HPC_INSTALL_DIR/Peano-mpi" b2 $B2_ARGS

cp "$HPC_INSTALL_DIR/Peano-omp/config.log" "$HPC_INSTALL_DIR/config-omp.log"
cp "$HPC_INSTALL_DIR/Peano-mpi/config.log" "$HPC_INSTALL_DIR/config-mpi.log"
hpc_build_info "peano: $PEANO_COMMIT" "cxxflags: $cxxflags" "configure: --enable-exahype --enable-blockstructured --enable-loadbalancing --with-multithreading=omp [--with-mpi=$MPICXX] ${EXAHYPE_CONFIGURE:-}" \
    "b1: $B1_ARGS" "b2: $B2_ARGS" "python: $("$py" --version 2>&1)" "cmake: $(cmake --version 2>/dev/null | head -n1)"
