# Extending the cluster setup

## Add a software package
1. `software/packages/<name>/package.yml` + `build.sh` (copy the nearest recipe; see `docs/software-stacks.md`).
2. Pin a `sha256` (`hpc sw fetch --stack S --trust-first-use` prints it).
3. Reference it from a stack's `libs:` (or `compiler:`/`mpi:`); `hpc sw check`, then `hpc sw build --stack S`.
No Ansible change is needed.

## Add a compiler/library combination to test
Copy a file in `software/stacks/`, change the components, `hpc sw check`, build, then
`hpc bench build/run <bench> --stack <new>` and `hpc bench compare <bench>`. A combination that is known to fail goes into
`software/compat.yml` with the reason.

## Add an optimisation profile
Add an entry to `software/profiles.yml` (flags per compiler family) and set `profile:` in a stack.

## Add a system service (Ansible)
Create `roles/<name>/{defaults,tasks,handlers,templates}/`, add it to the matching playbook with a tag, put its variables in
`group_vars`. Follow the existing roles: variables prefixed with the role name, FQCN modules, handlers for restarts.

## Add a metrics source
Static exporter: append to `prometheus_extra_scrape_configs`. Ad-hoc: drop a YAML target file in
`/etc/prometheus/targets.d/`. Custom numbers: write `name value` lines to `*.prom` in node_exporter's textfile directory.
Dashboards: add a JSON file to `roles/grafana/files/`, run `--tags grafana`.

## Tune the OS
Everything is a variable of the `tuning` role (`tuning_smt`, `tuning_thp`, `tuning_kernel_args`, `tuning_sysctl`, ...).
Change in `group_vars`, run `--tags tuning`; record the setting in the result notes (`--tag`) when benchmarking it.

## Add a benchmark
`hpc bench new <name>` copies `benchmarks/_template`; the contract is in `docs/benchmark-interface.md`. Shared shell helpers (MPI launch
line, thread environment, pinned git checkouts, timing) are in `benchmarks/_shared/lib.sh`; the ten nationals benchmarks are worked
examples. Run `hpc bench check`, then `ansible-playbook playbooks/software.yml` so the nodes get the new directory.

## Add an application library stack
The `*-apps` stacks (HDF5, NetCDF, PETSc, H5hut) and `*-specfem` stacks (HDF5 1.14.2) show the pattern: a stack lists `libs:` in
dependency order and benchmarks select stacks by capability (`needs: [hdf5, netcdf, petsc, ...]`) plus `stacks: {allow, deny}` globs.
