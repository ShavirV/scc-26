"""Hardware detection: facts that explain benchmark results (and catch BIOS drift)."""
from __future__ import annotations

import json
import platform
import shutil
import subprocess
from pathlib import Path


def _run(cmd: list[str]) -> str:
    if not shutil.which(cmd[0]):
        return ""
    try:
        return subprocess.run(cmd, capture_output=True, text=True, timeout=30, check=False).stdout
    except (OSError, subprocess.SubprocessError):
        return ""


def _read(path: str) -> str:
    try:
        return Path(path).read_text().strip()
    except OSError:
        return ""


def detect(full: bool = False) -> dict:
    lscpu: dict[str, str] = {}
    for item in json.loads(_run(["lscpu", "-J"]) or '{"lscpu": []}')["lscpu"]:
        lscpu[item["field"].rstrip(":")] = item["data"]
    mem_kb = 0
    for line in _read("/proc/meminfo").splitlines():
        if line.startswith("MemTotal:"):
            mem_kb = int(line.split()[1])
    info = {
        "hostname": platform.node(),
        "kernel": platform.release(),
        "cpu_model": lscpu.get("Model name", ""),
        "sockets": lscpu.get("Socket(s)", ""),
        "cores_per_socket": lscpu.get("Core(s) per socket", ""),
        "threads_per_core": lscpu.get("Thread(s) per core", ""),
        "numa_nodes": lscpu.get("NUMA node(s)", ""),
        "l3_cache": lscpu.get("L3", ""),
        "mem_total_gib": round(mem_kb / 1048576, 1),
        "smt": _read("/sys/devices/system/cpu/smt/control"),
        "governor": _read("/sys/devices/system/cpu/cpu0/cpufreq/scaling_governor"),
        "cpufreq_driver": _read("/sys/devices/system/cpu/cpu0/cpufreq/scaling_driver"),
        "thp": _read("/sys/kernel/mm/transparent_hugepage/enabled"),
        "numa_balancing": _read("/proc/sys/kernel/numa_balancing"),
        "gcc_march_native": _gcc_march(),
    }
    if full:
        info["lscpu"] = lscpu
        info["numactl"] = _run(["numactl", "-H"])
        info["memory_devices"] = _run(["dmidecode", "-t", "memory"])  # needs root; empty otherwise
        info["lstopo"] = _run(["lstopo-no-graphics", "--no-io"])
    return info


def _gcc_march() -> str:
    out = _run(["gcc", "-march=native", "-Q", "--help=target"])
    for line in out.splitlines():
        if line.strip().startswith("-march="):
            return line.split()[-1]
    return ""


def summary() -> dict:
    """Small subset recorded in every result."""
    keys = ("hostname", "cpu_model", "sockets", "cores_per_socket", "threads_per_core",
            "numa_nodes", "mem_total_gib", "kernel", "smt", "governor", "thp")
    d = detect()
    return {k: d[k] for k in keys}
