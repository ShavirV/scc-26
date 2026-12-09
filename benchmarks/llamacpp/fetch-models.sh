#!/bin/bash
# Download the three official GGUF files (about 12 GB) and verify the checksums given in the challenge README.
# Run on the head node (internet) before the competition:   bash benchmarks/llamacpp/fetch-models.sh [target dir]
# On the day the organisers provide the same files on local storage; verify them with:  fetch-models.sh --verify <dir>
set -euo pipefail
verify_only=0
if [ "${1:-}" = "--verify" ]; then verify_only=1; shift; fi
dest=${1:-${HPC_ROOT:-/opt/hpc}/cache/data/llamacpp}
base=https://huggingface.co/ggml-org/gemma-3-4b-it-GGUF/resolve/main
mkdir -p "$dest"
cd "$dest"
rc=0
while read -r sum name; do
    [ -n "$name" ] || continue
    if [ ! -f "$name" ] && [ "$verify_only" = 0 ]; then
        curl -fL --retry 5 -C - -o "$name.part" "$base/$name" && mv "$name.part" "$name"
    fi
    if [ -f "$name" ] && echo "$sum  $name" | sha256sum -c -; then :; else echo "MISSING OR WRONG: $name"; rc=1; fi
done <<'LIST'
29f4b518b636635613894282bda2a01bad964c8d474c4147343057b7ac442d50 gemma-3-4b-it-f16.gguf
882e8d2db44dc554fb0ea5077cb7e4bc49e7342a1f0da57901c0802ea21a0863 gemma-3-4b-it-Q4_K_M.gguf
8c0fb064b019a6972856aaae2c7e4792858af3ca4561be2dbf649123ba6c40cb mmproj-model-f16.gguf
LIST
exit $rc
