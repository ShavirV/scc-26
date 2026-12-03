/* STREAM-triad style bandwidth probe: a[i] = b[i] + s*c[i]. First-touch initialised in parallel,
 * so NUMA placement follows OMP_PROC_BIND/OMP_PLACES. Prints best-of-REPS GB/s. */
#include <omp.h>
#include <stdio.h>
#include <stdlib.h>

int main(int argc, char **argv) {
    size_t n = argc > 1 ? strtoull(argv[1], 0, 10) : 100000000UL;
    int reps = argc > 2 ? atoi(argv[2]) : 10;
    double *a = malloc(n * sizeof *a), *b = malloc(n * sizeof *b), *c = malloc(n * sizeof *c);
    if (!a || !b || !c) { fputs("alloc failed\n", stderr); return 2; }
#pragma omp parallel for schedule(static)
    for (size_t i = 0; i < n; i++) { a[i] = 0.0; b[i] = 1.0; c[i] = 2.0; }
    double best = 0.0;
    for (int r = 0; r < reps; r++) {
        double t = omp_get_wtime();
#pragma omp parallel for schedule(static)
        for (size_t i = 0; i < n; i++) a[i] = b[i] + 3.0 * c[i];
        t = omp_get_wtime() - t;
        double gbs = 3.0 * sizeof(double) * (double)n / t / 1e9;
        if (gbs > best) best = gbs;
    }
    size_t bad = 0;
    for (size_t i = 0; i < n; i++) bad += (a[i] != 7.0);
    printf("THREADS=%d\nTRIAD_GBS=%.3f\n%s\n", omp_get_max_threads(), best,
           bad ? "CHECK FAILED" : "CHECK PASSED");
    return bad != 0;
}
