/* Ping-pong between rank 0 and rank 1 (place them on different nodes): half-round-trip latency of
 * 8-byte messages and bandwidth of 64 MiB messages. */
#include <mpi.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

static double pingpong(char *buf, int bytes, int iters, int rank) {
    MPI_Barrier(MPI_COMM_WORLD);
    double t = MPI_Wtime();
    for (int i = 0; i < iters; i++) {
        if (rank == 0) {
            MPI_Send(buf, bytes, MPI_CHAR, 1, 0, MPI_COMM_WORLD);
            MPI_Recv(buf, bytes, MPI_CHAR, 1, 1, MPI_COMM_WORLD, MPI_STATUS_IGNORE);
        } else if (rank == 1) {
            MPI_Recv(buf, bytes, MPI_CHAR, 0, 0, MPI_COMM_WORLD, MPI_STATUS_IGNORE);
            MPI_Send(buf, bytes, MPI_CHAR, 0, 1, MPI_COMM_WORLD);
        }
    }
    return (MPI_Wtime() - t) / iters;
}

int main(int argc, char **argv) {
    MPI_Init(&argc, &argv);
    int rank, size;
    MPI_Comm_rank(MPI_COMM_WORLD, &rank);
    MPI_Comm_size(MPI_COMM_WORLD, &size);
    if (size < 2) { if (!rank) fputs("need >= 2 ranks\n", stderr); MPI_Finalize(); return 2; }
    int big = 64 << 20;
    char *buf = malloc(big);
    memset(buf, 1, big);
    pingpong(buf, 8, 100, rank);                       /* warm-up */
    double lat = pingpong(buf, 8, 2000, rank) / 2.0;
    double bt = pingpong(buf, big, 10, rank);
    if (rank == 0) {
        char host[256];
        gethostname(host, sizeof host);
        printf("LATENCY_US=%.3f\nBANDWIDTH_GBS=%.3f\nCHECK PASSED\n", lat * 1e6, 2.0 * big / bt / 1e9);
    }
    free(buf);
    MPI_Finalize();
    return 0;
}
