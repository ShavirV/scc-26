#!/usr/bin/env python3
"""Print the organisers' results table for one ECsim-X case from the recorded runs.

    python3 benchmarks/ecsim/scaling-table.py two_stream [--stack os-gcc14-ompi5-apps] [--export all.json]

Reads the JSON written by `hpc bench collect ecsim --export all.json` (default: collects it itself), keeps valid runs of the
case, takes the fastest run per (ranks, layout) and computes speedup = T(1 rank) / T(N) and efficiency = speedup / N * 100.
"""
import argparse
import json
import subprocess
import sys
import tempfile
from pathlib import Path

ap = argparse.ArgumentParser()
ap.add_argument("case")
ap.add_argument("--stack")
ap.add_argument("--export")
a = ap.parse_args()
path = a.export
if not path:
    path = tempfile.mkstemp(suffix=".json")[1]
    hpc = Path(__file__).resolve().parents[2] / "bin" / "hpc"
    subprocess.run([sys.executable, str(hpc), "bench", "collect", "ecsim", "--export", path], check=True,
                   stdout=subprocess.DEVNULL)
best = {}
for r in json.loads(Path(path).read_text()):
    args = r.get("args", {})
    if not r.get("valid") or args.get("CASE") != a.case or (a.stack and r["stack"] != a.stack):
        continue
    res = r["resources"]
    n = res["nodes"] * res["ntasks_per_node"]
    layout = (int(args.get("XLEN", n)), int(args.get("YLEN", 1)), int(args.get("ZLEN", 1)))
    t = r["metrics"]["runtime_s"]
    key = (r["stack"], n, layout)
    if key not in best or t < best[key]:
        best[key] = t
for stack in sorted({k[0] for k in best}):
    rows = sorted((k[1], k[2], t) for k, t in best.items() if k[0] == stack)
    t1 = next((t for n, _, t in rows if n == 1), None)
    print(f"\n### {a.case} on {stack}\n")
    print("| MPI Processes (Ranks) | XLEN | YLEN | ZLEN | Runtime (seconds) | Speedup | Parallel Efficiency (%) |")
    print("|:---:|:---:|:---:|:---:|:---:|:---:|:---:|")
    for n, (x, y, z), t in rows:
        sp = f"{t1 / t:.2f}" if t1 else "n/a"
        eff = f"{t1 / t / n * 100:.0f}" if t1 else "n/a"
        print(f"| {n} | {x} | {y} | {z} | {t:.1f} | {sp} | {eff} |")
    if t1 is None:
        print("\n(no valid 1-rank run recorded: speedup cannot be computed)")
