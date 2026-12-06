#!/bin/bash
# llama.cpp v0.6.0, unmodified source (rule: no source changes, no code injection through -include, -imacros, -W..., --wrap
# or LD_PRELOAD). Only CMake options and plain optimisation flags are used here.
#   bin/       default CPU build: GGML_NATIVE=ON (the build host and the nodes are the same CPU model)
#   bin-blas/  the same with GGML_BLAS on the stack's BLAS (only if the stack has one); affects prompt processing only
# Environment (build-time experiments, all optional):
#   LLAMA_CMAKE_ARGS   extra -D options, e.g. "-DGGML_LTO=ON" or "-DGGML_AVX512_VNNI=ON -DGGML_AVX512_BF16=ON"
#   LLAMA_OPT_FLAGS    replaces the stack's optimisation flags for this build (default: $HPC_OPT_FLAGS)
. "$HPC_BENCH_DIR/../_shared/lib.sh"
LLAMA_TAG=v0.6.0
LLAMA_COMMIT=d81235049384534c167caea52b85a694f6103d14      # the commit the organisers name (d812350)
hpc_git_checkout https://github.com/ggml-org/llama.cpp.git "$LLAMA_TAG" "$HPC_BUILD_DIR/llama.cpp"
src="$HPC_BUILD_DIR/llama.cpp"
got=$(git -C "$src" rev-parse HEAD)
if [ "$got" != "$LLAMA_COMMIT" ]; then
    echo "tag $LLAMA_TAG is at $got, expected $LLAMA_COMMIT: do not build a different source than the organisers'" >&2
    exit 1
fi
flags="${LLAMA_OPT_FLAGS:-$HPC_OPT_FLAGS}"
case " $flags ${LLAMA_CMAKE_ARGS:-} " in
    *" -include "*|*" -imacros "*|*-Wl,*|*--wrap*|*" -W"*)
        echo "banned flag in '$flags ${LLAMA_CMAKE_ARGS:-}' (rule: no -include, -imacros, -W, --wrap)" >&2
        exit 1 ;;
esac
tools="llama-bench llama-batched-bench llama-perplexity llama-server llama-quantize llama-cli llama-mtmd-cli llama-imatrix llama-gguf-split"

configure_build() {     # $1 = build directory, $2 = install subdirectory, rest = extra cmake options
    local bdir=$1 dest=$2
    shift 2
    # shellcheck disable=SC2086  # LLAMA_CMAKE_ARGS is a list of options
    cmake -S "$src" -B "$bdir" -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_C_COMPILER="$CC" -DCMAKE_CXX_COMPILER="$CXX" \
        -DCMAKE_C_FLAGS="$flags" -DCMAKE_CXX_FLAGS="$flags" \
        -DGGML_NATIVE=ON -DGGML_OPENMP=ON -DBUILD_SHARED_LIBS=OFF \
        -DLLAMA_BUILD_TESTS=OFF -DLLAMA_BUILD_EXAMPLES=OFF -DLLAMA_BUILD_TOOLS=ON -DLLAMA_BUILD_SERVER=ON \
        -DLLAMA_OPENSSL=OFF "$@" ${LLAMA_CMAKE_ARGS:-}
    local t built=""
    for t in $tools; do
        if cmake --build "$bdir" --target "$t" -j "$HPC_JOBS"; then built="$built $t"; else echo "WARNING: target $t did not build"; fi
    done
    mkdir -p "$HPC_INSTALL_DIR/$dest"
    for t in $built; do cp "$bdir/bin/$t" "$HPC_INSTALL_DIR/$dest/"; done
    cp "$bdir/CMakeCache.txt" "$HPC_INSTALL_DIR/$dest/CMakeCache.txt"
    # the four tools the challenge uses must exist
    for t in llama-bench llama-batched-bench llama-perplexity llama-server; do test -x "$HPC_INSTALL_DIR/$dest/$t"; done
}

configure_build "$HPC_BUILD_DIR/build" bin
if [ -n "${HPC_BLAS_LIBS:-}" ]; then
    case "$HPC_BLAS_NAME" in
        openblas*) vendor=OpenBLAS ;;
        aocl*|blis*) vendor=FLAME ;;
        *) vendor=Generic ;;
    esac
    blas_dir=$(echo "$HPC_BLAS_LIBS" | tr ' ' '\n' | sed -n 's/^-L//p' | head -n1)
    if ! CMAKE_PREFIX_PATH="${blas_dir%/lib*}:${CMAKE_PREFIX_PATH:-}" \
         configure_build "$HPC_BUILD_DIR/build-blas" bin-blas -DGGML_BLAS=ON -DGGML_BLAS_VENDOR="$vendor"; then
        echo "WARNING: BLAS variant ($vendor) did not build; only bin/ is available"
        rm -rf "$HPC_INSTALL_DIR/bin-blas"
    fi
fi
# conversion/quantisation helpers of the release (the model recipe may only use tools of this repository)
cp "$src"/convert_hf_to_gguf.py "$HPC_INSTALL_DIR/" 2>/dev/null || true
"$HPC_INSTALL_DIR/bin/llama-bench" --version 2>&1 | head -n 5 > "$HPC_INSTALL_DIR/version.txt" || true
hpc_build_info "llama.cpp: $LLAMA_TAG $got" "flags: $flags" "cmake_args: -DGGML_NATIVE=ON ${LLAMA_CMAKE_ARGS:-}" \
    "blas_variant: $([ -d "$HPC_INSTALL_DIR/bin-blas" ] && echo "bin-blas ($HPC_BLAS_NAME)" || echo none)"
