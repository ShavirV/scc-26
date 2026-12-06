"""Metric extraction, result records and cross-stack comparison."""
from __future__ import annotations

import json
import os
import re
import statistics
from pathlib import Path

from .bench import load_benchmark
from .config import HpcError, work_dir


def extract_metrics(manifest: dict, rdir: Path) -> dict[str, float | None]:
    out: dict[str, float | None] = {}
    for m in manifest.get("metrics", []):
        f = rdir / m.get("file", "stdout.txt")
        text = f.read_text(errors="replace") if f.exists() else ""
        hits = re.findall(m["regex"], text, flags=re.MULTILINE)
        if not hits:
            out[m["name"]] = None
            continue
        pick = m.get("match", "last")
        raw = hits[0] if pick == "first" else hits[-1]
        raw = raw[0] if isinstance(raw, tuple) else raw
        try:
            out[m["name"]] = float(raw)
        except ValueError:
            out[m["name"]] = None
    return out


def _status(path: Path) -> int | None:
    try:
        return int(path.read_text().strip())
    except (OSError, ValueError):
        return None


def _number(path: Path) -> float | None:
    try:
        return float(path.read_text().strip())
    except (OSError, ValueError):
        return None


def _json(path: Path) -> dict | None:
    try:
        return json.loads(path.read_text())
    except (OSError, ValueError):
        return None


def finalize(rdir: Path) -> dict:
    meta = json.loads((rdir / "meta.json").read_text())
    b = load_benchmark(meta["benchmark"])
    run_rc = _status(rdir / "run.status")
    val_rc = _status(rdir / "validation.status")
    validation = "skipped" if val_rc is None else ("passed" if val_rc == 0 else "failed")
    link_rc = _status(rdir / "linkcheck.status")
    linkcheck = "skipped" if link_rc is None else ("passed" if link_rc == 0 else "failed")
    enforce = b.meta.get("link_check", {}).get("enforce", True)
    metrics = extract_metrics(b.meta, rdir)
    primary = next((m["name"] for m in b.meta.get("metrics", []) if m.get("primary")), None)
    valid = run_rc == 0 and validation != "failed" \
        and not (linkcheck == "failed" and enforce) and (primary is None or metrics.get(primary) is not None)
    result = {**meta, "run_exit_code": run_rc, "validation": validation,
              "linkcheck": linkcheck, "metrics": metrics, "primary_metric": primary, "valid": valid,
              "wall_seconds": _number(rdir / "run.seconds"),
              "system": {"before": _json(rdir / "sys-before.json"), "after": _json(rdir / "sys-after.json")},
              "slurm": {"job_id": os.environ.get("SLURM_JOB_ID"),
                        "nodelist": os.environ.get("SLURM_JOB_NODELIST")}}
    (rdir / "result.json").write_text(json.dumps(result, indent=2))
    state = "VALID" if valid else "INVALID"
    print(f"{meta['benchmark']} {meta['stack']} {meta['preset']}: {state} "
          f"validation={validation} {primary}={metrics.get(primary)}")
    return result


def collect(bench: str, root: Path | None = None) -> list[dict]:
    base = (root or work_dir() / "results") / bench
    return [json.loads(p.read_text()) for p in sorted(base.glob("*/*/result.json"))]


def compare(bench: str, preset: str | None = None, metric: str | None = None,
            include_invalid: bool = False, root: Path | None = None) -> str:
    b = load_benchmark(bench)
    spec = {m["name"]: m for m in b.meta.get("metrics", [])}
    metric = metric or next((n for n, m in spec.items() if m.get("primary")), None)
    if metric not in spec:
        raise HpcError(f"unknown metric '{metric}' (known: {', '.join(spec)})")
    higher = spec[metric]["better"] == "higher"
    groups: dict[tuple[str, str, str], list[float]] = {}
    skipped = 0
    for r in collect(bench, root):
        if preset and r["preset"] != preset:
            continue
        v = r["metrics"].get(metric)
        if v is None or (not r["valid"] and not include_invalid):
            skipped += 1
            continue
        args = " ".join(f"{k}={v}" for k, v in sorted(r.get("args", {}).items()))
        groups.setdefault((r["preset"], args, r["stack"]), []).append(v)
    if not groups:
        return f"No valid results for {bench} (skipped {skipped} invalid/incomplete runs).\n"
    unit = spec[metric].get("unit", "")
    rows = []
    for (pre, args, stack), vals in groups.items():
        best = max(vals) if higher else min(vals)
        rows.append((f"{pre} ({args})" if args else pre, stack, best, statistics.median(vals), len(vals)))
    out = [f"## {bench}: {metric} ({unit}, {'higher' if higher else 'lower'} is better)", "",
           "| preset (args) | stack | best | median | runs | vs best |", "|---|---|---:|---:|---:|---:|"]
    for pre in sorted({r[0] for r in rows}):
        sub = sorted((r for r in rows if r[0] == pre), key=lambda r: r[2], reverse=higher)
        ref = sub[0][2]
        for _, stack, best, med, n in sub:
            rel = (best / ref if higher else ref / best) * 100 if ref and best else 0
            out.append(f"| {pre} | {stack} | {best:.4g} | {med:.4g} | {n} | {rel:.1f}% |")
    if skipped:
        out += ["", f"_{skipped} invalid or incomplete runs excluded (use --include-invalid)._"]
    return "\n".join(out) + "\n"


def to_csv(rows: list[dict]) -> str:
    """Flat CSV of result records (one row per run; metrics become columns)."""
    import csv
    import io
    metric_names = sorted({k for r in rows for k in r.get("metrics", {})})
    cols = ["benchmark", "stack", "stack_class", "preset", "run_id", "tag", "valid", "validation",
            "linkcheck", "run_exit_code", "wall_seconds", "primary_metric", "profile", "opt_flags",
            "git_commit", "git_dirty",
            "submitted_at", "user", "slurm_job_id", "nodelist", "components", "args"]
    buf = io.StringIO()
    w = csv.writer(buf)
    w.writerow(cols + metric_names)
    for r in rows:
        flat = {**r, "slurm_job_id": (r.get("slurm") or {}).get("job_id"),
                "nodelist": (r.get("slurm") or {}).get("nodelist"),
                "components": " ".join(r.get("components", [])),
                "args": " ".join(f"{k}={v}" for k, v in sorted(r.get("args", {}).items()))}
        w.writerow([flat.get(c, "") for c in cols] + [r.get("metrics", {}).get(m, "") for m in metric_names])
    return buf.getvalue()
