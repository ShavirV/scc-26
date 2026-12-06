# IO500 storage challenge (nationals, 6 %)

Rules: `IO500/README.md` and `IO500/config-scc26.ini` in <https://github.com/chpc-tech-eval/scc-nationals26> (read 2026-12-06), on top
of <https://io500.org/rules/scc-submission>. `config-scc26.ini` here is an unmodified copy (nationals commit `82174f8`): **diff it
against the organisers' copy on the day.**

| | |
|---|---|
| Version | tag `io500-isc26_v2`, no source modifications |
| Must | run through the release's `io500.sh`; at least 2 nodes; target = shared POSIX file system on persistent disks of our own nodes (NFS, BeeGFS, Lustre, CephFS ...); no tmpfs/ramdisk; data must reach the disks |
| May edit | Slurm parameters, ini path, MPI launcher and arguments, `setup()` in `io500.sh`; in the ini only fields marked `EDIT ME` (`datadir`, `resultdir`, the ior-easy `transferSize`/`blockSize`/`filePerProc`/`uniqueDir`, find-easy settings; `drop-caches-cmd` may only be extended) |
| Score | `0.75 x relative + 0.25 x absolute`: relative divides our bandwidth and IOPS by what our drives can deliver (6 x 300 GB 10K SAS HDD), so the aim is to use every disk well, not to have fast disks |
| Submit | documentation of partitioning, RAID configuration, on-disk file systems, shared file system(s), mounts and mount options; the result `.tgz` that `io500.sh` creates |

## Commands
```bash
hpc bench build io500 --stack os-gcc14-ompi5-openblas         # needs internet on the head: prepare.sh clones IOR and pfind
hpc bench run   io500 --stack os-gcc14-ompi5-openblas --preset smoke --wait
hpc bench run   io500 --stack os-gcc14-ompi5-openblas --preset cluster-3x4 --arg DATADIR=/io500/data
hpc bench compare io500
```
Arguments: `DATADIR` (directory on the file system under test; default `$HPC_WORK/io500-data`, i.e. the NFS `/home`), `DROP_ALL=0|1`,
`MPI_FLAGS`, `BIND=none`.
`run.sh` copies the release's `io500.sh` into the run directory, sets only `io500_mpirun`/`io500_mpiargs`, writes the ini with only
`datadir`/`resultdir` changed (plus, extend-only, a cache drop on every node of the job), prints the diff against the organisers' ini
(`config-changes.diff`) and runs it. The edited `io500.sh` and ini stay in the run directory, so the same run can be repeated with
`sbatch io500.sh config-scc26.ini` if the organisers want to see it submitted that way. The tarball to submit is in `results/`.

**Disk space:** the ini asks ior-easy for up to 9.9 TB per process and stops each phase after 30 s (stonewall), so a run writes as much
as the file system accepts in 30 s per phase. Make sure the target has tens of GB free (a test in a small sandbox filled the disk).

## The real work: the storage layout (team decision, not automated)
What exists today: every node has one RAID0 virtual drive (2 x 300 GB) holding the OS; the head exports `/home` and `/opt/hpc` by NFS
with **`async`** (`nfs_export_options` in `roles/nfs/defaults/main.yml`).

1. **`async` export vs "data must entirely reach persistent storage".** With `async` the server acknowledges writes before they are on
   disk. That is fast and it may be judged invalid. Either ask the organisers whether an `async` NFS export is acceptable, or give
   IO500 its own export with `sync` (no role change needed, both lists are inventory variables):
   ```yaml
   # inventories/cluster/group_vars/head.yml
   nfs_exports:
     - {path: /home}
     - {path: "{{ hpc_root }}"}
     - {path: /io500, options: "rw,sync,no_root_squash,no_subtree_check"}
   # inventories/cluster/group_vars/compute.yml
   nfs_mounts:
     - ...
     - {path: /io500, src: "{{ hostvars[head_node].cluster_ip }}:/io500"}
   ```
   then `ansible-playbook playbooks/infrastructure.yml --tags nfs` and run with `--arg DATADIR=/io500/data`.
2. **Only the head's two disks are used by NFS from the head.** The relative score divides by all six drives, so a layout that puts
   the compute nodes' disks to work (BeeGFS or another distributed file system over all three nodes, or NFS exports from every node
   combined) can score much higher. That needs spare partitions or a second virtual drive per node, i.e. it must be decided **before
   the OS is installed** (see `docs/storage.md`). Not implemented here.
3. The rank count matters less than the file system: compare `cluster-3x2`, `cluster-3x4`, `cluster-3x8`.

## Checks done by `validate.sh`
A `[SCORE]` line exists and is not marked `INVALID` by IO500; the target is not memory-backed; the job spans at least 2 nodes; warns if
the target is not a network file system. It cannot verify that data reached the disks.

## Status
Build and run logic were exercised in the authoring container (tag `io500-isc26_v2`, GCC 13 + Open MPI 4.1): `prepare.sh` built
`io500`, `ior`, `mdtest`, `pfind`, and the run completed the first phases (ior-easy-write, mdtest-easy-write) on a local disk before the
sandbox ran out of space. No complete run and no score exist yet; the multi-node drop-caches extension has never run.
