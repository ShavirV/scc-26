/* Minimal DGEMM benchmark: C = A*B through the stack's CBLAS.
 * Usage: dgemm N REPS      Prints GFLOPS=<best> and a correctness verdict.
 * Exists to demonstrate the benchmark interface and to compare BLAS implementations
 * (OpenBLAS vs BLIS vs AOCL) on this CPU. */
#include <cblas.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <time.h>

static double now(void) {
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return (double)t.tv_sec + 1e-9 * (double)t.tv_nsec;
}

int main(int argc, char **argv) {
    int n = argc > 1 ? atoi(argv[1]) : 4096;
    int reps = argc > 2 ? atoi(argv[2]) : 5;
    if (n < 2 || reps < 1) {
        fprintf(stderr, "usage: dgemm N REPS\n");
        return 2;
    }
    size_t nn = (size_t)n * (size_t)n;
    double *a = malloc(nn * sizeof *a), *b = malloc(nn * sizeof *b), *c = malloc(nn * sizeof *c);
    if (!a || !b || !c) {
        fprintf(stderr, "allocation failed\n");
        return 2;
    }
    for (size_t i = 0; i < nn; i++) {
        a[i] = sin((double)i * 1e-3);
        b[i] = cos((double)i * 7e-4);
    }
    double best = 1e30;
    for (int r = 0; r < reps; r++) {
        double t0 = now();
        cblas_dgemm(CblasRowMajor, CblasNoTrans, CblasNoTrans, n, n, n, 1.0, a, n, b, n, 0.0, c, n);
        double dt = now() - t0;
        if (dt < best) best = dt;
    }
    /* spot-check 64 entries against a naive dot product */
    double maxrel = 0.0;
    for (int k = 0; k < 64; k++) {
        int i = (int)(((long)k * 7919) % n), j = (int)(((long)k * 104729) % n);
        double ref = 0.0;
        for (int p = 0; p < n; p++) ref += a[(size_t)i * n + p] * b[(size_t)p * n + j];
        double rel = fabs(c[(size_t)i * n + j] - ref) / (fabs(ref) + 1.0);
        if (rel > maxrel) maxrel = rel;
    }
    printf("N=%d REPS=%d\n", n, reps);
    printf("GFLOPS=%.3f\n", 2.0 * (double)n * n * n / best / 1e9);
    printf("MAX_REL_ERR=%.3e\n", maxrel);
    printf("%s\n", maxrel < 1e-10 ? "CHECK PASSED" : "CHECK FAILED");
    free(a); free(b); free(c);
    return 0;
}
