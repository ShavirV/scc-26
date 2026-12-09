#!/bin/bash
# Resolve an OpenBLAS TARGET for the CPU this script runs on, from /proc/cpuinfo flags.
#
# Why this exists: OpenBLAS 0.3.28 (Aug 2024) predates Zen 5, so its own getarch detection can fail on the
# EPYC 9135 and select no usable kernel/parameter set. The build then breaks in interface/gemm.c with
# "GEMM_MULTITHREAD_THRESHOLD undeclared". Choosing the target here, from ISA flags, avoids relying on it.
#
#   avx512f present  -> SKYLAKEX  (Skylake-X kernels; correct and fast on Zen 4 and Zen 5, which have AVX-512)
#   avx2 on AMD      -> ZEN
#   avx2 elsewhere   -> HASWELL
#   otherwise        -> GENERIC
#
# HPC_CPUINFO may point at another cpuinfo file (used by the tests).
hpc_openblas_detect_target() {
    local info="${HPC_CPUINFO:-/proc/cpuinfo}" flags vendor
    flags=$(grep -m1 '^flags' "$info" 2>/dev/null || true)
    vendor=$(grep -m1 '^vendor_id' "$info" 2>/dev/null || true)
    case " $flags " in
        *" avx512f "*) echo SKYLAKEX; return ;;
        *" avx2 "*)
            case "$vendor" in *AuthenticAMD*) echo ZEN ;; *) echo HASWELL ;; esac
            return ;;
    esac
    echo GENERIC
}
