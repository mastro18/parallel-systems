#include <stdio.h>
#include <stdlib.h>
#include <time.h>
#include <pthread.h>
#include <stdbool.h>

struct array_stats_s {
    long long int info_array_0;
    long long int info_array_1;
    long long int info_array_2;
    long long int info_array_3;
} array_stats;

static double timer(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return ts.tv_sec + ts.tv_nsec * 1e-9;
}

typedef struct {
    int id;
    int *arr;
    long n;
} thread_arg;

void *find_not_zero_num(void *rank) {
    thread_arg *my_rank = (thread_arg*)rank;
    int id = my_rank->id;
    int *a = my_rank->arr;
    long n = my_rank->n;

    long counter = 0;
    for (long i = 0; i < n; i++) {
        if (a[i] != 0) counter++;
    }

    switch (id) {
        case 0: 
            array_stats.info_array_0 = counter;
            break;
        case 1: 
            array_stats.info_array_1 = counter;
            break;
        case 2: 
            array_stats.info_array_2 = counter;
            break;
        case 3: 
            array_stats.info_array_3 = counter;
            break;
    }

    return NULL;
}

int main(int argc, char *argv[]) {
    if (argc != 2) {
        printf("Usage: %s (num of elements)\n", argv[0]);
        return 1;
    }
    long n = atol(argv[1]);
    if (n <= 0) { 
        printf("num of elements must be > 0\n");
        return 1;
    }
    double t0 = timer();

    int *arr0 = malloc(sizeof(int) * n);
    int *arr1 = malloc(sizeof(int) * n);
    int *arr2 = malloc(sizeof(int) * n);
    int *arr3 = malloc(sizeof(int) * n);
    if (!arr0 || !arr1 || !arr2 || !arr3) {
        printf("malloc failed\n");
        return 1;
    }

    srand((unsigned)time(NULL));
    for (long i = 0; i < n; i++) {
        arr0[i] = rand() % 10;
        arr1[i] = rand() % 10;
        arr2[i] = rand() % 10;
        arr3[i] = rand() % 10;
    }

    array_stats.info_array_0 = 0;
    array_stats.info_array_1 = 0;
    array_stats.info_array_2 = 0;
    array_stats.info_array_3 = 0;

    double t1 = timer();
    printf("creation + initialization time: %.6f s\n", t1 - t0);

    double t2 = timer();
    long s0 = 0, s1 = 0, s2 = 0, s3 = 0;

    //Serial method
    for (long i = 0; i < n; i++) {
        if (arr0[i] != 0) s0++;
    }
    for (long i = 0; i < n; i++) {
        if (arr1[i] != 0) s1++;
    }
    for (long i = 0; i < n; i++) {
        if (arr2[i] != 0) s2++;
    }
    for (long i = 0; i < n; i++) {
        if (arr3[i] != 0) s3++;
    }

    double t3 = timer();
    printf("serial time: %.6f s\n", t3 - t2);

    pthread_t threads[4];
    thread_arg args[4];

    args[0].id = 0; args[0].arr = arr0; args[0].n = n;
    args[1].id = 1; args[1].arr = arr1; args[1].n = n;
    args[2].id = 2; args[2].arr = arr2; args[2].n = n;
    args[3].id = 3; args[3].arr = arr3; args[3].n = n;

    //Parallel method
    double t4 = timer();
    for (int i = 0; i < 4; i++) {
        pthread_create(&threads[i], NULL, find_not_zero_num, &args[i]);
    }
    for (int i = 0; i < 4; i++) {
        pthread_join(threads[i], NULL);
    }
    double t5 = timer();

    printf("parallel time : %.6f s\n", t5 - t4);

    //Verify results
    bool match = true;
    if (array_stats.info_array_0 != s0) 
        match = false;
    if (array_stats.info_array_1 != s1) 
        match = false;
    if (array_stats.info_array_2 != s2) 
        match = false;
    if (array_stats.info_array_3 != s3) 
        match = false;

    if (match) {
        printf("Results match\n");
    } else {
        printf("Results do not match\n");
    }

    free(arr0);
    free(arr1);
    free(arr2);
    free(arr3);

    return 0;
}