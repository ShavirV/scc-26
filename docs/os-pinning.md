# Rocky release: 9.9 (and how to pin)

**Decision: Rocky 9.9.** The competition allows any OS, so nothing forces 9.5. (Rocky 10 also exists; it was not evaluated: it needs x86-64-v3 CPUs, which EPYC has, but every recipe and role here targets EL9.)

## Why 9.9
- 9.9 is the current 9.x release (16 Nov 2026), so its packages sit on the normal mirrors. Rocky 9.5 moved to the vault when 9.6 shipped:
  vaulted releases are unsupported, and reports showed missing or 403 repository metadata for 9.5. That risk disappears.
- 9.5 is about two years of fixes behind (kernel 5.14.0-503 against -741 on 9.9). Zen 5 (EPYC 9135) support and Broadcom/MegaRAID drivers
  receive backports in later minors. Treat this as likely, not proven: check `uname -r` and `dmesg` for errors on the real nodes.
- Support: Rocky 9 has general support until 31 May 2027 and security support until 31 May 2032.
- Cost of switching is low: the repo targets "Rocky 9". Only `gcc-toolset-14` (RHEL keeps older toolsets), package names and the ISO name
  must exist in 9.9. The dry run checks exactly this.

## Do you need a pin?
No, not now. dnf's `$releasever` is `9`, which today means 9.9. A fixed minor pin only matters when 9.10 is released (not before the event, as
far as the 6-month cadence suggests). Pinning also adds a failure mode: it needs the mirrors to serve a `BaseOS-9.9` list.
So the default is `base_dnf_releasever: ""` and `base_expected_os_version: "9.9"`. The second variable makes the base role stop if a node was
installed from another ISO. Do not run `dnf update` after the event starts: a 9.9 to 9.9 errata update is normal, but do not do it between
benchmark runs.

To pin later: `base_dnf_releasever: "9.9"` in `inventories/<name>/group_vars/all/main.yml`. EPEL has no point releases, so the base role maps
EPEL's `$releasever` to `9` (`base_epel_releasever`). The base role runs `dnf makecache` after a pin to fail early.

## Using another release (not planned)
Install from that release's ISO and set `base_expected_os_version: "9.5"` and `base_dnf_releasever: "9.5"` in the inventory. For 9.5 expect repository
problems (vault). Then take a local snapshot of the repositories while they still work: `dnf reposync --download-metadata -p /opt/hpc/cache/repo
--repoid=baseos --repoid=appstream --repoid=crb --repoid=extras --repoid=epel`, then `createrepo_c` and point the nodes at it. The `kickstart`
directory of each Rocky repository is an exact snapshot of the release and is a valid fixed baseurl.

## Where the release is written
`inventories/*/group_vars/all/main.yml` (the two variables), ISO names in `docs/sunday-guide.md`, `docs/dry-run-cachyos.md`,
`docs/vm-testbed.md`, and the `vm-testbed/*` scripts (ISO path in the examples only).
