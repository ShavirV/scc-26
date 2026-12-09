"""Offline tests: no cluster, no compilers, no network needed."""
import json
from pathlib import Path

import pytest

from hpctools import bench as B
from hpctools import results
from hpctools import software as S
from hpctools.config import REPO as REPO_ROOT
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


# --------------------------------------------------------------------------- link verification
def test_linkcheck_flags_leaked_system_blas():
    from hpctools import linkcheck as L
    st = S.load_stack("os-gcc14-openblas")
    blas_root = next(b for b in st.builds if b.pkg.name == "openblas").prefix
    good = {"libopenblas.so.0": f"{blas_root}/lib/libopenblas.so.0", "libm.so.6": "/lib64/libm.so.6"}
    assert L.check(good, st)["ok"]
    leaked = {"libopenblaso.so.0": "/usr/lib64/libopenblaso.so.0"}
    res = L.check(leaked, st)
    assert not res["ok"] and "outside" in res["problems"][0]
    assert not L.check({"libmpi.so.40": "/usr/lib64/libmpi.so.40"}, st)["ok"]   # no MPI in this stack


def test_linkcheck_system_stack_accepts_system_copy():
    from hpctools import linkcheck as L
    st = S.load_stack("os-gcc14-sysopenblas")
    assert L.check({"libopenblaso.so.0": "/usr/lib64/libopenblaso.so.0"}, st)["ok"]


def test_linkcheck_static_libs_parses_ldd(tmp_path):
    import shutil

    from hpctools import linkcheck as L
    if shutil.which("ldd") is None:
        pytest.skip("no ldd")
    libs = L.static_libs(Path("/bin/ls"), {"PATH": "/usr/bin:/bin"})
    assert any(k.startswith("libc.so") for k in libs)


def test_failed_linkcheck_invalidates_result(tmp_path):
    rdir = tmp_path / "work" / "results" / "blas-dgemm" / "s" / "smoke-1"
    rdir.mkdir(parents=True)
    (rdir / "meta.json").write_text(json.dumps({"benchmark": "blas-dgemm", "stack": "s", "preset": "smoke"}))
    (rdir / "stdout.txt").write_text("GFLOPS=10.0\nMAX_REL_ERR=1e-12\nCHECK PASSED\n")
    (rdir / "run.status").write_text("0")
    (rdir / "validation.status").write_text("0")
    (rdir / "linkcheck.status").write_text("1")
    assert results.finalize(rdir)["valid"] is False
    (rdir / "linkcheck.status").write_text("0")
    assert results.finalize(rdir)["valid"] is True


def test_new_validation_benchmarks_load():
    for n in ("mem-triad", "mpi-pingpong"):
        assert B.check_manifest(B.load_benchmark(n)) == []


# --------------------------------------------------------------------------- nationals integration
NATIONALS = ("hpl", "hpcg", "io500", "specfem3d", "ecsim", "wrf-conus12km", "wrf-supercell", "llamacpp",
             "exahype2", "matlab")


def test_every_nationals_benchmark_is_integrated():
    for n in NATIONALS:
        b = B.load_benchmark(n)
        assert B.check_manifest(b) == [], n
        for f in ("build.sh", "run.sh", "validate.sh", "README.md"):
            assert (b.path / f).is_file(), f"{n}/{f}"
        assert "smoke" in b.presets or "check" in b.presets, f"{n}: no quick preset"
        assert B.resolve_stacks(b), f"{n}: no compatible stack"


def test_nationals_stack_selection():
    def names(bench):
        return {s.name for s in B.resolve_stacks(B.load_benchmark(bench))}
    # WRF needs netcdf, ECsim-X needs petsc + h5hut: only the application stacks provide them
    assert names("wrf-conus12km") and all("-apps" in n for n in names("wrf-conus12km"))
    assert names("ecsim") and all("-apps" in n for n in names("ecsim"))
    # SPECFEM3D v4.1.1 must not get HDF5 >= 1.14.4
    for n in names("specfem3d"):
        hdf5 = next(b for b in S.load_stack(n).builds if b.pkg.name == "hdf5")
        assert hdf5.version == "1.14.2", n
    # no duplicated work: benchmarks that use no application library skip the application stacks
    assert not any("-apps" in n or "-specfem" in n for n in names("hpl") | names("hpcg") | names("llamacpp"))
    # HPL keeps both result classes available (one open-source and one vendor submission)
    assert {S.load_stack(n).klass for n in names("hpl")} == {"open", "vendor"}


def test_build_plan_keeps_stack_library_order():
    order = [b.pkg.name for b in S.plan([S.load_stack("os-gcc14-ompi5-apps")])]
    assert order.index("gcc") < order.index("openmpi") < order.index("hdf5")
    assert order.index("hdf5") < order.index("netcdf-c") < order.index("netcdf-fortran")
    assert order.index("hdf5") < order.index("h5hut") and order.index("openblas") < order.index("petsc")


def test_petsc_variant_follows_blas_option():
    def petsc(stack):
        return next(b for b in S.load_stack(stack).builds if b.pkg.name == "petsc")
    assert petsc("os-gcc14-ompi5-apps").prefix != petsc("vendor-gcc14-ompi5-aocl-apps").prefix


def test_repeated_runs_get_distinct_directories(tmp_path):
    b = B.load_benchmark("blas-dgemm")
    st = B.get_stack_for(b, "os-gcc14-openblas")
    bd = B.build_dir(b, st)
    bd.mkdir(parents=True)
    (bd / ".stamp").write_text("x")
    dirs = {B.prepare_run(b, st, "smoke", {}, "") for _ in range(3)}
    assert len(dirs) == 3
    meta = json.loads((next(iter(dirs)) / "meta.json").read_text())
    assert meta["profile"] == "znver5" and "-march=znver5" in meta["opt_flags"]


def test_csv_export_has_one_row_per_run_and_metric_columns():
    rows = [{"benchmark": "hpl", "stack": "a", "preset": "p", "valid": True,
             "metrics": {"gflops": 1.5, "n": 10}, "args": {"NB": "192"}, "components": ["gcc@14"],
             "slurm": {"job_id": "7", "nodelist": "compute[1-2]"}},
            {"benchmark": "hpl", "stack": "b", "preset": "p", "valid": False, "metrics": {"gflops": None}}]
    lines = results.to_csv(rows).strip().splitlines()
    assert len(lines) == 3
    header = lines[0].split(",")
    assert header[-2:] == ["gflops", "n"] and "wall_seconds" in header and "opt_flags" in header
    assert "NB=192" in lines[1] and "compute[1-2]" in lines[1]


def test_hw_snapshot_is_json_serialisable():
    from hpctools import hw
    snap = hw.snapshot()
    json.dumps(snap)
    assert "time" in snap or snap, "empty snapshot"


def _detect_target(tmp_path, flags, vendor):
    import subprocess
    info = tmp_path / "cpuinfo"
    info.write_text(f"vendor_id\t: {vendor}\nflags\t\t: {flags}\n")
    script = REPO_ROOT / "software" / "packages" / "openblas" / "detect-target.sh"
    out = subprocess.run(["bash", "-c", f'. "{script}"; hpc_openblas_detect_target'], env={"HPC_CPUINFO": str(info), "PATH": "/usr/bin:/bin"},
                         capture_output=True, text=True, check=True)
    return out.stdout.strip()


def test_openblas_target_detection(tmp_path):
    assert _detect_target(tmp_path, "fpu sse2 avx avx2 avx512f avx512_bf16", "AuthenticAMD") == "SKYLAKEX"   # Zen 5
    assert _detect_target(tmp_path, "fpu avx avx2 fma", "AuthenticAMD") == "ZEN"
    assert _detect_target(tmp_path, "fpu avx avx2 fma", "GenuineIntel") == "HASWELL"
    assert _detect_target(tmp_path, "fpu sse2", "GenuineIntel") == "GENERIC"
