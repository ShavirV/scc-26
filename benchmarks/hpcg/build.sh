#!/bin/bash
# HPCG 3.1 reference implementation. Two binaries from the same source:
#   bin/xhpcg-mpi   MPI only  (-DHPCG_NO_OPENMP): one rank per core
#   bin/xhpcg-omp   MPI + OpenMP: fewer ranks, threads inside each
# The setup file (HPCG's "Make.<arch>") is generated here from the stack variables and kept for the submission.
. "$HPC_BENCH_DIR/../_shared/lib.sh"
mkdir -p "$HPC_INSTALL_DIR/bin"

write_setup() {         # $1 = arch name, $2 = HPCG_OPTS, $3 = extra compiler flags
    cat > "$HPC_SRC_DIR/setup/Make.$1" <<EOF
SHELL        = /bin/sh
CD           = cd
CP           = cp
LN_S         = ln -s -f
MKDIR        = mkdir -p
RM           = /bin/rm -f
TOUCH        = touch
TOPdir       = .
SRCdir       = \$(TOPdir)/src
INCdir       = \$(TOPdir)/src
BINdir       = \$(TOPdir)/bin
MPdir        =
MPinc        =
MPlib        =
HPCG_INCLUDES = -I\$(INCdir) -I\$(INCdir)/\$(arch) \$(MPinc)
HPCG_LIBS     =
HPCG_OPTS     = $2
HPCG_DEFS     = \$(HPCG_OPTS) \$(HPCG_INCLUDES)
CXX          = $MPICXX
CXXFLAGS     = \$(HPCG_DEFS) $HPC_OPT_FLAGS $3
LINKER       = \$(CXX)
LINKFLAGS    = \$(CXXFLAGS)
ARCHIVER     = ar
ARFLAGS      = r
RANLIB       = echo
EOF
}

build_variant() {       # $1 = variant name, $2 = HPCG_OPTS, $3 = extra flags
    write_setup "hpc_$1" "$2" "$3"
    rm -rf "$HPC_BUILD_DIR/build-$1"
    mkdir -p "$HPC_BUILD_DIR/build-$1"
    ( cd "$HPC_BUILD_DIR/build-$1" && "$HPC_SRC_DIR/configure" "hpc_$1" && make -j"$HPC_JOBS" )
    cp "$HPC_BUILD_DIR/build-$1/bin/xhpcg" "$HPC_INSTALL_DIR/bin/xhpcg-$1"
    cp "$HPC_SRC_DIR/setup/Make.hpc_$1" "$HPC_INSTALL_DIR/"
}

# GCC >= 9 no longer treats const variables as shared, so the `default(none)` pragmas of HPCG 3.1 do not compile with -fopenmp.
# Dropping the clause changes no arithmetic; mention it in the submission README.
sed -i "s/ default(none)//" "$HPC_SRC_DIR"/src/*.cpp

# No -ffast-math: the result must stay a standard double-precision run that HPCG itself reports as VALID.
build_variant mpi "-DHPCG_NO_OPENMP" ""
build_variant omp "" "-fopenmp"
cp "$HPC_BENCH_DIR/build.sh" "$HPC_INSTALL_DIR/"
hpc_build_info "hpcg: 3.1 reference (hpcg-benchmark.org)"
