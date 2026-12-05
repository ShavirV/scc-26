# Storage layout

Facts (final BOM): every node has 2 x 300 GB 10K SAS HDD behind an HPE MR408i-o Gen11 RAID controller with 4 GB cache and a battery.
There are no SSDs/NVMe. Nationals workloads are mostly CPU/memory bound, so storage should be simple. HDDs matter for source builds,
compiler output and application input data, not for DGEMM or STREAM.

**Decision: one RAID0 virtual drive over both disks, created in the controller, with the OS and all data on it.**
- RAID0 doubles sequential throughput and IOPS compared with one 10K disk. The battery-backed 4 GB cache (write-back) hides most HDD latency.
- Cost: one disk failure destroys the node. For a 5-day event a reinstall takes about 30 minutes and the configuration is in Git, so this is
  acceptable. If the team prefers safety, create RAID1 instead (about 279 GiB, same read speed, slower writes). Do not mix: all three nodes the same.
- Why not keep a second disk for `/scratch`: two HDDs are better striped than split. The OS is not I/O heavy. Job scratch can be a directory
  on the same file system; `roles/scratch` stays unused unless extra disks appear.
- Settings in the controller (System Utilities, MR408i-o menu): RAID0, both drives, strip size 256 KiB, write policy Write Back (battery
  present), read policy Read Ahead, fast initialisation. Names can differ by firmware version; see `docs/sunday-guide.md`, section 3.5.
- Linux then sees one disk (about 558 GiB). Install with the installer's automatic partitioning (XFS).
- The head holds `/home` and `/opt/hpc` (NFS-exported to the compute nodes over the mesh cables). 10G links are faster than the HDD array,
  so NFS is limited by the head's disks: keep large inputs on the compute nodes' own disks if a benchmark reads them repeatedly (copy first).

`roles/scratch` (optional, destructive): only acts on `scratch_devices` listed per host and only with `scratch_confirm_wipe: true`; it refuses
disks that hold a mounted filesystem. Leave it unset for this hardware.
