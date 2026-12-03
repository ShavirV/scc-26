"""Paths and small shared helpers."""
from __future__ import annotations

import hashlib
import os
from pathlib import Path

import yaml

REPO = Path(__file__).resolve().parents[2]


def hpc_root() -> Path:
    """Shared software root (NFS-exported from the head node on the cluster)."""
    return Path(os.environ.get("HPC_ROOT", "/opt/hpc"))


def work_dir() -> Path:
    """Per-user working area for benchmark builds and results."""
    return Path(os.environ.get("HPC_WORK", str(Path.home() / "hpc-work")))


def package_dirs() -> list[Path]:
    """Recipe search path; HPC_PACKAGES_PATH entries override the repository."""
    extra = [Path(p) for p in os.environ.get("HPC_PACKAGES_PATH", "").split(":") if p]
    return [*extra, REPO / "software" / "packages"]


def stack_dir() -> Path:
    return REPO / "software" / "stacks"


def bench_dir() -> Path:
    return REPO / "benchmarks"


def load_yaml(path: Path) -> dict:
    with open(path, encoding="utf-8") as fh:
        data = yaml.safe_load(fh)
    return data or {}


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def sha256_tree(*paths: Path) -> str:
    """Stable hash over the contents of files/directories (used for build stamps)."""
    h = hashlib.sha256()
    for root in paths:
        files = [root] if root.is_file() else sorted(p for p in root.rglob("*") if p.is_file())
        for f in files:
            h.update(str(f.relative_to(root if root.is_dir() else root.parent)).encode())
            h.update(f.read_bytes())
    return h.hexdigest()


class HpcError(Exception):
    """User-facing error: printed without a traceback."""
