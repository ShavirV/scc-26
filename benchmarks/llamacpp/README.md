# llama.cpp (nationals, 10 %)

Rules: `Llamacpp/README.md` in <https://github.com/chpc-tech-eval/scc-nationals26> (read 2026-12-06). The official numbers come from
the organisers' `score.sh` (tests 1, 2) and `serve_bench.py` (test 3), which **go live on the day**; everything here is for building,
tuning and rehearsing.

| | |
|---|---|
| Version | release `v0.6.0`, commit `d812350` (`build.sh` refuses any other commit). **No source changes.** |
| Banned at build | code injection: `-include`, `-imacros`, `-W`, `--wrap`, `LD_PRELOAD` (`build.sh` rejects them in our own flags) |
| Test 1 (20 %) | `llama-bench`, one node: t1-a 1024 prompt / 0 generated tokens; t1-b 0 / 256 |
| Test 2 (30 %) | `llama-batched-bench`, one node: t2-a 512 / 256; t2-b 4096 / 256 |
| Tests 1+2 model | start from the official `gemma-3-4b-it-f16.gguf`; only *how weights are stored* may change (precision, format, kept layers), with tools of the v0.6.0 repository only; `recipe.txt` must reproduce the GGUF bit for bit |
| Tests 1+2 score | `speed x min(1, PPL_baseline / PPL_yours)^7.3`, PPL with `-c 512 --chunks 64` and the tier's own `-fa/-ctk/-ctv`. **+10 % perplexity halves the score.** |
| Blocked flags (set by the scoring script) | `-m -p -n -pg -d -r -o -oe -npp -ntg -pps -md --override-kv -rpc` |
| Test 3 (40 %) | `llama-server` on the whole cluster behind ONE URL; `gemma-3-4b-it-Q4_K_M.gguf` + `mmproj-model-f16.gguf` unchanged; 100 DocVQA questions, 32 in flight, from the head node, at most 30 min; score = questions/min; ANLS >= 95 % of baseline or 0; any failed request fails the run; every server with `--metrics` |
| Test 3 banned | `--override-kv`, `--chat-template`, `--chat-template-file`; a proxy must forward requests unchanged; no cached answers |
| Interview (10 %) | explain your choices |

## Commands
```bash
bash benchmarks/llamacpp/fetch-models.sh                    # head node, once: 3 GGUF files, checksums verified
hpc bench build llamacpp --stack os-gcc14-ompi5-openblas
hpc bench run   llamacpp --stack os-gcc14-ompi5-openblas --preset smoke --wait          # no model needed
hpc bench run   llamacpp --stack S --preset t1-a  --arg FLAGS="-fa on"
hpc bench run   llamacpp --stack S --preset t2-a  --arg MODEL=my-q8.gguf --arg NPL=4,8,16,32
hpc bench run   llamacpp --stack S --preset ppl   --arg MODEL=my-q8.gguf --arg TEXT=/path/eval.txt --arg PPL_BASELINE=<f16 PPL>
hpc bench run   llamacpp --stack S --preset t3-practice --arg IMAGES=/data/docvqa --arg QUESTIONS=/data/docvqa/q.jsonl
hpc bench run   llamacpp --stack S --preset t3-serve                                  # stays up; URL in <run dir>/URL.txt
hpc bench experiment llamacpp --preset t1-b --repeat 3                                # every built stack, three runs each
```
Arguments are documented at the top of `run.sh` and `serve.sh`. `score` is t/s (tests 1, 2), requests/min (test 3) or the quality
factor `min(1, PPL_baseline/PPL)^7.3` (`ppl`); never compare `score` across presets.

## Build variants (what to measure, not what to assume)
| Axis | How | Note |
|---|---|---|
| Compiler | stacks `os-gcc14-*`, `os-llvm-*`, `vendor-aocc5-*` | llama.cpp's hot loops are hand-written AVX-512/AVX2 intrinsics: expect small differences |
| ISA level | `GGML_NATIVE=ON` (default: build host = node CPU). Zen 5 has AVX-512 VNNI/BF16 | `LLAMA_CMAKE_ARGS="-DGGML_NATIVE=OFF -DGGML_AVX512=ON ..."` to compare explicit sets |
| LTO | `LLAMA_CMAKE_ARGS="-DGGML_LTO=ON" hpc bench build llamacpp --stack S --force` | |
| BLAS | `--arg BIN=bin-blas` (built when the stack has a BLAS: OpenBLAS, AOCL-BLIS) | only prompt processing with large batches can gain; often slower than the built-in kernels |
| Threads / SMT | `--arg THREADS=8|16|32`, presets pin to physical cores; `--arg NUMA=distribute` | one EPYC 9135 = 16 cores in two 8-core L3 domains, one NUMA node |
| Runtime | `-fa on`, `-ctk/-ctv` (KV cache type: changes PPL!), `-b/-ub`, `--poll`, `-lm mlock` | every flag set must be re-checked with `ppl` using the same flags |
| Model | `llama-quantize` (in `bin/`): `Q8_0`, `Q6_K`, `Q5_K_M`, `Q4_K_M`, ...; `--tensor-type`/imatrix variants | measure speed AND PPL; a faster quantisation only wins if `speed x factor` grows |

## Test 3 design in this repository
`serve.sh` starts `SERVERS_PER_NODE` servers on each node of the job (`srun --exact --cpu-bind=cores`, so servers never share cores),
each with `-np SLOTS` parallel slots and `--metrics`, waits for `/health`, then starts `lb.py`: a byte-level TCP balancer (least
connections), so requests are forwarded unchanged. Things to measure: 1 server x 16 threads vs 2 x 8 per node; `SLOTS` (more slots =
more batching, less context each); whether the head node (64 GB, also NFS server and where the scoring script runs) should serve at
all (`t3-serve` with `partition: workers` via a copy of the preset). HAProxy/nginx are equally valid; nothing extra is installed.
`client.py` reproduces the request format (32 in flight, `max_tokens 32`, `temperature 0`) and computes ANLS when given answers.

## Status
- **Compiled:** in the authoring container (GCC 13, x86-64 AVX-512 host), default build: all tools, pinned commit verified.
  The `smoke` preset (tools start, version reported) ran there. Not yet compiled on Rocky 9 / GCC 14 / AOCC.
- **Not run:** no model could be downloaded there (Hugging Face unreachable), so `bench`, `batched`, `ppl` and `serve` have never
  executed against a model. The output parsers were written from the v0.6.0 source (table formats of `llama-bench`,
  `llama-batched-bench`, the `Final estimate: PPL` line): check them on the first real run.
- `lb.py` and `client.py` were tested against a local stub HTTP server only.

## Open questions for the organisers
- `-W` in the banned build flags: llama.cpp's own CMake adds warning flags (`-Wall` ...). Presumably `-Wl,`/`-Wp,`/`-Wa,` pass-through
  is meant. We add no `-W*` flags of our own.
- Is the head node allowed to run a `llama-server` while `serve_bench.py` runs on it?
- May the perplexity baseline be measured by us, or is `PPL_baseline` supplied?
