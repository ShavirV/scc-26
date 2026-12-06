#!/bin/bash
# WRF v4.7.1 build, shared by wrf-conus12km (em_real) and wrf-supercell (em_quarter_ss). WRF keeps one case per source
# tree, so each benchmark builds its own tree; only the case name differs.
#     wrf_build <case>           called from a benchmark's build.sh after sourcing lib.sh and this file
# The source is the RELEASE tarball named in benchmark.yml (it contains the NoahMP submodule; the "archive/refs/tags"
# tarball of the organisers' instructions does not, and that build fails in phys/).
# Environment (build-time experiments):
#   WRF_VARIANTS  space-separated list of parallel builds: dmpar (default), dm+sm, smpar. Each is installed under
#                 $HPC_INSTALL_DIR/<variant>/ ; e.g. WRF_VARIANTS="dmpar dm+sm" hpc bench build wrf-conus12km --stack S --force
#   WRF_OPT       wrf (default): WRF's own optimisation level for this compiler plus the stack's -march/-mtune
#                 stack: the stack's full optimisation flags ($HPC_OPT_FLAGS) replace WRF's FCOPTIM
#   WRF_FCOPTIM   explicit FCOPTIM string (overrides WRF_OPT)
# Whatever is chosen, a run only counts after the benchmark's correctness check has passed.

wrf_menu_pattern() {     # the configure entry that matches the stack's Fortran compiler
    case "$(basename "${FC:-}")" in
        gfortran*) echo 'GNU (gfortran/gcc)' ;;
        flang*)    echo 'AMD (flang/clang)' ;;          # AOCC
        *)         echo "wrf: no configure entry known for Fortran compiler '${FC:-}'" >&2; return 1 ;;
    esac
}

# Print the number configure wants for <variant> on this compiler, read from the menu itself (the organisers say "34").
wrf_menu_option() {
    local variant=$1 pat line
    pat=$(wrf_menu_pattern) || return 1
    line=$(printf 'x\n' | timeout 120 ./configure 2>&1 | grep -F -m1 "$pat" || true)
    [ -n "$line" ] || { echo "wrf: '$pat' is not in the configure menu" >&2; return 1; }
    echo "$line" | grep -o "[0-9]*\. (${variant//+/[+]})" | head -n1 | cut -d. -f1
}

wrf_build_variant() {   # $1 = case, $2 = variant, $3 = pristine source tree
    local case=$1 variant=$2 src=$3 tree opt dest fcoptim arch
    tree="$HPC_BUILD_DIR/WRF-${variant//+/}"
    dest="$HPC_INSTALL_DIR/$variant"
    cp -R "$src" "$tree"
    cd "$tree" || return 1
    opt=$(wrf_menu_option "$variant")
    [ -n "$opt" ] || { echo "wrf: no menu option for $variant" >&2; return 1; }
    echo "wrf: configure option $opt ($(wrf_menu_pattern), $variant), nesting 1 (basic)"
    printf '%s\n1\n' "$opt" | ./configure
    test -s configure.wrf
    cp configure.wrf configure.wrf.orig
    # compilers: the stack's wrappers instead of whatever is first in PATH
    sed -i -E \
        -e "s|^(DM_FC[[:space:]]*=[[:space:]]*)mpif90|\1$MPIFC|" \
        -e "s|^(DM_CC[[:space:]]*=[[:space:]]*)mpicc|\1$MPICC|" \
        -e "s|^(SFC[[:space:]]*=[[:space:]]*)[^[:space:]]+|\1$FC|" \
        -e "s|^(SCC[[:space:]]*=[[:space:]]*)[^[:space:]]+|\1$CC|" \
        -e "s|^(CCOMP[[:space:]]*=[[:space:]]*)[^[:space:]]+|\1$CC|" configure.wrf
    arch=$(echo "$HPC_OPT_FLAGS" | tr ' ' '\n' | grep -E '^-m(arch|tune|prefer-vector-width)=' | tr '\n' ' ')
    if [ -n "${WRF_FCOPTIM:-}" ]; then
        fcoptim=$WRF_FCOPTIM
    elif [ "${WRF_OPT:-wrf}" = "stack" ]; then
        fcoptim="$HPC_OPT_FLAGS"
        case "$(basename "$FC")" in gfortran*) fcoptim="$fcoptim -ftree-vectorize -funroll-loops" ;; esac
    else
        fcoptim="$(sed -n -E 's/^FCOPTIM[[:space:]]*=[[:space:]]*//p' configure.wrf | head -n1) $arch"
    fi
    sed -i -E "s|^(FCOPTIM[[:space:]]*=).*|\1 $fcoptim|" configure.wrf
    echo "wrf: FCOPTIM = $fcoptim"
    diff configure.wrf.orig configure.wrf || true
    # compile returns 0 even when executables are missing: the test below is the real check
    ./compile -j "$HPC_JOBS" "$case" > compile.log 2>&1 || true
    local exes
    case "$case" in
        em_real) exes="wrf.exe real.exe ndown.exe tc.exe" ;;
        *)       exes="wrf.exe ideal.exe" ;;
    esac
    local e missing=""
    for e in $exes; do [ -x "main/$e" ] || missing="$missing $e"; done
    if [ -n "$missing" ]; then
        echo "wrf: missing after compile:$missing. First errors in compile.log:"
        grep -n -m 20 -E 'Error|error:|Fatal|undefined reference' compile.log || tail -n 40 compile.log
        return 1
    fi
    mkdir -p "$dest/main"
    for e in $exes; do cp "main/$e" "$dest/main/"; done
    # run/ holds links to the physics tables and to ../main/*.exe; copy with links resolved, like `cp -rL` in the instructions
    cp -RL run "$dest/run"
    rm -f "$dest"/run/*.exe "$dest"/run/namelist.input
    cp configure.wrf configure.wrf.orig compile.log "$dest/"
    if [ "$case" != "em_real" ]; then
        mkdir -p "$dest/case"
        cp -L "test/$case"/input_sounding "test/$case"/namelist.input "test/$case"/README* "$dest/case/" 2>/dev/null || true
    fi
    cd "$HPC_BUILD_DIR" || return 1
    rm -rf "$tree"                          # 2-3 GB of objects per variant
}

wrf_build() {
    local case=$1 v
    : "${HPC_NETCDF_ROOT:?the stack has no netcdf component (use a *-apps stack)}"
    command -v csh > /dev/null || { echo "wrf: csh is missing (dnf install tcsh)" >&2; return 1; }
    command -v m4 > /dev/null || { echo "wrf: m4 is missing" >&2; return 1; }
    # $NETCDF is one prefix holding the C and the Fortran library (the netcdf-fortran recipe arranges that)
    export NETCDF="$HPC_NETCDF_ROOT" WRF_EM_CORE=1 WRF_NMM_CORE=0 WRF_CHEM=0 WRFIO_NCD_LARGE_FILE_SUPPORT=1
    export NETCDF_classic=${NETCDF_classic:-}
    unset HDF5 PHDF5 PNETCDF NETCDFPAR JASPERLIB JASPERINC
    test -f "$NETCDF/include/netcdf.inc" && test -e "$NETCDF/lib/libnetcdf.so" && test -e "$NETCDF/lib/libnetcdff.so"
    for v in ${WRF_VARIANTS:-dmpar}; do
        wrf_build_variant "$case" "$v" "$HPC_SRC_DIR"
    done
    hpc_build_info "wrf: v4.7.1 (release tarball with submodules)" "case: $case" "variants: ${WRF_VARIANTS:-dmpar}" \
        "wrf_opt: ${WRF_FCOPTIM:-${WRF_OPT:-wrf}}"
}

# ---- run-side helpers --------------------------------------------------------------------------------------------
# wrf_set <key> <value>: replace the FIRST value of a namelist entry (other domains' values stay), fail if absent.
wrf_set() {
    grep -q -E "^[[:space:]]*$1[[:space:]]*=" namelist.input || { echo "namelist key $1 not found" >&2; return 1; }
    sed -i -E "s|^([[:space:]]*$1[[:space:]]*=[[:space:]]*)[^,[:space:]]+|\1$2|" namelist.input
}

# wrf_set_or_add <section> <key> <value>: set a key, adding it to &<section> when the namelist does not have it.
wrf_set_or_add() {
    if grep -q -E "^[[:space:]]*$2[[:space:]]*=" namelist.input; then
        wrf_set "$2" "$3"
    else
        sed -i -E "/^[[:space:]]*&$1[[:space:]]*$/a\\ $2 = $3," namelist.input
    fi
}

# Decomposition and tiling from the arguments NPROC_X, NPROC_Y, NUMTILES (all optional: WRF chooses when unset).
wrf_apply_layout() {
    local ranks=$1
    if [ -n "${HPC_ARG_NPROC_X:-}" ] && [ -n "${HPC_ARG_NPROC_Y:-}" ]; then
        [ $((HPC_ARG_NPROC_X * HPC_ARG_NPROC_Y)) -eq "$ranks" ] || { echo "NPROC_X x NPROC_Y != $ranks ranks" >&2; return 1; }
        wrf_set_or_add domains nproc_x "$HPC_ARG_NPROC_X"
        wrf_set_or_add domains nproc_y "$HPC_ARG_NPROC_Y"
    fi
    [ -n "${HPC_ARG_NUMTILES:-}" ] && wrf_set_or_add domains numtiles "$HPC_ARG_NUMTILES"
    return 0
}

# Mean seconds per step exactly as the organisers measure it, plus the step count.
wrf_timing() {
    grep 'Timing for main' rsl.out.0000 | tail -n +2 | awk '{s += $9; n++} END {if (n) printf "STEP_MEAN_S=%.5f\nSTEPS=%d\n", s / n, n}'
    grep 'Timing for Writing' rsl.out.0000 | awk '{s += $(NF-2); n++} END {if (n) printf "IO_WRITE_S=%.2f\n", s}'
}

# The variant directory selected by the VARIANT argument, and the thread count that goes with it.
wrf_variant_dir() {
    local v=${HPC_ARG_VARIANT:-dmpar}
    [ -x "$HPC_INSTALL_DIR/$v/main/wrf.exe" ] || { echo "variant $v is not built (WRF_VARIANTS=... hpc bench build ...)" >&2; return 1; }
    echo "$HPC_INSTALL_DIR/$v"
}
