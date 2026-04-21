#include <stdio.h>
#include <stdlib.h>
#include <time.h>
#include <pthread.h>
#include <stdbool.h>

static double timer(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return ts.tv_sec + ts.tv_nsec * 1e-9;
}

typedef struct {
    const int *a;
    const int *b;
    long n;
    long start;
    long end;
    int *partial;
    long res_size;
} thread_arg;

void *thread_mul(void *rank) {

    thread_arg *my_rank = (thread_arg *)rank;
    long n = my_rank->n;
    const int *a = my_rank->a;
    const int *b = my_rank->b;
    int *partial = my_rank->partial;

    for (long i = my_rank->start; i <= my_rank->end; i++) {
        int ai = a[i];
        for (long j = 0; j <= n; j++) {
            partial[i + j] += ai * b[j];
        }
    }

    return NULL;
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

    int **thread_res = malloc(sizeof(int*) * num_threads);
    if (!thread_res) { 
        printf("thread_res failed\n"); 
        return 1; 
    }

    for (long i = 0; i < num_threads; i++) {
        thread_res[i] = calloc(result_pol_size, sizeof(int));
        if (!thread_res[i]) { 
            printf("thread res failed\n"); 
            return 1; 
        }
    }

    pthread_t *threads = malloc(sizeof(pthread_t) * num_threads);
    thread_arg *targs = malloc(sizeof(thread_arg) * num_threads);
    if (!threads || !targs) { 
        printf("threads or thread arguments failed\n"); 
        return 1; 
    }

    long base = pol_size / num_threads;     //difference from end to start
    long rem = pol_size % num_threads;      //remainder
    long cur = 0;                           //current start point
    double t2 = timer();

    for (long i = 0; i < num_threads; i++) {
        long chunk = base + (i < rem ? 1 : 0);      //Chunks that thread will take. Plus 1 based on the remainder
        long start = cur;
        long end = (chunk == 0 ? cur - 1 : cur + chunk - 1); //if chunk is 0, polyonimal deggree is less than threads so we do not need other threads
        cur += chunk;

        targs[i].a = a;
        targs[i].b = b;
        targs[i].n = n;
        targs[i].start = start;
        targs[i].end = end;
        targs[i].partial = thread_res[i];
        targs[i].res_size = result_pol_size;

        if (start <= end) {
            pthread_create(&threads[i], NULL, thread_mul, &targs[i]);
        } else {
            threads[i] = 0; //unsused thread
        }
    }

    for (long i = 0; i < num_threads; i++) {
        //wait for threads we created to finish
        if (threads[i]) 
            pthread_join(threads[i], NULL);
    }

    int *res_parallel = calloc(result_pol_size, sizeof(int));   //parallel result

    for (long i = 0; i < result_pol_size; i++) {
        int sum = 0;
        for (long j = 0; j < num_threads; j++) {
            sum += thread_res[j][i];
        }
        res_parallel[i] = sum;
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

    if (match) {
        printf("Results match\n");
    } else {
        printf("Results do not match\n");
    }

    for (long i = 0; i < num_threads; i++) {
        free(thread_res[i]);
    }
    
    free(thread_res);
    free(threads);
    free(targs);
    free(res_parallel);
    free(res_serial);
    free(a);
    free(b);
}