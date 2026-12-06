#!/bin/bash
# Helpers shared by the nationals benchmarks. Source it from build.sh / run.sh / validate.sh:
#     . "$HPC_BENCH_DIR/../_shared/lib.sh"
# Only generic mechanics live here (MPI launch line, pinned git checkouts, build records, timing). Anything that knows
# about one application belongs in that application's directory.

hpc_ranks() { echo $(( ${HPC_NODES:-1} * ${HPC_NTASKS_PER_NODE:-1} )); }

# Print the launcher arguments for this job: rank count, ranks per node, and one core set per rank.
# Open MPI: --map-by ppr:<ranks/node>:node:PE=<cores/rank> --bind-to core
# MPICH (Hydra): -ppn <ranks/node> -bind-to core:<cores/rank>
# HPC_ARG_BIND=none switches binding off (e.g. to hand placement to the application); HPC_ARG_MPI_FLAGS is appended.
# Outside Slurm (`--local`) only the rank count is passed.
hpc_mpi_args() {
    local n ppn pe
    n=$(hpc_ranks); ppn=${HPC_NTASKS_PER_NODE:-1}; pe=${HPC_CPUS_PER_TASK:-1}
    local args="-np $n"
    if [ -n "${SLURM_JOB_ID:-}" ] && [ "${HPC_ARG_BIND:-core}" != "none" ]; then
        case "${HPC_MPI_NAME:-openmpi}" in
            openmpi) args="$args --map-by ppr:${ppn}:node:PE=${pe} --bind-to core" ;;
            mpich)   args="$args -ppn ${ppn} -bind-to core:${pe}" ;;
        esac
    fi
    [ -n "${HPC_ARG_REPORT_BINDINGS:-}" ] && [ "${HPC_MPI_NAME:-openmpi}" = "openmpi" ] && args="$args --report-bindings"
    echo "$args ${HPC_ARG_MPI_FLAGS:-}"
}

# hpc_mpirun <command...>: run under the stack's launcher with the arguments above.
hpc_mpirun() {
    # shellcheck disable=SC2046  # the argument string is intentionally word-split
    "${MPIRUN:-mpirun}" $(hpc_mpi_args) "$@"
}

# Thread environment for hybrid runs: one thread per allocated core, pinned, for OpenMP and the threaded BLAS libraries.
hpc_thread_env() {
    local t=${1:-${HPC_CPUS_PER_TASK:-1}}
    export OMP_NUM_THREADS="$t" OPENBLAS_NUM_THREADS="$t" BLIS_NUM_THREADS="$t"
    export OMP_PROC_BIND="${OMP_PROC_BIND:-close}" OMP_PLACES="${OMP_PLACES:-cores}"
}

# hpc_git_checkout <url> <ref> <dir> [extra git-clone args]: clone at a tag/branch/commit and record what was built.
hpc_git_checkout() {
    local url=$1 ref=$2 dir=$3
    shift 3
    if git clone --depth 1 --branch "$ref" "$@" "$url" "$dir" 2>/dev/null; then
        :
    else                                    # a commit id cannot be given to --branch
        rm -rf "$dir"
        git clone "$@" "$url" "$dir"
        git -C "$dir" checkout --detach "$ref"
    fi
    mkdir -p "$HPC_INSTALL_DIR"
    echo "$url $ref $(git -C "$dir" rev-parse HEAD)" >> "$HPC_INSTALL_DIR/SOURCE.txt"
}

# Record how this build was made (goes into competition READMEs: compiler, MPI, libraries, flags).
hpc_build_info() {
    mkdir -p "$HPC_INSTALL_DIR"
    {
        echo "benchmark: ${HPC_BENCH:-}"
        echo "stack: ${HPC_STACK:-} (class ${HPC_STACK_CLASS:-})"
        echo "built: $(date -u +%Y-%m-%dT%H:%M:%SZ) on $(hostname)"
        echo "compiler: $(${CC:-cc} --version 2>/dev/null | head -n1)"
        [ -n "${FC:-}" ] && echo "fortran: $($FC --version 2>/dev/null | head -n1)"
        [ -n "${MPICC:-}" ] && echo "mpi: ${HPC_MPI_NAME:-} $(${MPIRUN:-mpirun} --version 2>/dev/null | head -n1)"
        echo "opt_flags: ${HPC_OPT_FLAGS:-}"
        echo "blas: ${HPC_BLAS_NAME:-none} ${HPC_BLAS_LIBS:-}"
        echo "fft: ${HPC_FFT_NAME:-none}"
        echo "hdf5: ${HPC_HDF5_ROOT:-none}"
        echo "netcdf: ${HPC_NETCDF_ROOT:-none}"
        echo "petsc: ${HPC_PETSC_ROOT:-none}"
        for kv in "$@"; do echo "$kv"; done
    } > "$HPC_INSTALL_DIR/build-info.txt"
}

# hpc_timed <LABEL> <command...>: run, print "<LABEL>_S=<seconds>" on stdout, return the command's exit code.
hpc_timed() {
    local label=$1 t0 t1 rc
    shift
    t0=$(date +%s.%N)
    "$@"
    rc=$?
    t1=$(date +%s.%N)
    awk -v a="$t0" -v b="$t1" -v l="$label" 'BEGIN {printf "%s_S=%.3f\n", l, b - a}'
    return $rc
}

# Smallest MemTotal (kB) over the nodes of this job; the local node when not under Slurm.
hpc_min_mem_kb() {
    if [ -n "${SLURM_JOB_ID:-}" ]; then
        # shellcheck disable=SC2016  # the awk program is meant literally
        srun -N "${HPC_NODES:-1}" --ntasks-per-node=1 --cpus-per-task=1 awk '/MemTotal/ {print $2}' /proc/meminfo | sort -n | head -n1
    else
        awk '/MemTotal/ {print $2}' /proc/meminfo
    fi
}

# hpc_venv <dir> <pip packages...>: a Python virtual environment for helper scripts (needs internet once).
hpc_venv() {
    local dir=$1
    shift
    python3 -m venv "$dir"
    "$dir/bin/pip" install --quiet --upgrade pip
    "$dir/bin/pip" install --quiet "$@"
}
