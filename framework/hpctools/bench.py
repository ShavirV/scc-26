"""Benchmark manifests, stack resolution, build and Slurm submission."""
from __future__ import annotations

import fnmatch
import json
import os
import shlex
import subprocess
import time
from dataclasses import dataclass
from pathlib import Path

from . import hw
from .config import REPO, HpcError, bench_dir, load_yaml, sha256_tree, work_dir
from .fetch import fetch
from .software import Stack, all_stack_names, load_stack, opt_flags, stack_env

SCRIPT_KEYS = ("build", "run", "validate")
KNOWN_CAPS = {"c", "cxx", "fortran", "openmp", "mpi", "blas", "lapack", "fft", "hdf5", "netcdf", "petsc",
              "h5hut"}


@dataclass
class Benchmark:
    name: str
    path: Path
    meta: dict

    @property
    def presets(self) -> dict:
        return self.meta.get("run", {}).get("presets", {})

    def script(self, key: str) -> Path | None:
        rel = (self.meta.get(key) or {}).get("script")
        return (self.path / rel) if rel else None


def load_benchmark(name: str) -> Benchmark:
    path = bench_dir() / name
    manifest = path / "benchmark.yml"
    if not manifest.exists():
        raise HpcError(f"no benchmark '{name}' (expected {manifest})")
    return Benchmark(name, path, load_yaml(manifest))


def list_benchmarks() -> list[str]:
    return sorted(p.name for p in bench_dir().iterdir()
                  if (p / "benchmark.yml").exists() and not p.name.startswith("_"))


def check_manifest(b: Benchmark) -> list[str]:
    """Return a list of problems (empty = OK). Used by `hpc bench check` and CI."""
    m, errs = b.meta, []
    if m.get("name") != b.name:
        errs.append(f"name '{m.get('name')}' must equal directory name '{b.name}'")
    if not m.get("description"):
        errs.append("description is required")
    if m.get("class", "any") not in ("any", "open", "vendor"):
        errs.append("class must be any|open|vendor")
    for cap in m.get("needs", []):
        if cap not in KNOWN_CAPS:
            errs.append(f"unknown capability '{cap}' in needs (known: {sorted(KNOWN_CAPS)})")
    for key in ("build", "run"):
        s = b.script(key)
        if s is None:
            errs.append(f"{key}.script is required")
        elif not s.exists():
            errs.append(f"{key}.script '{s.name}' does not exist")
    v = b.script("validate")
    if v is not None and not v.exists():
        errs.append(f"validate.script '{v.name}' does not exist")
    if not b.presets:
        errs.append("run.presets must define at least one preset")
    for pname, p in b.presets.items():
        for req in ("nodes", "ntasks_per_node"):
            if req not in p:
                errs.append(f"preset '{pname}': '{req}' is required")
    primaries = [x for x in m.get("metrics", []) if x.get("primary")]
    if len(primaries) != 1:
        errs.append("exactly one metric must have primary: true")
    for x in m.get("metrics", []):
        for req in ("name", "regex", "better"):
            if req not in x:
                errs.append(f"metric {x.get('name', '?')}: '{req}' is required")
        if x.get("better") not in (None, "higher", "lower"):
            errs.append(f"metric {x.get('name')}: better must be higher|lower")
    return errs


# --------------------------------------------------------------------------- stacks
def resolve_stacks(b: Benchmark, only_ready: bool = False) -> list[Stack]:
    needs = set(b.meta.get("needs", []))
    allow = (b.meta.get("stacks") or {}).get("allow") or []
    deny = (b.meta.get("stacks") or {}).get("deny") or []
    klass = b.meta.get("class", "any")
    out = []
    for name in all_stack_names():
        if allow and not any(fnmatch.fnmatch(name, g) for g in allow):
            continue
        if any(fnmatch.fnmatch(name, g) for g in deny):
            continue
        try:
            s = load_stack(name)
        except HpcError:
            continue
        if klass != "any" and s.klass != klass:
            continue
        if not needs <= s.capabilities:
            continue
        if only_ready and not all(c.installed() for c in s.builds):
            continue
        out.append(s)
    return out


def get_stack_for(b: Benchmark, name: str) -> Stack:
    for s in resolve_stacks(b):
        if s.name == name:
            return s
    raise HpcError(f"stack '{name}' is not compatible with benchmark '{b.name}' "
                   f"(see `hpc bench stacks {b.name}`)")


# --------------------------------------------------------------------------- build
def build_dir(b: Benchmark, stack: Stack) -> Path:
    return work_dir() / "build" / b.name / stack.name


def bench_env(b: Benchmark, stack: Stack) -> dict[str, str]:
    env = stack_env(stack)
    env.update({"HPC_BENCH": b.name, "HPC_BENCH_DIR": str(b.path),
                "HPC_BUILD_DIR": str(build_dir(b, stack)),
                "HPC_INSTALL_DIR": str(build_dir(b, stack) / "install")})
    return env


def build(b: Benchmark, stack: Stack, jobs: int, force: bool = False,
          trust_first_use: bool = False) -> bool:
    bdir = build_dir(b, stack)
    stamp = bdir / ".stamp"
    want = sha256_tree(b.path) + stack.name
    if stamp.exists() and stamp.read_text() == want and not force:
        print(f"[skip]  {b.name} on {stack.name} (up to date)")
        return False
    print(f"[build] {b.name} on {stack.name}")
    if bdir.exists():
        subprocess.run(["rm", "-rf", str(bdir)], check=True)
    bdir.mkdir(parents=True)
    env = bench_env(b, stack)
    env["HPC_JOBS"] = str(jobs)
    src = (b.meta.get("source") or {})
    if src.get("url"):
        archive = fetch(src["url"], src.get("sha256", ""), src.get("filename", ""), trust_first_use)
        sd = bdir / "src"
        sd.mkdir()
        if archive.suffix in (".c", ".h", ".txt", ".py"):
            (sd / archive.name).write_bytes(archive.read_bytes())
            env["HPC_SRC_DIR"] = str(sd)
        else:
            subprocess.run(["tar", "-xf", str(archive), "-C", str(sd)], check=True)
            kids = list(sd.iterdir())
            env["HPC_SRC_DIR"] = str(kids[0] if len(kids) == 1 and kids[0].is_dir() else sd)
    script = b.script("build")
    log = bdir / "build.log"
    with open(log, "w", encoding="utf-8") as fh:
        rc = subprocess.run(["bash", "-eo", "pipefail", str(script)], cwd=bdir, env=env,
                            stdout=fh, stderr=subprocess.STDOUT, check=False).returncode
    if rc != 0:
        raise HpcError(f"build failed (exit {rc}); see {log}")
    stamp.write_text(want)
    return True


# --------------------------------------------------------------------------- run
def _git(*args: str) -> str:
    try:
        return subprocess.run(["git", "-C", str(REPO), *args], capture_output=True, text=True,
                              check=False).stdout.strip()
    except OSError:
        return ""


def prepare_run(b: Benchmark, stack: Stack, preset: str, args: dict[str, str], tag: str) -> Path:
    if preset not in b.presets:
        raise HpcError(f"unknown preset '{preset}' (known: {', '.join(b.presets)})")
    if not (build_dir(b, stack) / ".stamp").exists():
        raise HpcError(f"{b.name} is not built for {stack.name}: "
                       f"run `hpc bench build {b.name} --stack {stack.name}`")
    stamp = time.strftime("%Y%m%dT%H%M%S", time.gmtime())
    for n in range(1000):           # runs started in the same second (--repeat) must not share a directory
        run_id = stamp + (f"-{n}" if n else "") + (f"-{tag}" if tag else "")
        rdir = work_dir() / "results" / b.name / stack.name / f"{preset}-{run_id}"
        try:
            rdir.mkdir(parents=True)
            break
        except FileExistsError:
            continue
    else:
        raise HpcError(f"cannot create a unique run directory under {rdir.parent}")
    p = b.presets[preset]
    merged_args = {**{k: str(v) for k, v in (p.get("args") or {}).items()}, **args}
    meta = {
        "benchmark": b.name, "stack": stack.name, "stack_class": stack.klass, "preset": preset,
        "tag": tag, "run_id": run_id, "args": merged_args, "bench_dir": str(b.path),
        "components": [c.key for c in stack.builds],
        "profile": stack.meta.get("profile", "generic"),
        "opt_flags": opt_flags(stack),
        "git_commit": _git("rev-parse", "HEAD"),
        "git_dirty": bool(_git("status", "--porcelain")), "user": os.environ.get("USER", ""),
        "submitted_at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
        "submit_host": hw.summary(), "resources": {k: p.get(k) for k in
                                                   ("nodes", "ntasks_per_node", "cpus_per_task")},
    }
    (rdir / "meta.json").write_text(json.dumps(meta, indent=2))
    return rdir


def job_script(b: Benchmark, stack: Stack, preset: str, rdir: Path, args: dict[str, str]) -> Path:
    p = b.presets[preset]
    meta = json.loads((rdir / "meta.json").read_text())
    sb = [f"--job-name={b.name}-{stack.name}"[:60],
          f"--nodes={p['nodes']}", f"--ntasks-per-node={p['ntasks_per_node']}",
          f"--cpus-per-task={p.get('cpus_per_task', 1)}",
          f"--time={p.get('time', '01:00:00')}", f"--partition={p.get('partition', 'compute')}",
          f"--output={rdir}/slurm-%j.out"]
    if p.get("exclusive", True):
        sb.append("--exclusive")
    sb += [str(x) for x in p.get("sbatch_extra", [])]
    exports: dict[str, str] = {f"HPC_ARG_{k.upper()}": v for k, v in meta["args"].items()}
    exports.update({k: str(v) for k, v in (p.get("env") or {}).items()})
    exports.update({"HPC_RUN_DIR": str(rdir), "HPC_PRESET": preset,
                    "HPC_NODES": str(p["nodes"]), "HPC_NTASKS_PER_NODE": str(p["ntasks_per_node"]),
                    "HPC_CPUS_PER_TASK": str(p.get("cpus_per_task", 1))})
    lines = ["#!/bin/bash", *[f"#SBATCH {x}" for x in sb], "set -uo pipefail",
             f"export HPC_ROOT={shlex.quote(str(os.environ.get('HPC_ROOT', '/opt/hpc')))}",
             f"export HPC_WORK={shlex.quote(str(work_dir()))}",
             f'eval "$({shlex.quote(str(REPO / "bin" / "hpc"))} env --stack {stack.name})"',
             f"export HPC_BENCH={b.name} HPC_BENCH_DIR={shlex.quote(str(b.path))}",
             f"export HPC_BUILD_DIR={shlex.quote(str(build_dir(b, stack)))}",
             f"export HPC_INSTALL_DIR={shlex.quote(str(build_dir(b, stack) / 'install'))}"]
    lines += [f"export {k}={shlex.quote(v)}" for k, v in exports.items()]
    hpc_bin = shlex.quote(str(REPO / "bin" / "hpc"))
    # Machine state before/after the run (CPU MHz, governor, temperatures, load): spots throttling and noise.
    lines += ['cd "$HPC_RUN_DIR"',
              f"{hpc_bin} hw snapshot > sys-before.json 2>/dev/null",
              "hpc_t0=$(date +%s.%N)",
              f"bash {shlex.quote(str(b.script('run')))} > stdout.txt 2> stderr.txt",
              'echo $? > run.status',
              "date +%s.%N | awk -v t0=\"$hpc_t0\" '{printf \"%.3f\\n\", $1 - t0}' > run.seconds",
              f"{hpc_bin} hw snapshot > sys-after.json 2>/dev/null"]
    v = b.script("validate")
    if v is not None:
        lines += [f"bash {shlex.quote(str(v))} > validation.txt 2>&1", "echo $? > validation.status"]
    if b.meta.get("link_check", {}).get("enabled", True):
        # Record which BLAS/LAPACK/FFT/MPI libraries the benchmark binaries really resolve.
        lines += [f"{hpc_bin} verify-links --stack {stack.name} --install-dir \"$HPC_INSTALL_DIR\" "
                  f"--out linkcheck.json > linkcheck.txt 2>&1", "echo $? > linkcheck.status"]
    lines += [f"{hpc_bin} bench finalize {shlex.quote(str(rdir))}"]
    path = rdir / "job.sbatch"
    path.write_text("\n".join(lines) + "\n")
    return path


def submit(script: Path, *, local: bool, wait: bool) -> str:
    if local:
        subprocess.run(["bash", str(script)], check=False)
        return "local"
    cmd = ["sbatch", "--parsable", *(["--wait"] if wait else []), str(script)]
    try:
        out = subprocess.run(cmd, capture_output=True, text=True, check=True)
    except FileNotFoundError as exc:
        raise HpcError("sbatch not found; use --local on a machine without Slurm") from exc
    except subprocess.CalledProcessError as exc:
        raise HpcError(f"sbatch failed: {exc.stderr.strip()}") from exc
    return out.stdout.strip()
