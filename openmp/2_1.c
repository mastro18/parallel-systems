#include <stdio.h>
#include <stdlib.h>
#include <time.h>
#include <omp.h>
#include <stdbool.h>

static double timer(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return ts.tv_sec + ts.tv_nsec * 1e-9;
}

int main(int argc, char *argv[]) {
    if (argc != 3) {
        printf("Usage: %s (polynomial degree) (threads number)\n", argv[0]);
        return 1;
    }

    long n = atol(argv[1]);
    long num_threads = atol(argv[2]);
    if (n <= 0 || num_threads <= 0) {
        printf("Invalid arguments. n must be >0 and num_threads > 0\n");
        return 1;
    }

    long pol_size = n + 1;
    long result_pol_size = 2 * n + 1;

    double t_start = timer();
    
    int *a = malloc(sizeof(int) * pol_size);
    int *b = malloc(sizeof(int) * pol_size);
    if (!a || !b) {
        printf("a or b failed\n");
        return 1;
    }

    srand((unsigned)time(NULL));
    for (long i = 0; i < pol_size; i++) {
        int r;
        r = (rand() % 20) - 10;
        if (r == 0) r = 1;
        a[i] = r;
        r = (rand() % 20) - 10;
        if (r == 0) r = 1;
        b[i] = r;
    }
    double t_end = timer();
    printf("polynomial creation and initialization time: %.6f s\n", t_end - t_start);

    int *res_serial = calloc(result_pol_size, sizeof(int));
    if (!res_serial) { 
        printf("res_serial failed\n");
        return 1; 
    }

    double t0 = timer();
    for (long i = 0; i <= n; i++) {
        int ai = a[i];
        for (long j = 0; j <= n; j++) {
            res_serial[i + j] += ai * b[j];
        }
    }

    double t1 = timer();
    printf("serial multiplication time: %.6f s\n", t1 - t0);
    
    int **thread_partials = malloc(sizeof(int*) * num_threads);
    if (!thread_partials) {
        printf("thread_res failed\n"); 
        return 1;
    }

    for (long i = 0; i < num_threads; i++) {
        thread_partials[i] = calloc(result_pol_size, sizeof(int));
        if (!thread_partials[i]) {
            printf("thread res failed\n");
            return 1;
        }
    }
    
    double t2 = timer();
    int *res_parallel = calloc(result_pol_size, sizeof(int));
    #pragma omp parallel num_threads(num_threads)
    {
        int my_rank = omp_get_thread_num();
        int *my_partial = thread_partials[my_rank];
        
        #pragma omp for schedule(static)
        for (long i = 0; i <= n; i++) {
            int ai = a[i];
            for (long j = 0; j <= n; j++) {
                my_partial[i + j] += ai * b[j];
            }
        }

        #pragma omp for schedule(static)
        for (long i = 0; i < result_pol_size; i++) {
            int sum = 0;
            for (long j = 0; j < num_threads; j++) {
                sum += thread_partials[j][i];
            }
            res_parallel[i] = sum;
        }
    }
    
    double t3 = timer();
    printf("parallel multiplication time: %.6f s\n", t3 - t2);

    bool match = true;
    for (long i = 0; i < result_pol_size; i++) {
        if (res_serial[i] != res_parallel[i]) {
            match = false;
            break;
        }
    }

    for (long i = 0; i < num_threads; i++) {
        free(thread_partials[i]);
    }
    free(thread_partials);
    free(res_parallel);
    free(res_serial);
    free(a);
    free(b);

    if (match) {
        printf("Results match\n");
    } else {
        printf("Results do not match\n");
        return 1;
    }

    return 0;
}