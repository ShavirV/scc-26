"""Verify which shared libraries a binary really resolves, instead of trusting the environment.

Static mode runs `ldd` under the stack environment. Runtime mode runs the command with
LD_DEBUG=libs and records every library the dynamic loader initialised (catches dlopen'd
BLAS/MPI plugins that ldd cannot see). A library of a tracked family (BLAS, LAPACK, FFT, MPI)
must come from a prefix of the stack component that provides that capability.
"""
from __future__ import annotations

import os
import re
import subprocess
from pathlib import Path

from .config import HpcError
from .software import Stack, stack_env

# capability -> regex over the library file name
FAMILIES: dict[str, re.Pattern[str]] = {
    "blas": re.compile(r"^lib(openblas\w*|blis\w*|flexiblas\w*|cblas|blas|mkl_rt|mkl_\w+)\.so"),
    "lapack": re.compile(r"^lib(lapack\w*|flame|lapacke)\.so"),
    "fft": re.compile(r"^lib(fftw3\w*|amdlibm|mkl_\w+)\.so"),
    "mpi": re.compile(r"^lib(mpi\w*|mpich\w*|open-rte|open-pal|pmix)\.so"),
}
SYSTEM_DIRS = ("/lib64", "/usr/lib64", "/lib", "/usr/lib")
_LDD = re.compile(r"^\s*(\S+)\s+=>\s+(\S+)")
_LD_DEBUG = re.compile(r"calling init:\s+(\S+)")


def _under(path: str, roots: list[str]) -> bool:
    real = os.path.realpath(path)
    return any(real == r or real.startswith(r.rstrip("/") + "/") for r in roots)


def static_libs(binary: Path, env: dict[str, str]) -> dict[str, str]:
    """name -> resolved path (or 'not found') as ldd resolves them under `env`."""
    try:
        out = subprocess.run(["ldd", str(binary)], env=env, capture_output=True, text=True,
                             check=False).stdout
    except OSError as exc:
        raise HpcError(f"ldd unavailable: {exc}") from exc
    libs: dict[str, str] = {}
    for line in out.splitlines():
        m = _LDD.match(line)
        if m:
            libs[m.group(1)] = m.group(2)
    return libs


def runtime_libs(cmd: list[str], env: dict[str, str]) -> dict[str, str]:
    proc = subprocess.run(cmd, env={**env, "LD_DEBUG": "libs"}, capture_output=True, text=True,
                          check=False)
    libs: dict[str, str] = {}
    for line in (proc.stderr + proc.stdout).splitlines():
        m = _LD_DEBUG.search(line)
        if m:
            libs[os.path.basename(m.group(1))] = m.group(1)
    return libs


def allowed_roots(stack: Stack) -> dict[str, list[str]]:
    """capability -> prefixes of stack components that provide it."""
    out: dict[str, list[str]] = {c: [] for c in FAMILIES}
    for b in stack.builds:
        for cap in b.pkg.provides:
            if cap in out:
                out[cap].append(str(b.prefix))
    return out


def check(libs: dict[str, str], stack: Stack) -> dict:
    """Classify resolved libraries. `ok` is False when a tracked library leaks from elsewhere."""
    roots = allowed_roots(stack)
    tracked, problems = [], []
    for name, path in sorted(libs.items()):
        for cap, rx in FAMILIES.items():
            if not rx.match(os.path.basename(name)):
                continue
            tracked.append({"lib": name, "path": path, "family": cap})
            if path == "not found":
                problems.append(f"{name}: not found")
            elif not roots[cap]:
                problems.append(f"{name}: stack provides no '{cap}' component but binary uses it")
            elif not _under(path, roots[cap]):
                problems.append(f"{name} -> {path}: outside the stack's {cap} prefix {roots[cap]}")
            elif path.startswith(SYSTEM_DIRS) and not any(r in ("/usr", "/") for r in roots[cap]):
                problems.append(f"{name} -> {path}: system copy shadows the stack")
    return {"ok": not problems, "tracked": tracked, "problems": problems}


def verify(binaries: list[Path], stack: Stack, runtime_cmd: list[str] | None = None) -> dict:
    env = stack_env(stack)
    report: dict = {"stack": stack.name, "binaries": {}, "ok": True}
    for b in binaries:
        res = check(static_libs(b, env), stack)
        report["binaries"][str(b)] = res
        report["ok"] &= res["ok"]
    if runtime_cmd:
        res = check(runtime_libs(runtime_cmd, env), stack)
        report["runtime"] = res
        report["ok"] &= res["ok"]
    return report
