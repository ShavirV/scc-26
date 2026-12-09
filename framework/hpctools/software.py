"""Software recipes, stacks, builds and modulefile generation.

Concepts
--------
package   recipe in software/packages/<name>/ (package.yml + optional build.sh)
stack     named, validated combination of compiler + MPI + libraries (software/stacks/)
build     one concrete install: package@version for a given compiler/MPI/profile/options,
          installed at $HPC_ROOT/sw/<pkg>/<version>/<variant>
"""
from __future__ import annotations

import fnmatch
import json
import os
import re
import subprocess
import sys
import tempfile
from dataclasses import dataclass, field
from pathlib import Path

from .config import (
    REPO,
    HpcError,
    hpc_root,
    load_yaml,
    package_dirs,
    sha256_file,
    sha256_tree,
    stack_dir,
)
from .fetch import fetch

KIND_ORDER = {"compiler": 0, "mpi": 1, "library": 2, "tool": 3}


# --------------------------------------------------------------------------- specs
def parse_spec(spec: str) -> tuple[str, str]:
    if "@" not in spec:
        raise HpcError(f"bad spec '{spec}': expected name@version")
    name, version = spec.split("@", 1)
    return name, version


def short_id(name: str, version: str, kind: str) -> str:
    """Compact identifier used inside variant strings (gcc@14.2.0 -> gcc14)."""
    if kind == "compiler":
        return f"{name}{version.split('.')[0]}"
    return f"{name}{version}"


# --------------------------------------------------------------------------- recipes
@dataclass
class Package:
    name: str
    path: Path
    meta: dict

    @property
    def kind(self) -> str:
        return self.meta["kind"]

    @property
    def provides(self) -> list[str]:
        return list(self.meta.get("provides", []))

    def version(self, version: str) -> dict:
        versions = self.meta.get("versions", {})
        if version not in versions:
            raise HpcError(f"{self.name}: version '{version}' not in recipe "
                           f"(known: {', '.join(versions) or 'none'})")
        return versions[version] or {}


def load_package(name: str) -> Package:
    for root in package_dirs():
        p = root / name / "package.yml"
        if p.exists():
            meta = load_yaml(p)
            if meta.get("kind") not in KIND_ORDER:
                raise HpcError(f"{p}: kind must be one of {sorted(KIND_ORDER)}")
            return Package(name, p.parent, meta)
    raise HpcError(f"no recipe for package '{name}' (searched {[str(d) for d in package_dirs()]})")


def all_packages() -> list[Package]:
    names: set[str] = set()
    for root in package_dirs():
        if root.is_dir():
            names |= {d.name for d in root.iterdir() if (d / "package.yml").exists()}
    return [load_package(n) for n in sorted(names)]


# --------------------------------------------------------------------------- builds
@dataclass
class Build:
    pkg: Package
    version: str
    compiler: tuple[str, str] | None = None
    mpi: tuple[str, str] | None = None
    profile: str = "generic"
    options: dict = field(default_factory=dict)

    # -- identity
    @property
    def full_options(self) -> dict:
        out = {k: v.get("default") for k, v in self.pkg.meta.get("options", {}).items()}
        out.update(self.options)
        for k, v in out.items():
            allowed = self.pkg.meta.get("options", {}).get(k, {}).get("values")
            if k not in self.pkg.meta.get("options", {}):
                raise HpcError(f"{self.pkg.name}: unknown option '{k}'")
            if allowed and v not in allowed:
                raise HpcError(f"{self.pkg.name}: option {k}={v} not in {allowed}")
        return out

    @property
    def variant(self) -> str:
        parts: list[str] = []
        if self.compiler:
            parts.append(short_id(*self.compiler, "compiler"))
        if self.mpi:
            parts.append(short_id(*self.mpi, "mpi"))
        if self.compiler and self.pkg.meta.get("tuned", True):
            parts.append(self.profile)
        defaults = {k: v.get("default") for k, v in self.pkg.meta.get("options", {}).items()}
        parts += [f"{k}_{v}" for k, v in sorted(self.full_options.items()) if v != defaults[k]]
        return "-".join(parts) or "default"

    @property
    def key(self) -> str:
        return f"{self.pkg.name}@{self.version}:{self.variant}"

    @property
    def prefix(self) -> Path:
        info = self.pkg.version(self.version)
        if info.get("system_prefix"):
            return Path(info["system_prefix"])
        return hpc_root() / "sw" / self.pkg.name / self.version / self.variant

    @property
    def state_dir(self) -> Path:
        """Where stamp/env.json live (never inside a system prefix)."""
        return hpc_root() / "sw" / ".state" / self.pkg.name / self.version / self.variant

    @property
    def module_name(self) -> str:
        v = self.version if self.variant == "default" else f"{self.version}-{self.variant}"
        return f"{self.pkg.name}/{v}"

    @property
    def env_file(self) -> Path:
        return self.state_dir / "env.json"

    def installed(self) -> bool:
        return self.env_file.exists() and (self.state_dir / "stamp.json").exists()

    def recipe_hash(self) -> str:
        return sha256_tree(self.pkg.path) + json.dumps(
            [self.version, self.variant, self.pkg.version(self.version)], sort_keys=True, default=str)


# --------------------------------------------------------------------------- stacks
@dataclass
class Stack:
    name: str
    meta: dict
    builds: list[Build]

    @property
    def klass(self) -> str:
        return self.meta.get("class", "open")

    @property
    def capabilities(self) -> set[str]:
        caps: set[str] = set()
        for b in self.builds:
            caps |= set(b.pkg.provides)
        return caps

    def build_of_kind(self, kind: str) -> Build | None:
        return next((b for b in self.builds if b.pkg.kind == kind), None)


def load_stack(name: str) -> Stack:
    path = stack_dir() / f"{name}.yml"
    if not path.exists():
        raise HpcError(f"unknown stack '{name}' (see `hpc sw stacks`)")
    meta = load_yaml(path)
    if meta.get("name") != name:
        raise HpcError(f"{path}: 'name' must equal the file name ('{name}')")
    profile = meta.get("profile", "generic")
    cname, cver = parse_spec(meta["compiler"])
    compiler = (cname, cver)
    mpi = parse_spec(meta["mpi"]) if meta.get("mpi") else None
    builds = [Build(load_package(cname), cver, None, None, profile)]
    if mpi:
        builds.append(Build(load_package(mpi[0]), mpi[1], compiler, None, profile,
                            (meta.get("options") or {}).get(mpi[0], {})))
    for spec in meta.get("libs", []):
        n, v = parse_spec(spec)
        pkg = load_package(n)
        req_mpi = pkg.meta.get("requires", {}).get("mpi", False)
        use_mpi = mpi if (req_mpi is True or (req_mpi == "optional" and mpi)) else None
        builds.append(Build(pkg, v, compiler, use_mpi, profile, (meta.get("options") or {}).get(n, {})))
    stack = Stack(name, meta, builds)
    validate_stack(stack)
    return stack


def all_stack_names() -> list[str]:
    return sorted(p.stem for p in stack_dir().glob("*.yml"))


def compat_rules() -> list[dict]:
    p = REPO / "software" / "compat.yml"
    return (load_yaml(p).get("deny") or []) if p.exists() else []


def validate_stack(stack: Stack) -> None:
    comp = stack.build_of_kind("compiler")
    if comp is None or comp.pkg.kind != "compiler":
        raise HpcError(f"stack {stack.name}: first component must be a compiler")
    if stack.klass not in ("open", "vendor"):
        raise HpcError(f"stack {stack.name}: class must be 'open' or 'vendor'")
    profiles = load_profiles()
    if stack.meta.get("profile", "generic") not in profiles:
        raise HpcError(f"stack {stack.name}: unknown profile (known: {sorted(profiles)})")
    family = comp.pkg.version(comp.version).get("family") or comp.pkg.meta.get("family")
    if family is None:
        raise HpcError(f"{comp.pkg.name}: compiler recipes must declare 'family'")
    for b in stack.builds[1:]:
        if b.pkg.kind == "compiler":
            raise HpcError(f"stack {stack.name}: only one compiler allowed")
        if b.pkg.meta.get("requires", {}).get("compiler", True) is False:
            continue
        compat = b.pkg.meta.get("compilers")
        if compat and comp.pkg.name not in compat:
            raise HpcError(f"stack {stack.name}: {b.pkg.name} supports compilers {compat}, "
                           f"not {comp.pkg.name}")
    ctx = {"compiler": comp.pkg.name, "mpi": (stack.build_of_kind("mpi") or comp).pkg.name
           if stack.build_of_kind("mpi") else None, "class": stack.klass}
    for rule in compat_rules():
        m = rule.get("match", {})
        pk = m.get("pkg")
        hits = [b for b in stack.builds if pk is None or fnmatch.fnmatch(b.pkg.name, pk)]
        if hits and all(ctx.get(k) == v for k, v in m.items() if k != "pkg"):
            raise HpcError(f"stack {stack.name} denied by software/compat.yml: {rule.get('reason', m)}")


def load_profiles() -> dict:
    return load_yaml(REPO / "software" / "profiles.yml").get("profiles", {})


# --------------------------------------------------------------------------- environment
def _subst(value: str, prefix: Path) -> str:
    return value.replace("{prefix}", str(prefix))


def render_env(build: Build) -> dict:
    """Resolve the recipe's `env:` block into a concrete descriptor."""
    spec = build.pkg.meta.get("env", {}) or {}
    version_info = build.pkg.version(build.version)
    spec = {**spec, **(version_info.get("env") or {})}
    setenv = {k: _subst(str(v), build.prefix) for k, v in (spec.get("setenv") or {}).items()}
    prepend = {k: [_subst(p, build.prefix) for p in (v if isinstance(v, list) else [v])]
               for k, v in (spec.get("prepend_path") or {}).items()}
    return {"module": build.module_name, "pkg": build.pkg.name, "kind": build.pkg.kind,
            "version": build.version, "variant": build.variant, "prefix": str(build.prefix),
            "provides": build.pkg.provides, "setenv": setenv, "prepend_path": prepend}


def apply_env(base: dict[str, str], descriptors: list[dict]) -> dict[str, str]:
    env = dict(base)
    for d in descriptors:
        env.update(d.get("setenv", {}))
        for var, paths in d.get("prepend_path", {}).items():
            env[var] = ":".join([*paths, *([env[var]] if env.get(var) else [])])
    return env


def descriptors(stack: Stack, upto: Build | None = None) -> list[dict]:
    out = []
    for b in stack.builds:
        if upto is not None and b is upto:
            break
        if not b.installed():
            raise HpcError(f"{b.key} is not installed; run `hpc sw build --stack {stack.name}`")
        out.append(json.loads(b.env_file.read_text()))
    return out


def compiler_family(stack: Stack) -> str:
    comp = stack.build_of_kind("compiler")
    return comp.pkg.version(comp.version).get("family") or comp.pkg.meta.get("family")


def opt_flags(stack: Stack) -> str:
    """The stack's optimisation flags (HPC_OPT_FLAGS); needs nothing installed."""
    prof = load_profiles()[stack.meta.get("profile", "generic")]
    return prof.get(compiler_family(stack), prof.get("gcc", "-O2"))


def stack_env(stack: Stack, base: dict[str, str] | None = None, upto: Build | None = None) -> dict[str, str]:
    """Environment equivalent to loading the stack module."""
    descs = descriptors(stack, upto)
    env = apply_env(dict(os.environ) if base is None else base, descs)
    env.update({
        "HPC_STACK": stack.name,
        "HPC_STACK_CLASS": stack.klass,
        "HPC_PROFILE": stack.meta.get("profile", "generic"),
        "HPC_COMPILER_FAMILY": compiler_family(stack),
        "HPC_OPT_FLAGS": opt_flags(stack),
    })
    return env


def stack_exports(stack: Stack) -> dict:
    """The variables a stack module sets (for the generated modulefile / `hpc env`)."""
    descs = descriptors(stack)
    comp = stack.build_of_kind("compiler")
    profiles = load_profiles()
    prof = profiles[stack.meta.get("profile", "generic")]
    family = comp.pkg.version(comp.version).get("family") or comp.pkg.meta.get("family")
    setenv = {k: v for d in descs for k, v in d.get("setenv", {}).items()}
    setenv.update({"HPC_STACK": stack.name, "HPC_STACK_CLASS": stack.klass,
                   "HPC_PROFILE": stack.meta.get("profile", "generic"),
                   "HPC_COMPILER_FAMILY": family,
                   "HPC_OPT_FLAGS": prof.get(family, prof.get("gcc", "-O2"))})
    prepend: dict[str, list[str]] = {}
    for d in descs:
        for var, paths in d.get("prepend_path", {}).items():
            prepend[var] = [*paths, *prepend.get(var, [])]
    return {"setenv": setenv, "prepend_path": prepend,
            "components": [d["module"] for d in descs]}


# --------------------------------------------------------------------------- modulefiles
def write_modulefile(name: str, desc: dict, *, families: list[str], help_text: str = "") -> Path:
    path = hpc_root() / "modulefiles" / f"{name}.lua"
    path.parent.mkdir(parents=True, exist_ok=True)
    lines = ["-- Generated by `hpc sw`; do not edit by hand.",
             f'help([[{help_text or name}]])', f'whatis("{name}")']
    lines += [f'family("{f}")' for f in families]
    lines += [f'setenv("{k}", "{v}")' for k, v in desc.get("setenv", {}).items()]
    for var, paths in desc.get("prepend_path", {}).items():
        lines += [f'prepend_path("{var}", "{p}")' for p in reversed(paths)]
    path.write_text("\n".join(lines) + "\n")
    return path


def write_package_module(build: Build, desc: dict) -> None:
    fam = [build.pkg.kind] if build.pkg.kind in ("compiler", "mpi") else \
        [c for c in build.pkg.provides if c in ("blas", "fft")][:1]
    write_modulefile(build.module_name, desc, families=fam,
                     help_text=f"{build.key} (prefix {build.prefix})")


def write_stack_module(stack: Stack) -> Path:
    exp = stack_exports(stack)
    return write_modulefile(f"stack/{stack.name}", exp, families=["hpc_stack"],
                            help_text=f"{stack.meta.get('description', stack.name)}\n"
                                      f"Components: {', '.join(exp['components'])}")


# --------------------------------------------------------------------------- build driver
def plan(stacks: list[Stack]) -> list[Build]:
    seen: dict[str, Build] = {}
    for s in stacks:
        for b in s.builds:
            seen.setdefault(b.key, b)
    # Stable sort by kind only: inside a kind the order written in the stack file is kept, because a library
    # may depend on an earlier one (hdf5 -> netcdf-c -> netcdf-fortran, hdf5 -> h5hut, openblas -> petsc).
    return sorted(seen.values(), key=lambda b: KIND_ORDER[b.pkg.kind])


def _extract(archive: Path, dest: Path) -> Path:
    dest.mkdir(parents=True, exist_ok=True)
    subprocess.run(["tar", "-xf", str(archive), "-C", str(dest)], check=True)
    entries = list(dest.iterdir())
    return entries[0] if len(entries) == 1 and entries[0].is_dir() else dest


def build_one(b: Build, stack: Stack, *, jobs: int, force: bool = False,
              trust_first_use: bool = False) -> bool:
    """Build and install one component. Returns True if something was built."""
    stamp = b.state_dir / "stamp.json"
    want = b.recipe_hash()
    if b.installed() and not force and json.loads(stamp.read_text()).get("hash") == want:
        print(f"[skip]  {b.key}")
        return False
    print(f"[build] {b.key} -> {b.prefix}")
    info = b.pkg.version(b.version)
    b.state_dir.mkdir(parents=True, exist_ok=True)
    stamp.unlink(missing_ok=True)

    if not info.get("system_prefix"):
        if b.prefix.exists():
            subprocess.run(["rm", "-rf", str(b.prefix)], check=True)
        b.prefix.mkdir(parents=True)
        env = stack_env(stack, upto=b) if b.pkg.kind != "compiler" else dict(os.environ)
        for dep in stack.builds:
            if dep is b:
                break
            env[f"HPC_DEP_{re.sub('[^A-Z0-9]', '_', dep.pkg.name.upper())}_ROOT"] = str(dep.prefix)
        with tempfile.TemporaryDirectory(prefix=f"hpcbuild-{b.pkg.name}-",
                                         dir=os.environ.get("HPC_BUILD_TMP")) as tmp:
            workdir = Path(tmp)
            src = workdir
            if info.get("vendor_file"):
                vf = hpc_root() / "cache" / "vendor" / info["vendor_file"].format(
                    compiler=b.compiler[0] if b.compiler else "")
                if not vf.exists():
                    raise HpcError(f"{b.key} needs a vendor archive that cannot be downloaded "
                                   f"automatically (licence click-through). Obtain it and place it at {vf}")
                want = info.get("sha256", "")
                if isinstance(want, dict):          # per-compiler hashes for "{compiler}" archives
                    want = want.get(b.compiler[0] if b.compiler else "", "")
                if want and sha256_file(vf) != want:
                    raise HpcError(f"{vf}: sha256 mismatch (expected {want}); wrong or corrupted download")
                if not want:
                    print(f"WARNING: {vf.name} has no pinned sha256; got {sha256_file(vf)}", file=sys.stderr)
                src = _extract(vf, workdir / "src")
            elif info.get("url"):
                archive = fetch(info["url"], info.get("sha256", ""), info.get("filename", ""),
                                trust_first_use)
                src = _extract(archive, workdir / "src")
            env.update({"HPC_PREFIX": str(b.prefix), "HPC_SRC_DIR": str(src),
                        "HPC_BUILD_DIR": str(workdir), "HPC_JOBS": str(jobs),
                        "HPC_VERSION": b.version, "HPC_RECIPE_DIR": str(b.pkg.path)})
            for k, v in b.full_options.items():
                env[f"HPC_OPT_{k.upper()}"] = str(v)
            script = b.pkg.path / "build.sh"
            if not script.exists():
                raise HpcError(f"{b.pkg.name}: no build.sh and not a system package")
            log = hpc_root() / "sw" / ".logs" / f"{b.pkg.name}-{b.version}-{b.variant}.log"
            log.parent.mkdir(parents=True, exist_ok=True)
            with open(log, "w", encoding="utf-8") as fh:
                rc = subprocess.run(["bash", "-eo", "pipefail", str(script)], cwd=workdir, env=env,
                                    stdout=fh, stderr=subprocess.STDOUT, check=False).returncode
            if rc != 0:
                subprocess.run(["rm", "-rf", str(b.prefix)], check=False)
                raise HpcError(f"build of {b.key} failed (exit {rc}); see {log}")

    desc = render_env(b)
    b.env_file.write_text(json.dumps(desc, indent=2))
    write_package_module(b, desc)
    stamp.write_text(json.dumps({"hash": want, "key": b.key}))
    return True
