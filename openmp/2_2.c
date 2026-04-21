#include <stdio.h>
#include <stdlib.h>
#include <time.h>
#include <omp.h>
#include <stdbool.h>
#include <math.h>

static double timer(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return ts.tv_sec + ts.tv_nsec * 1e-9;
}

typedef struct {
    int *values;
    int *col_ind;
    int *nz_in_row;
    int non_zero_values;
    int n;
} CSR_Matrix;

void parallelCreationCSR(CSR_Matrix *csr, int **matrix, int n, int *offsets) {

    #pragma omp parallel for
    for (int i = 0; i < n; i++) {
        int count = 0;
        for (int j = 0; j < n; j++) {
            if (matrix[i][j] != 0) count++;
        }
        csr->nz_in_row[i] = count;
    }

    //Offset of which values belong to which row.
    offsets[0] = 0;
    for (int i = 0; i < n; i++) {
        offsets[i + 1] = offsets[i] + csr->nz_in_row[i];
    }

    #pragma omp parallel for
    for (int i = 0; i < n; i++) {
        int idx = offsets[i];
        for (int j = 0; j < n; j++) {
            if (matrix[i][j] != 0) {
                csr->values[idx] = matrix[i][j];
                csr->col_ind[idx] = j;
                idx++;
            }
        }
    }
}

void serialCreationCSR(CSR_Matrix *csr, int **matrix, int n, int *offsets) {

    int count = 0;
    for (int i = 0; i < n; i++) {
        int count2 = 0;
        for (int j = 0; j < n; j++) {
            if (matrix[i][j] != 0) {
                csr->values[count] = matrix[i][j];
                csr->col_ind[count] = j;
                count++;
                count2++;
            }
        }
        csr->nz_in_row[i] = count2;
    }

    //Offset of which values belong to which row.
    offsets[0] = 0;
    for (int i = 0; i < n; i++) {
        offsets[i + 1] = offsets[i] + csr->nz_in_row[i];
    }
}

int main(int argc, char *argv[]) {
    if (argc != 5) {
        printf("Usage: %s (matrix_size) (sparsity_percent) (itations) (num_threads)\n", argv[0]);
        return 1;
    }

    int n = atoi(argv[1]);              //Matrix size (n x n).
    int sparsity = atoi(argv[2]);       //Percentage of zeros.
    int itations = atoi(argv[3]);       //Number of itations.
    int num_threads = atoi(argv[4]);    //Number of threads.

    if (n <= 0 || sparsity < 0 || sparsity > 100 || itations <= 0 || num_threads <= 0) {
        printf("Invalid arguments\n");
        return 1;
    }

    omp_set_num_threads(num_threads);
    
    int **matrix = malloc(sizeof(int*) * n);    //Matrix for multiplication.
    for (int i = 0; i < n; i++) {
        matrix[i] = malloc(sizeof(int) * n);
    }
    
    int *vector = malloc(sizeof(int) * n);      //Vector for multiplication.
    int *result_dense = malloc(sizeof(int) * n);
    int *result_sparse = malloc(sizeof(int) * n);

    srand((unsigned)time(NULL));
    //Generate random values for matrix and vector.
    for (int i = 0; i < n; i++) {
        for (int j = 0; j < n; j++) {
            if (rand() % 100 >= sparsity) {
                matrix[i][j] = rand() % 100 - 50;
                if (matrix[i][j] == 0) {
                    matrix[i][j] = 1;
                }
            } else {
                matrix[i][j] = 0;
            }
        }
    }

    for (int i = 0; i < n; i++) {
        vector[i] = rand() % 10 + 1;
    }

    //Count non-zero values.
    int non_zero_values = 0;
    for (int i = 0; i < n; i++) {
        for (int j = 0; j < n; j++) {
            if (matrix[i][j] != 0) non_zero_values++;
        }
    }
    //Create CSR(parallel).
    double t0 = timer();
    CSR_Matrix csr;
    csr.n = n;
    csr.non_zero_values = non_zero_values;
    csr.values = malloc(sizeof(int) * non_zero_values);     //non-zero values.
    csr.col_ind = malloc(sizeof(int) * non_zero_values);    //columns that contain non-zero values.
    csr.nz_in_row = malloc(sizeof(int) * n);                //How many non-zero values in each row.
    int *offsets = malloc(sizeof(int) * (n + 1));
    parallelCreationCSR(&csr, matrix, n, offsets);
    double t1 = timer();
    double par_constr_time = t1 - t0;
    printf("CSR construction time (parallel): %.6f s\n", t1 - t0);

    //Create CSR(serial).
    double t01 = timer();
    CSR_Matrix csr1;
    csr1.n = n;
    csr1.non_zero_values = non_zero_values;
    csr1.values = malloc(sizeof(int) * non_zero_values);     //non-zero values.
    csr1.col_ind = malloc(sizeof(int) * non_zero_values);    //columns that contain non-zero values.
    csr1.nz_in_row = malloc(sizeof(int) * n);                //How many non-zero values in each row.
    int *offsets1 = malloc(sizeof(int) * (n + 1));
    serialCreationCSR(&csr1, matrix, n, offsets1);
    double t12 = timer();
    double ser_constr_time = t12 - t01;
    printf("CSR construction time (serial): %.6f s\n", t12 - t01);

    //check if both csr are the same.
    bool same = true;
    for (int i = 0; i < non_zero_values; i++) {
        if (csr.values[i] != csr1.values[i] || csr.col_ind[i] != csr1.col_ind[i]) {
            same = false;
            printf("Not match at index %d\n", i);
            break;
        }
    }
    free(csr1.values);
    free(csr1.col_ind);
    free(csr1.nz_in_row);
    free(offsets1);
    if(!same) return 1;
    

    int *vec_in = malloc(sizeof(int) * n);
    int *vec_out = malloc(sizeof(int) * n);
    
    for (int i = 0; i < n; i++) {
        vec_in[i] = vector[i];
    }

    double t0_sparse = timer();
    //Sparse parallel matrix-vector multiplication.
    for (int it = 0; it < itations; it++) {
        #pragma omp parallel for
        for (int i = 0; i < n; i++) {
            int sum = 0;
            int start = offsets[i];
            int end = offsets[i + 1];
            
            for (int idx = start; idx < end; idx++) {
                sum += csr.values[idx] * vec_in[csr.col_ind[idx]];
            }
            vec_out[i] = sum;
        }
        //Swap vectors for next itation.
        int *temp = vec_in;
        vec_in = vec_out;
        vec_out = temp;
    }

    double t1_sparse = timer();
    for (int i = 0; i < n; i++) {
        result_sparse[i] = vec_in[i];
    }

    free(vec_in);
    free(vec_out);
    
    printf("Sparse matrix-vector multiplication time (parallel, %d itations): %.6f s\n", itations, t1_sparse - t0_sparse + par_constr_time);

    //Serial sparse matrix-vector multiplication
    int *vec_in_serial_sparse = malloc(sizeof(int) * n);
    int *vec_out_serial_sparse = malloc(sizeof(int) * n);
    int *result_sparse_serial = malloc(sizeof(int) * n);
    
    for (int i = 0; i < n; i++) {
        vec_in_serial_sparse[i] = vector[i];
    }

    double t0_sparse_serial = timer();
    for (int it = 0; it < itations; it++) {
        for (int i = 0; i < n; i++) {
            int sum = 0;
            int start = offsets[i];
            int end = offsets[i + 1];
            
            for (int idx = start; idx < end; idx++) {
                sum += csr.values[idx] * vec_in_serial_sparse[csr.col_ind[idx]];
            }
            vec_out_serial_sparse[i] = sum;
        }
        int *temp = vec_in_serial_sparse;
        vec_in_serial_sparse = vec_out_serial_sparse;
        vec_out_serial_sparse = temp;
    }
    double t1_sparse_serial = timer();
    
    for (int i = 0; i < n; i++) {
        result_sparse_serial[i] = vec_in_serial_sparse[i];
    }

    free(vec_in_serial_sparse);
    free(vec_out_serial_sparse);
    
    printf("Sparse matrix-vector multiplication time (serial, %d itations): %.6f s\n", itations, t1_sparse_serial - t0_sparse_serial + ser_constr_time);

    int *vec_in_dense = malloc(sizeof(int) * n);
    int *vec_out_dense = malloc(sizeof(int) * n);
    
    for (int i = 0; i < n; i++) {
        vec_in_dense[i] = vector[i];
    }

    double t0_dense = timer();
    //Dense matrix-vector multiplication.
    for (int it = 0; it < itations; it++) {
        #pragma omp parallel for
        for (int i = 0; i < n; i++) {
            int sum = 0;
            for (int j = 0; j < n; j++) {
                sum += matrix[i][j] * vec_in_dense[j];
            }
            vec_out_dense[i] = sum;
        }
        //Swap vectors for next itation.
        int *temp = vec_in_dense;
        vec_in_dense = vec_out_dense;
        vec_out_dense = temp;
    }

    double t1_dense = timer();
    for (int i = 0; i < n; i++) {
        result_dense[i] = vec_in_dense[i];
    }

    free(vec_in_dense);
    free(vec_out_dense);

    printf("Dense matrix-vector multiplication time (parallel, %d itations): %.6f s\n", itations, t1_dense - t0_dense);

    //Serial dense matrix-vector multiplication
    int *vec_in_serial_dense = malloc(sizeof(int) * n);
    int *vec_out_serial_dense = malloc(sizeof(int) * n);
    int *result_dense_serial = malloc(sizeof(int) * n);
    
    for (int i = 0; i < n; i++) {
        vec_in_serial_dense[i] = vector[i];
    }

    double t0_dense_serial = timer();
    for (int it = 0; it < itations; it++) {
        for (int i = 0; i < n; i++) {
            int sum = 0;
            for (int j = 0; j < n; j++) {
                sum += matrix[i][j] * vec_in_serial_dense[j];
            }
            vec_out_serial_dense[i] = sum;
        }
        int *temp = vec_in_serial_dense;
        vec_in_serial_dense = vec_out_serial_dense;
        vec_out_serial_dense = temp;
    }
    double t1_dense_serial = timer();
    
    for (int i = 0; i < n; i++) {
        result_dense_serial[i] = vec_in_serial_dense[i];
    }

    
    free(vec_in_serial_dense);
    free(vec_out_serial_dense);

    printf("Dense matrix-vector multiplication time (serial, %d itations): %.6f s\n", itations, t1_dense_serial - t0_dense_serial);

    printf("\n");

    bool match = true;
    for (int i = 0; i < n; i++) {
        if (result_sparse[i] != result_dense[i] || result_sparse[i] != result_sparse_serial[i] || result_sparse[i] != result_dense_serial[i]) {
            match = false;
            printf("ERROR at index %d: sparse=%d, dense=%d, sparse_serial=%d, dense_serial=%d\n", i, result_sparse[i], result_dense[i], result_sparse_serial[i], result_dense_serial[i]);
            break;
        }
    }

    free(csr.values);
    free(csr.col_ind);
    free(csr.nz_in_row);
    free(result_sparse_serial);
    free(result_dense_serial);
    free(vector);
    free(result_dense);
    free(result_sparse);
    free(offsets);
    for (int i = 0; i < n; i++) {
        free(matrix[i]);
    }
    free(matrix);

    if (match) {
        printf("Results match\n");
    } else {
        printf("Results do NOT match\n");
        return 1;
    }

    printf("\n");
    printf("Speedup Comparisons\n");
    printf("Sparse parallel vs serial speedup: %.2fx\n", (t1_sparse_serial - t0_sparse_serial + ser_constr_time) / (t1_sparse - t0_sparse + par_constr_time));
    printf("Dense parallel vs serial speedup: %.2fx\n", (t1_dense_serial - t0_dense_serial) / (t1_dense - t0_dense));
    
    if ((t1_dense - t0_dense) > (t1_sparse - t0_sparse + par_constr_time)) {
        printf("Parallel: sparse method faster than dense: %.2fx\n", (t1_dense - t0_dense) / (t1_sparse - t0_sparse + par_constr_time));
    } else {
        printf("Parallel: dense method faster than sparse: %.2fx\n", (t1_sparse - t0_sparse + par_constr_time) / (t1_dense - t0_dense));
    }
    
    if ((t1_dense_serial - t0_dense_serial) > (t1_sparse_serial - t0_sparse_serial + ser_constr_time)) {
        printf("Serial: sparse method faster than dense: %.2fx\n", (t1_dense_serial - t0_dense_serial) / (t1_sparse_serial - t0_sparse_serial + ser_constr_time));
    } else {
        printf("Serial: dense method faster than sparse: %.2fx\n", (t1_sparse_serial - t0_sparse_serial + ser_constr_time) / (t1_dense_serial - t0_dense_serial));
    }

    return 0;
}