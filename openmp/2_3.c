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

void merge(int *arr, int left, int mid, int right) {
    int i, j, k;
    int n1 = mid - left + 1;
    int n2 = right - mid;

    //Temporary arrays.
    int *leftArr = malloc(sizeof(int) * n1);
    int *rightArr = malloc(sizeof(int) * n2);

    //Copy data to temporary arrays.
    for (i = 0; i < n1; i++)
        leftArr[i] = arr[left + i];
    for (j = 0; j < n2; j++)
        rightArr[j] = arr[mid + 1 + j];

    //Merge the temporary arrays.
    i = 0;
    j = 0;
    k = left;
    while (i < n1 && j < n2) {
        if (leftArr[i] <= rightArr[j]) {
            arr[k] = leftArr[i];
            i++;
        } else {
            arr[k] = rightArr[j];
            j++;
        }
        k++;
    }

    //Copy the remaining elements of leftArr.
    while (i < n1) {
        arr[k] = leftArr[i];
        i++;
        k++;
    }

    //Copy the remaining elements of rightArr.
    while (j < n2) {
        arr[k] = rightArr[j];
        j++;
        k++;
    }
    
    free(leftArr);
    free(rightArr);
}

void mergesort_serial(int *arr, int left, int right) {
    if (left < right) {
        int mid = left + (right - left) / 2;
        
        mergesort_serial(arr, left, mid);
        mergesort_serial(arr, mid + 1, right);

        merge(arr, left, mid, right);
    }
}

void mergesort_parallel(int *arr, int left, int right) {
    if (left < right) {
        int mid = left + (right - left) / 2;
        int size = right - left + 1;
        
        #pragma omp task shared(arr) firstprivate(left, mid) if(size > 1000)
        mergesort_parallel(arr, left, mid);
            
        #pragma omp task shared(arr) firstprivate(mid, right) if(size > 1000)
        mergesort_parallel(arr, mid + 1, right);
            
        #pragma omp taskwait
        
        merge(arr, left, mid, right);
    }
}

//Verify if array is sorted.
bool is_sorted(int *arr, int n) {
    for (int i = 0; i < n - 1; i++) {
        if (arr[i] > arr[i + 1]) {
            return false;
        }
    }
    return true;
}

int main(int argc, char *argv[]) {
    if (argc != 4) {
        printf("Usage: %s (array_size) (mode: 0=serial, 1=parallel) (num_threads)\n", argv[0]);
        return 1;
    }

    int n = atoi(argv[1]);              //Array size.
    int mode = atoi(argv[2]);           //0=serial, 1=parallel.
    int num_threads = atoi(argv[3]);    //Number of threads.

    if (n <= 0 || (mode != 0 && mode != 1) || num_threads <= 0) {
        printf("Invalid arguments\n");
        return 1;
    }

    int *array = malloc(sizeof(int) * n);

    //Generate random array.
    srand(42);
    for (int i = 0; i < 10; i++) {
        array[i] = rand() % 1000000;
    }

    //Sort the array.
    double t0 = timer();
    if (mode == 0) {
        //Serial merge sort.
        mergesort_serial(array, 0, n - 1);
    } else {
        //Parallel merge sort.
        #pragma omp parallel num_threads(num_threads)
        {
            #pragma omp single
            mergesort_parallel(array, 0, n - 1);
        }
    }
    double t1 = timer();

    printf("Sorting time: %.6f s\n", t1 - t0);

    if (is_sorted(array, n)) {
        printf("Array is sorted\n");
    } else {
        printf("ERROR array is NOT sorted!\n");
        free(array);
        return 1;
    }

    free(array);
    
    return 0;
}