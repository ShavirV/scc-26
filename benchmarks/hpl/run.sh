#!/bin/bash
# Writes HPL.dat from the preset arguments and runs xhpl. cwd = $HPC_RUN_DIR.
#   N             problem size; 0 = derive from memory: sqrt(MEM_FRACTION * nodes * smallest_node_memory / 8)
#   NB            block size (try 128..384; multiples of 8)
#   P, Q          process grid; default: the most square factorisation with P <= Q
#   MEM_FRACTION  share of memory used when N=0 (0.80-0.90; too high swaps and ruins the run)
. "$HPC_BENCH_DIR/../_shared/lib.sh"
ranks=$(hpc_ranks)
nb=${HPC_ARG_NB:-192}
n=${HPC_ARG_N:-0}
if [ "$n" = "0" ]; then
    min_kb=$(hpc_min_mem_kb)
    # every rank gets the same share of the matrix, so the node with the least memory (the head: 64 GB) sets the limit
    n=$(awk -v kb="$min_kb" -v nodes="${HPC_NODES:-1}" -v f="${HPC_ARG_MEM_FRACTION:-0.80}" -v nb="$nb" \
        'BEGIN {n = sqrt(f * kb * 1024 * nodes / 8); printf "%d", int(n / nb) * nb}')
fi
p=${HPC_ARG_P:-0}
q=${HPC_ARG_Q:-0}
if [ "$p" = "0" ] || [ "$q" = "0" ]; then
    p=$(awk -v r="$ranks" 'BEGIN {for (i = int(sqrt(r)); i >= 1; i--) if (r % i == 0) {print i; exit}}')
    q=$((ranks / p))
fi
if [ $((p * q)) -ne "$ranks" ]; then
    echo "P x Q = $p x $q does not equal the $ranks MPI ranks of this preset" >&2
    exit 2
fi
hpc_thread_env
echo "HPL_N=$n"
echo "HPL_NB=$nb HPL_P=$p HPL_Q=$q ranks=$ranks threads_per_rank=$OMP_NUM_THREADS blas=${HPC_BLAS_NAME:-?}"

cat > HPL.dat <<EOF
HPLinpack benchmark input file
Innovative Computing Laboratory, University of Tennessee
HPL.out      output file name (if any)
6            device out (6=stdout,7=stderr,file)
1            # of problems sizes (N)
$n           Ns
1            # of NBs
$nb          NBs
0            PMAP process mapping (0=Row-,1=Column-major)
1            # of process grids (P x Q)
$p           Ps
$q           Qs
16.0         threshold
1            # of panel fact
${HPC_ARG_PFACT:-2}            PFACTs (0=left, 1=Crout, 2=Right)
1            # of recursive stopping criterium
${HPC_ARG_NBMIN:-4}            NBMINs (>= 1)
1            # of panels in recursion
${HPC_ARG_NDIV:-2}            NDIVs
1            # of recursive panel fact.
${HPC_ARG_RFACT:-1}            RFACTs (0=left, 1=Crout, 2=Right)
1            # of broadcast
${HPC_ARG_BCAST:-1}            BCASTs (0=1rg,1=1rM,2=2rg,3=2rM,4=Lng,5=LnM)
1            # of lookahead depth
${HPC_ARG_DEPTH:-1}            DEPTHs (>=0)
${HPC_ARG_SWAP:-2}            SWAP (0=bin-exch,1=long,2=mix)
64           swapping threshold
0            L1 in (0=transposed,1=no-transposed) form
0            U  in (0=transposed,1=no-transposed) form
1            Equilibration (0=no,1=yes)
8            memory alignment in double (> 0)
EOF

hpc_mpirun "$HPC_INSTALL_DIR/bin/xhpl" | tee HPL.out
exit "${PIPESTATUS[0]}"
