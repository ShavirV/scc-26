# Storage layout

Facts used: BOM lists 2 x 300 GB per node (type not confirmed: HDD vs SSD matters, check `lsblk -d -o NAME,ROTA,SIZE,MODEL`;
ROTA=1 is a spinning disk). Nationals workloads are mostly CPU/memory bound, so storage should be simple and safe.

**Default recommendation (nothing destructive, easy to undo):**
- Disk 1: the OS (installer defaults, XFS). The head also holds `/home` and `/opt/hpc` (NFS-exported to the compute nodes over the mesh).
- Disk 2 on every node: whole-disk XFS mounted at `/scratch` for job I/O (`roles/scratch`, `scratch_devices: [/dev/sdb]`). Isolating job I/O
  from the OS disk avoids interference and keeps job data off NFS. Slurm's `TmpFS` points at it.
- "Fastest": striping disk 1's spare space with disk 2 (RAID0) needs custom partitioning of the OS disk and gives up redundancy for a
  gain only I/O-heavy workloads would see. For a 5-day event, reinstall is cheap, but hand-made partitioning on Sunday costs time.
  If a benchmark proves I/O-bound, RAID0 two *spare* disks with `scratch_devices: [/dev/sdb, /dev/sdc]` (mdadm, 512 KiB chunk).
- If the node has an HPE hardware RAID controller (Smart Array), disks may appear as one logical drive: configure the logical drives in
  the controller (RAID0 for scratch) before installing; the OS then sees them as normal disks.

The role refuses to run without `scratch_confirm_wipe: true` and refuses disks that hold a mounted filesystem. It is not part of any
default host_vars: nothing is wiped until you set the variables per node after looking at `lsblk` on the real hardware.
