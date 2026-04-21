#include <stdio.h>
#include <stdlib.h>
#include <time.h>
#include <pthread.h>

static double timer(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return ts.tv_sec + ts.tv_nsec * 1e-9;
}

typedef struct {
    long reps;
    int *counter;
    pthread_mutex_t *mtx;
    pthread_rwlock_t *rw;
} thread_arg;

void *mutex_func(void *rank) {
    thread_arg *my_rank = (thread_arg*)rank;

    for (long i = 0; i < my_rank->reps; i++) {
        pthread_mutex_lock(my_rank->mtx);
        (*my_rank->counter)++;
        pthread_mutex_unlock(my_rank->mtx);
    }
    return NULL;
}

void *rwlock_func(void *rank) {
    thread_arg *my_rank = (thread_arg*)rank;
    for (long i = 0; i < my_rank->reps; i++) {
        pthread_rwlock_wrlock(my_rank->rw);
        (*my_rank->counter)++;
        pthread_rwlock_unlock(my_rank->rw);
    }
    return NULL;
}

void *atomic_func(void *rank) {
    thread_arg *my_rank = (thread_arg*)rank;
    for (long i = 0; i < my_rank->reps; i++) {
        __atomic_fetch_add(my_rank->counter, 1, __ATOMIC_SEQ_CST);
    }
    return NULL;
}

static void mutex_test(long num_threads, long reps) {

    pthread_t *threads = malloc(sizeof(pthread_t) * num_threads);
    thread_arg *args = malloc(sizeof(thread_arg) * num_threads);
    pthread_mutex_t mtx;
    pthread_mutex_init(&mtx, NULL);
    int counter = 0;

    double t0 = timer();
    for (long i = 0; i < num_threads; i++) {
        args[i].reps = reps;
        args[i].counter = &counter;
        args[i].mtx = &mtx;
        args[i].rw = NULL;
        pthread_create(&threads[i], NULL, mutex_func, &args[i]);
    }

    for (long i = 0; i < num_threads; i++) {
        pthread_join(threads[i], NULL);
    }

    double t1 = timer();

    long expected = num_threads * reps;
    printf("mutex: threads=%ld reps=%ld expected=%ld actuall=%d time=%.6f s\n",
           num_threads, reps, expected, counter, t1 - t0);

    pthread_mutex_destroy(&mtx);
    free(threads);
    free(args);
}

static void rwlock_test(long num_threads, long reps) {
    pthread_t *threads = malloc(sizeof(pthread_t) * num_threads);
    thread_arg *args = malloc(sizeof(thread_arg) * num_threads);
    pthread_rwlock_t rw;
    pthread_rwlock_init(&rw, NULL);
    int counter = 0;

    double t0 = timer();
    for (long i = 0; i < num_threads; i++) {
        
        args[i].reps = reps;
        args[i].counter = &counter;
        args[i].mtx = NULL;
        args[i].rw = &rw;
        pthread_create(&threads[i], NULL, rwlock_func, &args[i]);
    }
    
    for (long i = 0; i < num_threads; i++) {
        pthread_join(threads[i], NULL);
    }

    double t1 = timer();

    long expected = num_threads * reps;
    printf("rwlock: threads=%ld reps=%ld expected=%ld actuall=%d time=%.6f s\n",
           num_threads, reps, expected, counter, t1 - t0);

    pthread_rwlock_destroy(&rw);
    free(threads);
    free(args);
}

static void run_atomic(long num_threads, long reps) {
    pthread_t *threads = malloc(sizeof(pthread_t) * num_threads);
    thread_arg *args = malloc(sizeof(thread_arg) * num_threads);
    int counter = 0;

    double t0 = timer();
    for (long i = 0; i < num_threads; i++) {
        args[i].reps = reps;
        args[i].counter = &counter;
        args[i].mtx = NULL;
        args[i].rw = NULL;
        pthread_create(&threads[i], NULL, atomic_func, &args[i]);
    }

    for (long i = 0; i < num_threads; i++) {
        pthread_join(threads[i], NULL);
    }
    double t1 = timer();

    long expected = num_threads * reps;
    printf("atomic: threads=%ld reps=%ld expected=%ld actuall=%d time=%.6f s\n",
           num_threads, reps, expected, counter, t1 - t0);

    free(threads);
    free(args);
}

int main(int argc, char *argv[]) {
    if (argc != 3) {
        printf("Usage: %s (num_threads) (reps_per_thread)\n", argv[0]);
        return 1;
    }

    long num_threads = atol(argv[1]);
    long reps = atol(argv[2]);
    if (num_threads <= 0 || reps < 0) {
        printf("Invalid arguments\n");
        return 1; 
    }

    printf("Running each approach with threads=%ld reps=%ld\n", num_threads, reps);

    mutex_test(num_threads, reps);
    rwlock_test(num_threads, reps);
    run_atomic(num_threads, reps);

    return 0;
}
