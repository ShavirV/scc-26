#!/usr/bin/env python3
"""Print the submission tables for ExaHyPE 2 (ranks, ranks per node, threads per rank, RAM per node, run time).

    python3 benchmarks/exahype2/scaling-table.py [--stack NAME]

Uses the fastest valid run of each configuration recorded by `hpc bench run exahype2 ...`.
"""
import argparse
import json
import subprocess
import sys
import tempfile
from pathlib import Path

ap = argparse.ArgumentParser()
ap.add_argument("--stack")
a = ap.parse_args()
path = tempfile.mkstemp(suffix=".json")[1]
hpc = Path(__file__).resolve().parents[2] / "bin" / "hpc"
subprocess.run([sys.executable, str(hpc), "bench", "collect", "exahype2", "--export", path], check=True,
               stdout=subprocess.DEVNULL)
best = {}
for r in json.loads(Path(path).read_text()):
    bench = r.get("args", {}).get("BENCH")
    if not r.get("valid") or bench not in ("b1", "b2") or (a.stack and r["stack"] != a.stack):
        continue
    res = r["resources"]
    key = (r["stack"], bench, res["nodes"] * res["ntasks_per_node"], res["ntasks_per_node"], res["cpus_per_task"])
    t = r["metrics"]["run_s"]
    if key not in best or t < best[key][0]:
        best[key] = (t, r["metrics"].get("max_rss_gb"), r["run_id"])
for stack, bench in sorted({(k[0], k[1]) for k in best}):
    print(f"\n### Benchmark {bench[1]} on {stack}\n")
    print("| MPI Ranks | Ranks Per Node | Threads/Rank | RAM Usage Per Node | Run Time | run id |")
    print("|-|-|-|-|-|-|")
    for k in sorted(k for k in best if k[0] == stack and k[1] == bench):
        t, rss, rid = best[k]
        ram = f"{rss:.2f} GB" if rss is not None else "n/a"
        print(f"| {k[2]} | {k[3]} | {k[4]} | {ram} | {t:.1f} s | {rid} |")
if not best:
    print("no valid exahype2 b1/b2 runs recorded yet")
