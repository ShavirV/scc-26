"""`hpc` command line interface."""
from __future__ import annotations

import argparse
import json
import os
import shlex
import sys
from pathlib import Path

from . import bench as B
from . import hw, results
from . import software as S
from .config import HpcError, hpc_root


def _jobs(args: argparse.Namespace) -> int:
    return args.jobs or os.cpu_count() or 4


def _kv(items: list[str]) -> dict[str, str]:
    out = {}
    for it in items or []:
        if "=" not in it:
            raise HpcError(f"expected KEY=VALUE, got '{it}'")
        k, v = it.split("=", 1)
        out[k] = v
    return out


# --------------------------------------------------------------------------- sw
def cmd_sw_list(_a):
    for p in S.all_packages():
        print(f"{p.name:12} {p.kind:9} versions={','.join(p.meta.get('versions', {}))} "
              f"provides={','.join(p.provides)}")


def cmd_sw_stacks(_a):
    for n in S.all_stack_names():
        s = S.load_stack(n)
        ready = "ready" if all(b.installed() for b in s.builds) else "not built"
        print(f"{n:34} {s.klass:7} {ready:10} caps={','.join(sorted(s.capabilities))}")


def _selected(a) -> list[S.Stack]:
    names = S.all_stack_names() if a.all else a.stack
    if not names:
        raise HpcError("give --stack NAME (repeatable) or --all")
    return [S.load_stack(n) for n in names]


def cmd_sw_plan(a):
    for b in S.plan(_selected(a)):
        print(f"{'installed' if b.installed() else 'MISSING  '}  {b.key}  ->  {b.prefix}")


def cmd_sw_fetch(a):
    from .fetch import fetch
    for b in S.plan(_selected(a)):
        info = b.pkg.version(b.version)
        if info.get("url"):
            fetch(info["url"], info.get("sha256", ""), info.get("filename", ""), a.trust_first_use)


def cmd_sw_build(a):
    stacks = _selected(a)
    built = 0
    for b in S.plan(stacks):
        # build against the first stack containing this component (same compiler/MPI/profile)
        owner = next(s for s in stacks if any(x.key == b.key for x in s.builds))
        owner_b = next(x for x in owner.builds if x.key == b.key)
        built += S.build_one(owner_b, owner, jobs=_jobs(a), force=a.force,
                             trust_first_use=a.trust_first_use)
    for s in stacks:
        S.write_stack_module(s)
    print(f"done: {built} component(s) built; stack modules written to {hpc_root()}/modulefiles/stack")


def cmd_sw_modules(a):
    for s in _selected(a):
        print(S.write_stack_module(s))


def cmd_sw_check(_a):
    n = 0
    for name in S.all_stack_names():
        S.load_stack(name)
        n += 1
    print(f"{n} stack definition(s) valid; {len(S.all_packages())} recipe(s) loaded")


# --------------------------------------------------------------------------- env / hw
def cmd_env(a):
    exp = S.stack_exports(S.load_stack(a.stack))
    for k, v in exp["setenv"].items():
        print(f"export {k}={shlex.quote(v)}")
    for var, paths in exp["prepend_path"].items():
        print(f'export {var}={shlex.quote(":".join(paths))}"${{{var}:+:${var}}}"')


def cmd_verify_links(a):
    from . import linkcheck as L
    stack = S.load_stack(a.stack)
    bins = [Path(b) for b in a.binary]
    if a.install_dir:
        d = Path(a.install_dir) / "bin"
        bins += [p for p in sorted(d.glob("*")) if p.is_file() and os.access(p, os.X_OK)] \
            if d.is_dir() else []
    if not bins and not a.run_cmd:
        raise HpcError("nothing to check: give binaries, --install-dir with bin/, or --run CMD")
    rep = L.verify(bins, stack, shlex.split(a.run_cmd) if a.run_cmd else None)
    if a.out:
        Path(a.out).write_text(json.dumps(rep, indent=2))
    for path, r in {**rep["binaries"], **({"runtime": rep["runtime"]} if "runtime" in rep else {})}.items():
        for t in r["tracked"]:
            print(f"  {path}: {t['family']:6} {t['lib']} -> {t['path']}")
        for pr in r["problems"]:
            print(f"  PROBLEM {path}: {pr}")
    print("link check:", "OK" if rep["ok"] else "FAILED")
    return 0 if rep["ok"] else 1


def cmd_hw(a):
    print(json.dumps(hw.detect(full=a.full), indent=2))


def cmd_hw_snapshot(_a):
    print(json.dumps(hw.snapshot(), indent=2))


# --------------------------------------------------------------------------- bench
def cmd_bench_list(_a):
    for n in B.list_benchmarks():
        b = B.load_benchmark(n)
        print(f"{n:20} needs={','.join(b.meta.get('needs', []))}  {b.meta.get('description', '')}")


def cmd_bench_check(a):
    names = [a.name] if a.name else B.list_benchmarks()
    bad = 0
    for n in names + (["_template"] if not a.name else []):
        try:
            b = B.load_benchmark(n)
        except HpcError as exc:
            print(f"FAIL {n}: {exc}")
            bad += 1
            continue
        errs = B.check_manifest(b) if n != "_template" else B.check_manifest(
            B.Benchmark("_template", b.path, {**b.meta, "name": "_template"}))
        for e in errs:
            print(f"FAIL {n}: {e}")
        bad += bool(errs)
        if not errs:
            print(f"ok   {n}")
    return 1 if bad else 0


def cmd_bench_new(a):
    import re
    import shutil

    from .config import bench_dir
    dest = bench_dir() / a.name
    if not re.fullmatch(r"[a-z0-9][a-z0-9-]*", a.name):
        raise HpcError("benchmark names are lowercase letters, digits and dashes")
    if dest.exists():
        raise HpcError(f"{dest} already exists")
    shutil.copytree(bench_dir() / "_template", dest)
    manifest = dest / "benchmark.yml"
    manifest.write_text(manifest.read_text().replace("name: _template", f"name: {a.name}", 1))
    print(f"created {dest}; edit benchmark.yml, build.sh, run.sh, validate.sh and README.md")


def cmd_bench_stacks(a):
    b = B.load_benchmark(a.name)
    for s in B.resolve_stacks(b):
        print(f"{s.name:34} {s.klass:7} {'ready' if all(c.installed() for c in s.builds) else 'not built'}")


def _stacks_for(a, b) -> list[S.Stack]:
    if a.all_stacks:
        stacks = B.resolve_stacks(b, only_ready=True)
        globs = getattr(a, "stacks", None) or []
        if globs:
            import fnmatch
            stacks = [s for s in stacks if any(fnmatch.fnmatch(s.name, g) for g in globs)]
        return stacks
    if not a.stack:
        raise HpcError("give --stack NAME or --all-stacks")
    return [B.get_stack_for(b, a.stack)]


def cmd_bench_build(a):
    b = B.load_benchmark(a.name)
    for s in _stacks_for(a, b):
        B.build(b, s, _jobs(a), a.force, a.trust_first_use)


def cmd_bench_run(a):
    b = B.load_benchmark(a.name)
    args = _kv(a.arg)
    for _ in range(max(1, a.repeat)):
        for s in _stacks_for(a, b):
            rdir = B.prepare_run(b, s, a.preset, args, a.tag)
            script = B.job_script(b, s, a.preset, rdir, args)
            job = B.submit(script, local=a.local, wait=a.wait)
            print(f"submitted {b.name} {s.name} {a.preset}: job {job}  results -> {rdir}")


def cmd_bench_experiment(a):
    """Build -> run (repeated, one job at a time) -> compare, over every compatible built stack."""
    b = B.load_benchmark(a.name)
    a.all_stacks = True
    stacks = _stacks_for(a, b)
    if not stacks:
        raise HpcError(f"no compatible, installed stack for {b.name} (see `hpc bench stacks {b.name}`)")
    args = _kv(a.arg)
    failed = []
    for s in stacks:
        try:
            B.build(b, s, _jobs(a), False, a.trust_first_use)
        except HpcError as exc:
            print(f"[fail]  {b.name} on {s.name}: {exc}")
            failed.append(s.name)
    for rep in range(max(1, a.repeat)):
        for s in stacks:
            if s.name in failed:
                continue
            rdir = B.prepare_run(b, s, a.preset, args, a.tag)
            script = B.job_script(b, s, a.preset, rdir, args)
            job = B.submit(script, local=a.local, wait=True)     # sequential: runs never disturb each other
            print(f"[run {rep + 1}/{a.repeat}] {b.name} {s.name} {a.preset}: job {job}  results -> {rdir}")
    text = results.compare(a.name, a.preset, None, False)
    print(text)
    if a.report:
        Path(a.report).write_text(text)
    if failed:
        print(f"build failed for: {', '.join(failed)}")
        return 1
    return 0


def cmd_bench_finalize(a):
    results.finalize(Path(a.run_dir))


def cmd_bench_compare(a):
    text = results.compare(a.name, a.preset, a.metric, a.include_invalid)
    print(text)
    if a.report:
        Path(a.report).write_text(text)
        print(f"written {a.report}")


def cmd_bench_collect(a):
    rows = results.collect(a.name)
    for r in rows:
        pm = r["primary_metric"]
        print(f"{r['run_id']:28} {r['stack']:30} {r['preset']:14} "
              f"{'valid  ' if r['valid'] else 'INVALID'} {pm}={r['metrics'].get(pm)}")
    if a.export:
        as_csv = a.export.endswith(".csv")
        Path(a.export).write_text(results.to_csv(rows) if as_csv else json.dumps(rows, indent=2))
        print(f"{len(rows)} result(s) exported to {a.export}")


# --------------------------------------------------------------------------- parser
def build_parser() -> argparse.ArgumentParser:
    p = argparse.ArgumentParser(prog="hpc", description="HPC cluster software & benchmark tooling")
    sub = p.add_subparsers(dest="group", required=True)

    sw = sub.add_parser("sw", help="software stacks").add_subparsers(dest="cmd", required=True)
    sw.add_parser("list", help="list recipes").set_defaults(fn=cmd_sw_list)
    sw.add_parser("stacks", help="list stacks and build state").set_defaults(fn=cmd_sw_stacks)
    sw.add_parser("check", help="validate all stacks/recipes").set_defaults(fn=cmd_sw_check)
    for name, fn, hlp in (("plan", cmd_sw_plan, "show what would be built"),
                          ("fetch", cmd_sw_fetch, "download sources into the cache"),
                          ("build", cmd_sw_build, "build + install + write modules"),
                          ("modules", cmd_sw_modules, "(re)write stack modulefiles")):
        sp = sw.add_parser(name, help=hlp)
        sp.add_argument("--stack", action="append", help="stack name (repeatable)")
        sp.add_argument("--all", action="store_true", help="all stacks")
        sp.add_argument("-j", "--jobs", type=int)
        sp.add_argument("--force", action="store_true")
        sp.add_argument("--trust-first-use", action="store_true",
                        help="accept unpinned sources and print their sha256")
        sp.set_defaults(fn=fn)

    e = sub.add_parser("env", help="print shell exports equivalent to loading a stack module")
    e.add_argument("--stack", required=True)
    e.set_defaults(fn=cmd_env)

    v = sub.add_parser("verify-links", help="check which BLAS/LAPACK/FFT/MPI libs binaries really use")
    v.add_argument("--stack", required=True)
    v.add_argument("binary", nargs="*")
    v.add_argument("--install-dir", help="check every executable in <dir>/bin")
    v.add_argument("--out", help="write JSON report")
    v.add_argument("--run", dest="run_cmd", help="also run this command and record libs loaded at runtime")
    v.set_defaults(fn=cmd_verify_links)

    h = sub.add_parser("hw", help="hardware facts").add_subparsers(dest="cmd", required=True)
    d = h.add_parser("detect", help="print CPU/NUMA/memory/governor facts as JSON")
    d.add_argument("--full", action="store_true", help="include lscpu/numactl/dmidecode/lstopo dumps")
    d.set_defaults(fn=cmd_hw)
    h.add_parser("snapshot", help="print CPU MHz/temperature/load right now as JSON").set_defaults(
        fn=cmd_hw_snapshot)

    bn = sub.add_parser("bench", help="benchmarks").add_subparsers(dest="cmd", required=True)
    bn.add_parser("list").set_defaults(fn=cmd_bench_list)
    c = bn.add_parser("check", help="validate benchmark manifest(s)")
    c.add_argument("name", nargs="?")
    c.set_defaults(fn=cmd_bench_check)
    nw = bn.add_parser("new", help="scaffold benchmarks/<name> from the template")
    nw.add_argument("name")
    nw.set_defaults(fn=cmd_bench_new)
    s = bn.add_parser("stacks", help="stacks that can run a benchmark")
    s.add_argument("name")
    s.set_defaults(fn=cmd_bench_stacks)
    for name, fn in (("build", cmd_bench_build), ("run", cmd_bench_run)):
        sp = bn.add_parser(name)
        sp.add_argument("name")
        sp.add_argument("--stack")
        sp.add_argument("--all-stacks", action="store_true", help="every compatible, built stack")
        if name == "build":
            sp.add_argument("-j", "--jobs", type=int)
            sp.add_argument("--force", action="store_true")
            sp.add_argument("--trust-first-use", action="store_true")
        else:
            sp.add_argument("--preset", required=True)
            sp.add_argument("--arg", action="append", help="KEY=VALUE -> HPC_ARG_KEY")
            sp.add_argument("--tag", default="")
            sp.add_argument("--local", action="store_true", help="run directly, no Slurm")
            sp.add_argument("--wait", action="store_true", help="block until the job ends")
            sp.add_argument("--repeat", type=int, default=1, help="submit each configuration N times")
            sp.add_argument("--stacks", action="append", help="with --all-stacks: only stacks matching GLOB")
        sp.set_defaults(fn=fn)
    ex = bn.add_parser("experiment",
                       help="build + run (sequentially, repeated) + compare over all compatible stacks")
    ex.add_argument("name")
    ex.add_argument("--preset", required=True)
    ex.add_argument("--stacks", action="append", help="only stacks matching this glob (repeatable)")
    ex.add_argument("--repeat", type=int, default=3, help="runs per stack (default 3)")
    ex.add_argument("--arg", action="append", help="KEY=VALUE -> HPC_ARG_KEY")
    ex.add_argument("--tag", default="")
    ex.add_argument("--local", action="store_true", help="run directly, no Slurm")
    ex.add_argument("-j", "--jobs", type=int)
    ex.add_argument("--trust-first-use", action="store_true")
    ex.add_argument("--report", help="also write the comparison table to this markdown file")
    ex.set_defaults(fn=cmd_bench_experiment)
    f = bn.add_parser("finalize", help="(internal) parse results of a finished run")
    f.add_argument("run_dir")
    f.set_defaults(fn=cmd_bench_finalize)
    col = bn.add_parser("collect", help="list recorded runs")
    col.add_argument("name")
    col.add_argument("--export", help="write all results to a file (.csv = flat table, anything else = JSON)")
    col.set_defaults(fn=cmd_bench_collect)
    cmp_ = bn.add_parser("compare", help="rank stacks for a benchmark")
    cmp_.add_argument("name")
    cmp_.add_argument("--preset")
    cmp_.add_argument("--metric")
    cmp_.add_argument("--include-invalid", action="store_true")
    cmp_.add_argument("--report", help="also write the table to this markdown file")
    cmp_.set_defaults(fn=cmd_bench_compare)
    return p


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    try:
        return args.fn(args) or 0
    except HpcError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
