#!/bin/bash
# One script, selected by MODE (set by the preset):
#   version   no model: every tool starts and reports the pinned release
#   bench     llama-bench            (Test 1)   NPROMPT, NGEN
#   batched   llama-batched-bench    (Test 2)   NPP, NTG, NPL (comma list of parallel sequence counts; the best one is reported)
#   ppl       llama-perplexity -c 512 --chunks 64 (quality gate)   TEXT, PPL_BASELINE
#   serve     llama-server on every node of the job + load balancer (Test 3)
# Common arguments:
#   MODEL     GGUF file (default: the official F16 for bench/batched/ppl, the Q4_K_M for serve) in MODEL_DIR
#   MODEL_DIR default $HPC_ROOT/cache/data/llamacpp (fetch-models.sh fills it; on the day: the organisers' local storage)
#   THREADS   default: the cores of the preset        FLAGS  extra tool flags, e.g. "-fa on -ctk q8_0 -ctv q8_0"
#   BIN       bin (default) | bin-blas                NUMA   value for --numa (default: none given)
# The official numbers come from the organisers' score.sh / serve_bench.py, which set the blocked flags themselves
# (-m -p -n -pg -d -r -o -oe -npp -ntg -pps -md --override-kv -rpc). This script is for tuning everything else.
. "$HPC_BENCH_DIR/../_shared/lib.sh"
mode=${HPC_ARG_MODE:?}
bin="$HPC_INSTALL_DIR/${HPC_ARG_BIN:-bin}"
[ -x "$bin/llama-bench" ] || { echo "no binaries in $bin" >&2; exit 2; }
model_dir=${HPC_ARG_MODEL_DIR:-$HPC_ROOT/cache/data/llamacpp}
threads=${HPC_ARG_THREADS:-${HPC_CPUS_PER_TASK:-1}}
flags=${HPC_ARG_FLAGS:-}
[ -n "${HPC_ARG_NUMA:-}" ] && flags="$flags --numa $HPC_ARG_NUMA"
case " $flags " in
    *" --lora"*|*" --control-vector"*|*" --override-kv"*|*" --chat-template"*|*" -rpc "*|*" --rpc "*)
        echo "banned flag in FLAGS='$flags'" >&2; exit 2 ;;
esac
export OMP_NUM_THREADS="$threads" OMP_PROC_BIND="${OMP_PROC_BIND:-close}" OMP_PLACES="${OMP_PLACES:-cores}"
need_model() {
    model=${HPC_ARG_MODEL:-$1}
    case "$model" in /*) ;; *) model="$model_dir/$model" ;; esac
    [ -f "$model" ] || { echo "model $model not found (run fetch-models.sh or pass --arg MODEL=/path)" >&2; exit 2; }
    echo "model: $model  size: $(stat -c %s "$model")"
    [ "${HPC_ARG_SHA:-0}" = "1" ] && sha256sum "$model"
}
echo "mode=$mode bin=$bin threads=$threads flags='$flags'"
cat "$HPC_INSTALL_DIR/version.txt" 2>/dev/null

case "$mode" in
version)
    for t in llama-bench llama-batched-bench llama-perplexity llama-server; do
        "$bin/$t" --version > "version-$t.txt" 2>&1 || "$bin/$t" --help > "version-$t.txt" 2>&1 || { echo "$t does not start"; exit 10; }
        echo "$t: $(grep -m1 -i 'version' "version-$t.txt")"
    done
    echo "SCORE=1"
    ;;
bench)
    need_model gemma-3-4b-it-f16.gguf
    # shellcheck disable=SC2086
    "$bin/llama-bench" -m "$model" -p "${HPC_ARG_NPROMPT:-1024}" -n "${HPC_ARG_NGEN:-0}" -t "$threads" \
        -r "${HPC_ARG_REPS:-3}" $flags 2>bench.err | tee bench.md
    rc=${PIPESTATUS[0]}
    [ "$rc" -eq 0 ] || { tail -n 20 bench.err; exit 10; }
    # last column of the data rows: "123.45 ± 0.67"
    ts=$(awk -F'|' 'NF > 2 && $(NF-1) ~ /±/ {split($(NF-1), a, "±"); gsub(/ /, "", a[1]); if (a[1] + 0 > best) best = a[1] + 0} END {print best}' bench.md)
    echo "BENCH_TS=$ts"
    echo "SCORE=$ts"
    ;;
batched)
    need_model gemma-3-4b-it-f16.gguf
    npp=${HPC_ARG_NPP:-512} ntg=${HPC_ARG_NTG:-256} npl=${HPC_ARG_NPL:-1,2,4,8}
    maxb=$(echo "$npl" | tr ',' '\n' | sort -n | tail -n1)
    ctx=${HPC_ARG_CTX:-$(( maxb * (npp + ntg) + 64 ))}
    # shellcheck disable=SC2086
    "$bin/llama-batched-bench" -m "$model" -c "$ctx" -b "${HPC_ARG_BATCH:-2048}" -ub "${HPC_ARG_UBATCH:-512}" \
        -npp "$npp" -ntg "$ntg" -npl "$npl" -t "$threads" -tb "${HPC_ARG_THREADS_BATCH:-$threads}" $flags 2>batched.err | tee batched.out
    rc=${PIPESTATUS[0]}
    grep -E '^\|' batched.err batched.out 2>/dev/null | sed 's/^[^|]*//' | sort -u > batched.md
    [ "$rc" -eq 0 ] || { tail -n 20 batched.err; exit 10; }
    cat batched.md
    # columns: PP TG B N_KV T_PP S_PP T_TG S_TG T S   -> best overall speed S and its batch size B
    awk -F'|' '$2 + 0 > 0 {s = $(NF-1) + 0; if (s > best) {best = s; b = $4 + 0}}
               END {printf "BATCHED_S_TS=%s\nBATCHED_BEST_B=%d\nSCORE=%s\n", best, b, best}' batched.md
    ;;
ppl)
    need_model gemma-3-4b-it-f16.gguf
    text=${HPC_ARG_TEXT:-$model_dir/eval.txt}
    [ -f "$text" ] || { echo "evaluation text $text not found (released on the day; any long text file works for practice)" >&2; exit 2; }
    # shellcheck disable=SC2086
    "$bin/llama-perplexity" -m "$model" -f "$text" -c 512 --chunks 64 -t "$threads" $flags > ppl.out 2> ppl.err
    rc=$?
    ppl=$(grep -h -o 'Final estimate: PPL = [0-9.]*' ppl.out ppl.err | tail -n1 | awk '{print $NF}')
    if [ "$rc" -ne 0 ] || [ -z "$ppl" ]; then tail -n 20 ppl.err; exit 10; fi
    echo "PPL=$ppl"
    # score = speed x min(1, PPL_baseline / PPL)^7.3 ; without a baseline this run IS the candidate baseline (factor 1)
    awk -v p="$ppl" -v b="${HPC_ARG_PPL_BASELINE:-$ppl}" 'BEGIN {f = b / p; if (f > 1) f = 1; printf "SCORE=%.4f\n", f ^ 7.3}'
    ;;
serve)
    bash "$HPC_BENCH_DIR/serve.sh" "$bin" "$model_dir" "$threads" "$flags"
    exit $?
    ;;
*)
    echo "unknown MODE $mode" >&2; exit 2 ;;
esac
