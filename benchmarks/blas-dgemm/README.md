# blas-dgemm

Reference benchmark for the framework: one DGEMM (`dgemm.c`) linked against whichever BLAS
the selected stack provides. It runs on one node and checks 64 result entries against a naive
dot product.

```bash
hpc bench check blas-dgemm
hpc bench stacks blas-dgemm                     # compatible stacks and whether they are built
hpc bench build blas-dgemm --stack os-gcc14-openblas
hpc bench run blas-dgemm --stack os-gcc14-openblas --preset smoke --wait
hpc bench compare blas-dgemm
```

Metrics: `gflops` (primary, higher is better), `max_rel_err`.
