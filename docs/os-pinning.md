# Pinning Rocky to 9.5

**Decision: pin to 9.5** (`base_dnf_releasever: "9.5"`, default), with an offline snapshot as the safety net.

Why pin: the competition specifies 9.5. A silent move to 9.6/9.7 mid-preparation changes kernel, glibc, gcc-toolset and OpenSSL,
which invalidates benchmark comparisons and risks a broken node the night before. Security updates matter little on an isolated
competition network. Why not "just never run `dnf update`": every `dnf install` on an unpinned system pulls newer dependencies
anyway, so the pin is what actually keeps you on 9.5.

What the repo does: sets `$releasever` to 9.5 for dnf, maps EPEL (which has no "9.5") to `9`, and runs `dnf makecache` early so a
moved repository fails loudly. **Known risk (researched):** after Rocky 9.6 shipped, 9.5 moved to the vault, and Rocky says vaulted
releases are unsupported. Reports show the mirrorlist for 9.5 still works while `repodata` under the plain vault URLs was 403/missing
for some repos. Whether your mirror still serves 9.5 on the day is exactly what the VM test (or `dnf makecache` on a node) tells you.

If the repos stop resolving:
1. Prefer a **local snapshot taken while it works**: on the head, `dnf reposync --download-metadata -p /opt/hpc/cache/repo
   --repoid=baseos --repoid=appstream --repoid=crb --repoid=extras --repoid=epel` then `createrepo_c`, and point the nodes at it
   (`file://` / `http://head/`). Do this once the cluster is fully deployed, so a rebuild from scratch needs no internet.
2. Rocky's `kickstart` directory per repository is an exact snapshot of the 9.5 release (without later errata) and is a valid
   baseurl for a fixed-version install.
3. Last resort: unpin (`base_dnf_releasever: ""`) and re-run the benchmarks that matter.
