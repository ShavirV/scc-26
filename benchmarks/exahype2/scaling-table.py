#!/usr/bin/env python3
"""Print the submission tables for ExaHyPE 2: Benchmark 1 (benchmark exahype2) and Benchmark 2 (benchmark exagrype).

    python3 benchmarks/exahype2/scaling-table.py [--stack NAME]

Columns: MPI ranks, ranks per node, threads per rank, RAM per node, run time. Uses the fastest valid run of each configuration
recorded by `hpc bench run`. Also writes nothing: copy the tables into the submission README.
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
hpc = Path(__file__).resolve().parents[2] / "bin" / "hpc"
SETS = [("exahype2", "b1", "Benchmark 1: acoustic point explosion (one node)"),
        ("exagrype", "b2", "Benchmark 2: ExaGRyPE CCZ4 gauge wave (two nodes)")]
found = False
for bench, tag, title in SETS:
    path = tempfile.mkstemp(suffix=".json")[1]
    subprocess.run([sys.executable, str(hpc), "bench", "collect", bench, "--export", path], check=False,
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    try:
        runs = json.loads(Path(path).read_text())
    except ValueError:
        continue
    best = {}
    for r in runs:
        if not r.get("valid") or r.get("args", {}).get("BENCH") != tag or (a.stack and r["stack"] != a.stack):
            continue
        res = r["resources"]
        key = (r["stack"], res["nodes"] * res["ntasks_per_node"], res["ntasks_per_node"], res["cpus_per_task"],
               r.get("args", {}).get("PLACES", "cores"))
        t = r["metrics"]["run_s"]
        if key not in best or t < best[key][0]:
            best[key] = (t, r["metrics"].get("max_rss_gb"), r["run_id"])
    for stack in sorted({k[0] for k in best}):
        found = True
        print(f"\n### {title} on {stack}\n")
        print("| MPI Ranks | Ranks Per Node | Threads/Rank | RAM Usage Per Node | Run Time | OMP_PLACES | run id |")
        print("|-|-|-|-|-|-|-|")
        for k in sorted(k for k in best if k[0] == stack):
            t, rss, rid = best[k]
            ram = f"{rss:.2f} GB" if rss is not None else "n/a"
            print(f"| {k[1]} | {k[2]} | {k[3]} | {ram} | {t:.1f} s | {k[4]} | {rid} |")
if not found:
    print("no valid exahype2/exagrype runs recorded yet")
