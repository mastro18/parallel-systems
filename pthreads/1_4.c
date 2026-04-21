#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include <time.h>
#include <pthread.h>
#include <unistd.h>
#include <sys/types.h>
#include <string.h>

static double timer(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return ts.tv_sec + ts.tv_nsec * 1e-9;
}

typedef enum {MODE_COARSE_GRAINED, MODE_MUTEX, MODE_RWLOCK} Modes;

typedef struct {
    long tr_per_thread;
    int per_ask_rem;
    int num_accounts;
    int *accounts;
    Modes mode;
    pthread_mutex_t *acc_mutexes;
    pthread_rwlock_t *acc_rwlocks;
    pthread_mutex_t *global_mutex;
    unsigned int rng_num;
} thread_arg;

static inline int random_account(unsigned int *seedp, int n) {
    return rand_r(seedp) % n;
}

void coarse_grained_transfer(thread_arg *arg, int from, int to, int amount) {
    pthread_mutex_lock(arg->global_mutex);
    ///////Start of CS///////
    if (arg->accounts[from] >= amount) {
        arg->accounts[from] -= amount;
        arg->accounts[to] += amount;
    }
    ///////End of CS///////
    pthread_mutex_unlock(arg->global_mutex);
}

void mutex_transfer(thread_arg *arg, int from, int to, int amount) {
    
    int first, sec;
    if (from < to) {
        first = to;
        sec = from;
    } else {
        first = from;
        sec = to;
    }

    pthread_mutex_lock(&arg->acc_mutexes[first]);
    pthread_mutex_lock(&arg->acc_mutexes[sec]);
    ///////Start of CS///////
    if (arg->accounts[from] >= amount) {
        arg->accounts[from] -= amount;
        arg->accounts[to] += amount;
    }
    ///////End of CS///////
    pthread_mutex_unlock(&arg->acc_mutexes[sec]);
    pthread_mutex_unlock(&arg->acc_mutexes[first]);
}

void rwlock_transfer(thread_arg *arg, int from, int to, int amount) {

    int first, sec;
    if (from < to) {
        first = to;
        sec = from;
    } else {
        first = from;
        sec = to;
    }
    
    pthread_rwlock_wrlock(&arg->acc_rwlocks[first]);
    pthread_rwlock_wrlock(&arg->acc_rwlocks[sec]);
    ///////Start of CS///////
    if (arg->accounts[from] >= amount) {
        arg->accounts[from] -= amount;
        arg->accounts[to] += amount;
    }
    ///////End of CS///////
    pthread_rwlock_unlock(&arg->acc_rwlocks[first]);
    pthread_rwlock_unlock(&arg->acc_rwlocks[sec]);
}

int coarse_grained_read(thread_arg *arg, int idx) {
    int v;

    pthread_mutex_lock(arg->global_mutex);
    ///////Start of CS///////
    usleep(10);
    v = arg->accounts[idx];
    ///////End of CS///////
    pthread_mutex_unlock(arg->global_mutex);

    return v;
}

int mutex_read(thread_arg *arg, int id) {
    int v;

    pthread_mutex_lock(&arg->acc_mutexes[id]);
    ///////Start of CS///////
    usleep(10);
    v = arg->accounts[id];
    ///////End of CS///////
    pthread_mutex_unlock(&arg->acc_mutexes[id]);

    return v;
}

int rwlock_read(thread_arg *arg, int id) {
    int v;
    pthread_rwlock_rdlock(&arg->acc_rwlocks[id]);
    ///////Start of CS///////
    usleep(10);
    v = arg->accounts[id];
    ///////End of CS///////
    pthread_rwlock_unlock(&arg->acc_rwlocks[id]);
    return v;
}

void *thread_func(void *rank) {
    
    thread_arg *my_rank = (thread_arg*)rank;
    unsigned int seed = my_rank->rng_num;
    long thread_read_sum = 0;

    for (long i = 0; i < my_rank->tr_per_thread; i++) {
        //random num between 0-99, so (based on the persentage we got from input) it will read or transfer 
        int r = rand_r(&seed) % 100;
        if (r < my_rank->per_ask_rem) {
            //Read//
            int acc_id = random_account(&seed, my_rank->num_accounts);
            int val = 0;
            switch (my_rank->mode) {
                case MODE_COARSE_GRAINED:
                    val = coarse_grained_read(my_rank, acc_id);
                    break;
                case MODE_MUTEX:
                    val = mutex_read(my_rank, acc_id);
                    break;
                case MODE_RWLOCK:
                    val = rwlock_read(my_rank, acc_id);
                    break;
            }
            thread_read_sum += val;
        } else {
            //Transfer//
            int from = random_account(&seed, my_rank->num_accounts);
            int to = random_account(&seed, my_rank->num_accounts - 1);
            //Avoid to tranfer to the same account
            if (to == from) {
                to++;
            }
            //Random amount from 1 to 100 to transfer
            int amount = (rand_r(&seed) % 100) + 1;

            switch (my_rank->mode) {
                case MODE_COARSE_GRAINED:
                    coarse_grained_transfer(my_rank, from, to, amount);
                    break;
                case MODE_MUTEX:
                    mutex_transfer(my_rank, from, to, amount);
                    break;
                case MODE_RWLOCK:
                    rwlock_transfer(my_rank, from, to, amount);
                    break;
            }
        }
    }

    long *val_result = malloc(sizeof(long));
    if (!val_result) return NULL;
    *val_result = thread_read_sum;

    return val_result;
}

int main(int argc, char **argv) {

    if (argc != 6) {
        printf("Usage: ./1_4 (number of accounts) (transfers per thread) (percentage of reads) (mode) (number of threads)\n");
        return 1;
    }

    int num_accounts = atoi(argv[1]);
    long trans_perthread = atol(argv[2]);
    int per_ask_rem = atoi(argv[3]);
    char *input_mode = argv[4];
    int num_threads = atoi(argv[5]);

    Modes mode;
    if (strcmp(input_mode, "global") == 0) {
        mode = MODE_COARSE_GRAINED;
    } else if (strcmp(input_mode, "mutex") == 0) {
        mode = MODE_MUTEX;
    } else if (strcmp(input_mode, "rwlock") == 0) {
        mode = MODE_RWLOCK;
    } else {
        printf("This mode is not supported\n");
        return 1;
    }

    int *accounts = calloc(num_accounts, sizeof(int));

    pthread_mutex_t *acc_mutexes = NULL;
    pthread_rwlock_t *acc_rwlocks = NULL;
    pthread_mutex_t global_mutex;

    if (mode == MODE_MUTEX) {
        acc_mutexes = malloc(sizeof(pthread_mutex_t) * num_accounts);
        for (int i = 0; i < num_accounts; i++) {
            pthread_mutex_init(&acc_mutexes[i], NULL);
        }
    } else if (mode == MODE_RWLOCK) {
        acc_rwlocks = malloc(sizeof(pthread_rwlock_t) * num_accounts);
        for (int i = 0; i < num_accounts; i++) {
            pthread_rwlock_init(&acc_rwlocks[i], NULL);
        }
    } else if (mode == MODE_COARSE_GRAINED) {
        pthread_mutex_init(&global_mutex, NULL);
    }

    //Initialize accounts balances with random values
    srand((unsigned)time(NULL));
    long start_total = 0;
    for (int i = 0; i < num_accounts; i++) {
        accounts[i] = rand() % 10000;
        start_total += accounts[i];
    }

    double t0 = timer();

    pthread_t *threads = malloc(sizeof(pthread_t) * num_threads);
    thread_arg *args = malloc(sizeof(thread_arg) * num_threads);
    for (int i = 0; i < num_threads; i++) {
        args[i].tr_per_thread = trans_perthread;
        args[i].per_ask_rem = per_ask_rem;
        args[i].num_accounts = num_accounts;
        args[i].accounts = accounts;
        args[i].mode = mode;
        args[i].rng_num = (unsigned)time(NULL) ^ (i * 7919);
        args[i].acc_mutexes = acc_mutexes;
        args[i].acc_rwlocks = acc_rwlocks;
        args[i].global_mutex = (mode == MODE_COARSE_GRAINED) ? &global_mutex : NULL;
    }

    double t1 = timer();
    printf("creation + initialization time: %.6f s\n", t1 - t0);

    double t2 = timer();
    for (int i = 0; i < num_threads; i++) {
        pthread_create(&threads[i], NULL, thread_func, &args[i]);
    }

    long total_read_sum = 0;
    for (int i = 0; i < num_threads; i++) {
        void *ret;
        pthread_join(threads[i], &ret);
        if (ret) {
            total_read_sum += *(long*)ret;
            free(ret);
        }
    }
    //printf("Total read sum: %ld\n", total_read_sum);
    double t3 = timer();

    long final_total = 0;
    for (int i = 0; i < num_accounts; i++) {
        final_total += accounts[i];
    }

    printf("parallel time: %.6f s\n", t3 - t2);
    printf("Starting accounts balance: %ld final accounts balance: %ld difference: %ld\n", start_total, final_total, final_total - start_total);
    
    if (start_total == final_total) {
        printf("Account balances match\n");
    } else {
        printf("ERROR: Account balances do not match\n");
    }

    if (acc_mutexes) {
        for (int i = 0; i < num_accounts; i++) {
            pthread_mutex_destroy(&acc_mutexes[i]);
        }
        free(acc_mutexes);
    } else if (acc_rwlocks) {
        for (int i = 0; i < num_accounts; i++) {
            pthread_rwlock_destroy(&acc_rwlocks[i]);
        }
        free(acc_rwlocks);
    } else if (mode == MODE_COARSE_GRAINED) {
        pthread_mutex_destroy(&global_mutex);
    }

    free(accounts);
    free(args);
    free(threads);

    return 0;
}
