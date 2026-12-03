"""Source download cache with sha256 pinning (offline-capable: copy the cache around)."""
from __future__ import annotations

import shutil
import urllib.request
from pathlib import Path

from .config import HpcError, hpc_root, sha256_file


def cache_dir() -> Path:
    d = hpc_root() / "cache" / "sources"
    d.mkdir(parents=True, exist_ok=True)
    return d


def fetch(url: str, sha256: str = "", filename: str = "", trust_first_use: bool = False) -> Path:
    """Return the cached file for *url*, downloading it if needed.

    An empty *sha256* means "not pinned yet": the build is refused unless
    trust_first_use is set, in which case the computed hash is printed so it can
    be copied into the recipe.
    """
    name = filename or url.rsplit("/", 1)[-1]
    dest = cache_dir() / name
    if not dest.exists():
        print(f"  fetching {url}")
        tmp = dest.with_suffix(dest.suffix + ".part")
        try:
            with urllib.request.urlopen(url, timeout=60) as r, open(tmp, "wb") as out:  # noqa: S310
                shutil.copyfileobj(r, out)
        except OSError as exc:
            tmp.unlink(missing_ok=True)
            raise HpcError(
                f"cannot download {url}: {exc}\n"
                f"Place the file at {dest} manually (offline mode) and retry."
            ) from exc
        tmp.rename(dest)
    actual = sha256_file(dest)
    if sha256:
        if actual != sha256:
            raise HpcError(f"sha256 mismatch for {dest}\n  expected {sha256}\n  actual   {actual}")
    elif trust_first_use:
        print(f"  UNPINNED {name}: sha256 {actual}  <- add this to the recipe")
    else:
        raise HpcError(
            f"{name} has no sha256 pin. Verify it, then either add\n  sha256: {actual}\n"
            "to the recipe or re-run with --trust-first-use."
        )
    return dest
