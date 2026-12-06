#!/bin/bash
# A score line must exist, IO500 must not flag the run INVALID, and the target must be a real shared file system.
fail=0
if ! grep -q '^\[SCORE' stdout.txt; then
    echo "no [SCORE] line: the run did not finish"
    fail=1
fi
if grep -E '^\[SCORE' stdout.txt | grep -q 'INVALID'; then
    echo "IO500 marked the score INVALID:"
    grep -E 'INVALID|^ERROR|; ERROR' stdout.txt | head -n 20
    fail=1
fi
fstype=$(awk 'NR > 1 {print $2; exit}' datadir-filesystem.txt 2>/dev/null)
echo "file system under test: ${fstype:-unknown}"
case "$fstype" in
    tmpfs|ramfs|devtmpfs)
        echo "memory-backed file systems are not allowed"
        fail=1 ;;
    nfs|nfs4|lustre|beegfs|ceph|fuse.ceph|fuse.beegfs|glusterfs|fuse.glusterfs)
        ;;
    *)
        echo "WARNING: '$fstype' does not look like a network file system; the rules need clients on at least one other node" ;;
esac
if [ "${HPC_NODES:-1}" -lt 2 ]; then
    echo "the rules require a run across at least 2 nodes"
    fail=1
fi
ls results/*.tgz > /dev/null 2>&1 || echo "WARNING: no result tarball found in results/ (it is the file to submit)"
exit $fail
