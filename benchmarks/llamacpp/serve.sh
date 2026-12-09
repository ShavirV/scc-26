#!/bin/bash
# Test 3: one or more llama-server processes on every node of the job, and one URL in front of them.
#   serve.sh <bin dir> <model dir> <threads per node> <extra server flags>
# Arguments (HPC_ARG_*):
#   MODEL / MMPROJ       default gemma-3-4b-it-Q4_K_M.gguf / mmproj-model-f16.gguf (the only two files that may be loaded)
#   SERVERS_PER_NODE     default 1; 2 gives each L3 domain (8 cores) of the EPYC 9135 its own server
#   SLOTS                parallel slots per server (default: 32 requests in flight spread over all servers, rounded up)
#   CTX_PER_SLOT         context per slot (default 1024: one 1024 px page + question + 32 answer tokens fits)
#   PORT / LB_PORT       first server port (default 8081) / public port (default 8080)
#   CLIENT               practice (run client.py, then stop) | none (stay up for the judges' serve_bench.py)
#   IMAGES, QUESTIONS, NREQ, INFLIGHT   passed to client.py        HOLD_MIN  minutes to stay up with CLIENT=none
# Rules kept: --metrics on every server; the balancer forwards bytes unchanged; no --override-kv / --chat-template.
bin=$1 model_dir=$2 threads=$3 flags=$4
model=${HPC_ARG_MODEL:-gemma-3-4b-it-Q4_K_M.gguf}
mmproj=${HPC_ARG_MMPROJ:-mmproj-model-f16.gguf}
case "$model" in /*) ;; *) model="$model_dir/$model" ;; esac
case "$mmproj" in /*) ;; *) mmproj="$model_dir/$mmproj" ;; esac
for f in "$model" "$mmproj"; do
    [ -f "$f" ] || { echo "$f not found (fetch-models.sh, or --arg MODEL_DIR=<organisers' storage>)" >&2; exit 2; }
done
spn=${HPC_ARG_SERVERS_PER_NODE:-1}
port0=${HPC_ARG_PORT:-8081}
lb_port=${HPC_ARG_LB_PORT:-8080}
inflight=${HPC_ARG_INFLIGHT:-32}
if [ -n "${SLURM_JOB_ID:-}" ]; then
    mapfile -t nodes < <(scontrol show hostnames "$SLURM_JOB_NODELIST")
else
    nodes=(localhost)
fi
nserv=$(( ${#nodes[@]} * spn ))
slots=${HPC_ARG_SLOTS:-$(( (inflight + nserv - 1) / nserv ))}
ctx=$(( slots * ${HPC_ARG_CTX_PER_SLOT:-1024} ))
tps=$(( threads / spn ))
[ "$tps" -ge 1 ] || tps=1
echo "servers: ${#nodes[@]} node(s) x $spn = $nserv, $slots slots each, $tps threads each, ctx $ctx"

pids=()
backends=()
cleanup() {
    for p in "${pids[@]}"; do kill "$p" 2>/dev/null; done
    wait 2>/dev/null
}
trap cleanup EXIT
for node in "${nodes[@]}"; do
    for i in $(seq 0 $((spn - 1))); do
        port=$((port0 + i))
        cmd=("$bin/llama-server" -m "$model" --mmproj "$mmproj" --metrics --host 0.0.0.0 --port "$port"
             -np "$slots" -c "$ctx" -t "$tps" -tb "$tps")
        # shellcheck disable=SC2206
        cmd+=($flags)
        log="server-$node-$port.log"
        echo "${cmd[*]}" > "server-$node-$port.cmd"
        if [ -n "${SLURM_JOB_ID:-}" ]; then
            OMP_NUM_THREADS=$tps srun --nodes=1 --ntasks=1 --cpus-per-task="$tps" --exact --cpu-bind=cores -w "$node" \
                "${cmd[@]}" > "$log" 2>&1 &
        else
            OMP_NUM_THREADS=$tps "${cmd[@]}" > "$log" 2>&1 &
        fi
        pids+=($!)
        backends+=("$node:$port")
    done
done
# wait until every server answers /health (model load: F16 mmproj + Q4 weights from NFS can take a minute)
for be in "${backends[@]}"; do
    ok=0
    for _ in $(seq 1 180); do
        if curl -fs -m 2 "http://$be/health" > /dev/null 2>&1; then ok=1; break; fi
        sleep 2
    done
    [ "$ok" = 1 ] || { echo "server $be did not become healthy"; tail -n 20 server-"${be%%:*}"-*.log; exit 11; }
done
python3 "$HPC_BENCH_DIR/lb.py" --listen "0.0.0.0:$lb_port" "${backends[@]}" > lb.log 2>&1 &
pids+=($!)
sleep 1
url="http://$(hostname):$lb_port"
echo "$url" > URL.txt
echo "URL for the scoring script: $url   (backends: ${backends[*]})"

metrics() {             # prompt and generated token totals from every server (judges check these)
    for be in "${backends[@]}"; do
        curl -fs -m 5 "http://$be/metrics" > "metrics-$1-${be%%:*}-${be##*:}.txt" 2>/dev/null
    done
    cat metrics-"$1"-*.txt 2>/dev/null | awk '/^llamacpp:prompt_tokens_total/ {p += $2} /^llamacpp:tokens_predicted_total/ {g += $2}
        END {printf "PROMPT_TOKENS_TOTAL=%d\nPREDICTED_TOKENS_TOTAL=%d\n", p, g}'
}
case "${HPC_ARG_CLIENT:-practice}" in
practice)
    python3 "$HPC_BENCH_DIR/client.py" --url "$url" --inflight "$inflight" --requests "${HPC_ARG_NREQ:-100}" \
        ${HPC_ARG_IMAGES:+--images "$HPC_ARG_IMAGES"} ${HPC_ARG_QUESTIONS:+--questions "$HPC_ARG_QUESTIONS"} | tee client.out
    rc=${PIPESTATUS[0]}
    metrics after
    rpm=$(sed -n 's/^REQ_PER_MIN=//p' client.out)
    echo "SCORE=${rpm:-0}"
    exit "$rc"
    ;;
none)
    echo "servers stay up for ${HPC_ARG_HOLD_MIN:-200} min; run the organisers' serve_bench.py against $url, then: scancel ${SLURM_JOB_ID:-<job>}"
    end=$(( $(date +%s) + ${HPC_ARG_HOLD_MIN:-200} * 60 ))
    while [ "$(date +%s)" -lt "$end" ]; do
        sleep 30
        metrics live > metrics-live.txt
        [ -e STOP ] && break                # `touch <run dir>/STOP` ends the job cleanly and records the metrics
    done
    metrics after
    echo "SCORE=0"
    ;;
esac
