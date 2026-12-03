"""Offline tests: no cluster, no compilers, no network needed."""
import json
from pathlib import Path

import pytest

from hpctools import bench as B
from hpctools import results
from hpctools import software as S
from hpctools.config import HpcError


@pytest.fixture(autouse=True)
def _roots(tmp_path, monkeypatch):
    monkeypatch.setenv("HPC_ROOT", str(tmp_path / "root"))
    monkeypatch.setenv("HPC_WORK", str(tmp_path / "work"))


def test_all_stacks_and_recipes_load():
    names = S.all_stack_names()
    assert names, "no stacks defined"
    for n in names:
        S.load_stack(n)


def test_variant_and_prefix_naming():
    st = S.load_stack("os-gcc14-ompi5-openblas")
    by_pkg = {b.pkg.name: b for b in st.builds}
    assert by_pkg["openmpi"].variant == "gcc14-znver5"
    assert by_pkg["openblas"].variant == "gcc14"          # tuned: false drops the profile
    assert by_pkg["fftw"].variant == "gcc14-openmpi5.0.6-znver5"   # mpi optional -> used
    assert str(by_pkg["openblas"].prefix).endswith("sw/openblas/0.3.28/gcc14")


def test_option_changes_variant():
    pkg = S.load_package("openblas")
    b = S.Build(pkg, "0.3.28", ("gcc", "14"), None, "znver5", {"threading": "pthreads"})
    assert b.variant == "gcc14-threading_pthreads"
    with pytest.raises(HpcError):
        S.Build(pkg, "0.3.28", ("gcc", "14"), None, "znver5", {"threading": "bogus"}).variant  # noqa: B018


def test_unsupported_compiler_is_rejected(tmp_path, monkeypatch):
    stacks = tmp_path / "stacks"
    stacks.mkdir()
    (stacks / "bad.yml").write_text(
        "name: bad\nclass: open\ncompiler: gcc@14\nprofile: znver5\nlibs: [aocl@5.0.0]\n")
    monkeypatch.setattr(S, "stack_dir", lambda: stacks)
    pk = tmp_path / "pk" / "aocl"
    pk.mkdir(parents=True)
    (pk / "package.yml").write_text(
        "name: aocl\nkind: library\ncompilers: [aocc]\nversions: {'5.0.0': {}}\n")
    monkeypatch.setenv("HPC_PACKAGES_PATH", str(tmp_path / "pk"))
    with pytest.raises(HpcError, match="supports compilers"):
        S.load_stack("bad")


def test_stack_name_must_match_filename(tmp_path, monkeypatch):
    stacks = tmp_path / "stacks"
    stacks.mkdir()
    (stacks / "a.yml").write_text("name: b\ncompiler: gcc@14\n")
    monkeypatch.setattr(S, "stack_dir", lambda: stacks)
    with pytest.raises(HpcError, match="must equal the file name"):
        S.load_stack("a")


def test_all_benchmark_manifests_are_valid():
    for n in B.list_benchmarks():
        assert B.check_manifest(B.load_benchmark(n)) == [], n


def test_manifest_errors_are_reported():
    b = B.load_benchmark("blas-dgemm")
    bad = B.Benchmark("blas-dgemm", b.path, {**b.meta, "needs": ["warp-drive"], "metrics": []})
    errs = B.check_manifest(bad)
    assert any("warp-drive" in e for e in errs)
    assert any("primary" in e for e in errs)


def test_stack_resolution_by_capability_and_class():
    b = B.load_benchmark("blas-dgemm")
    names = {s.name for s in B.resolve_stacks(b)}
    assert "os-gcc14-openblas" in names and "vendor-aocc5-ompi5-aocl" in names
    assert "os-gcc14-ompi5-blis" in names                  # BLIS provides blas
    vendor_only = B.Benchmark("x", b.path, {**b.meta, "class": "vendor"})
    assert all(s.klass == "vendor" for s in B.resolve_stacks(vendor_only))
    lapack = B.Benchmark("x", b.path, {**b.meta, "needs": ["c", "lapack"]})
    assert "os-gcc14-ompi5-blis" not in {s.name for s in B.resolve_stacks(lapack)}


def test_metric_extraction(tmp_path):
    (tmp_path / "stdout.txt").write_text("GFLOPS=10.5\nGFLOPS=12.25\nMAX_REL_ERR=1.5e-13\n")
    m = results.extract_metrics(B.load_benchmark("blas-dgemm").meta, tmp_path)
    assert m == {"gflops": 12.25, "max_rel_err": 1.5e-13}


def _fake_result(root: Path, stack: str, gflops, valid=True, args=None):
    d = root / "blas-dgemm" / stack / f"p-{gflops}"
    d.mkdir(parents=True)
    (d / "result.json").write_text(json.dumps({
        "preset": "single-node", "stack": stack, "valid": valid, "args": args or {"N": "8192"},
        "metrics": {"gflops": gflops}}))


def test_compare_ranks_and_excludes_invalid(tmp_path):
    _fake_result(tmp_path, "a", 100.0)
    _fake_result(tmp_path, "b", 150.0)
    _fake_result(tmp_path, "b", 999.0, valid=False)
    _fake_result(tmp_path, "a", 50.0, args={"N": "1024"})
    text = results.compare("blas-dgemm", root=tmp_path)
    lines = [row for row in text.splitlines() if row.startswith("| single-node")]
    big = next(row for row in lines if "N=8192" in row)
    assert "| b |" in big and "150" in big and "999" not in text
    assert any("N=1024" in row for row in lines)            # different args never share a row
    assert "1 invalid" in text
