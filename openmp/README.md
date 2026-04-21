# Parallel Programming in C with OpenMP

A systems programming project implementing parallel algorithms and data structures using OpenMP directives.

This project was developed for the **Parallel Systems** course at the University of Athens -- Department of Informatics and Telecommunications.

## Overview

This repository contains three substantial assignments (`2_1` to `2_3`) demonstrating:
- Parallel algorithm design with OpenMP
- Lock-free and task-based parallelization strategies
- Performance analysis of sparse vs. dense data structures
- Efficient divide-and-conquer parallelization

---

## Assignments

### 1. Parallel Polynomial Multiplication (`2_1.c`)

**Problem:**
Multiply two dense polynomials of degree `n` with non-zero integer coefficients.

**Implementation:**
- Serial baseline multiplication (naive $O(n^2)$ algorithm).
- Parallel version using OpenMP `#pragma omp parallel for` and thread-local partial results.
- Aggregation phase to combine partial sums.

**Output:**
- Initialization time
- Serial multiplication time
- Parallel multiplication time
- Result verification (checksums match)

**Key Techniques:**
- Work distribution across threads with `schedule(static)`
- Reduction-like pattern with per-thread arrays
- No synchronization overhead in computation phase

---

### 2. Sparse Matrix Operations (`2_2.c`)

**Problem:**
Efficiently construct and multiply sparse matrices using the Compressed Sparse Row (CSR) format.

**Implementation:**

**CSR Construction (Parallel & Serial):**
- Count non-zero elements per row in parallel
- Build offset array (sequential component)
- Populate CSR arrays (values, column indices) in parallel

**Matrix-Vector Multiplication:**
- **Sparse CSR method:** Multiply sparse matrix (CSR format) × vector iteratively
- **Dense method:** Multiply dense matrix × vector iteratively
- Perform iterations with vector swapping

**Output:**
- CSR construction time (parallel and serial)
- Sparse matrix-vector multiplication time (parallel and serial)
- Dense matrix-vector multiplication time (parallel and serial)
- Speedups and comparison between approaches
- Result verification

**Key Techniques:**
- Efficient sparse format conversion and reuse
- Iteration loop optimization
- Comparative performance (sparse vs. dense)
- Sparsity-dependent trade-offs

**Parameters:**
- Matrix size: $n \times n$ (square)
- Sparsity: percentage of zeros (0–100%)
- Iterations: number of matrix-vector products
- Threads: OpenMP thread count

---

### 3. Parallel Mergesort (`2_3.c`)

**Problem:**
Sort large integer arrays using a parallel top-down mergesort with task-based parallelization.

**Implementation:**
- Serial mergesort: recursive merge + merge operation
- Parallel mergesort using `#pragma omp task` with conditional cutoff
- Task spawning when subarray size exceeds threshold (1000 elements)
- Synchronization via `#pragma omp taskwait`

**Output:**
- Sorting time (serial and parallel)
- Array sorted verification
- Speedup analysis

**Key Techniques:**
- OpenMP task-based parallelism (superior to loop parallelism for recursion)
- Conditional task creation (`if()` clause) to reduce overhead
- Implicit taskwait for synchronization

---

## Build

```bash
make
```

Build specific assignment:

```bash
make 2_1
make 2_2
make 2_3
```

Clean:

```bash
make clean
```

**Requirements:**
- GCC with OpenMP support (`-fopenmp`)
- POSIX-compliant C standard library
- Linux/Unix environment

---

## Usage

### Assignment 2.1: Polynomial Multiplication

```bash
./2_1 <degree> <num_threads>
```

Examples:
```bash
./2_1 100000 4
./2_1 1000000 8
```

### Assignment 2.2: Sparse Matrix Operations

```bash
./2_2 <matrix_size> <sparsity_percent> <iterations> <num_threads>
```

Examples:
```bash
./2_2 1000 50 10 4      # 1000×1000 matrix, 50% sparse, 10 iterations, 4 threads
./2_2 10000 90 5 8      # 10K×10K, 90% sparse (very sparse), 8 threads
```

### Assignment 2.3: Mergesort

```bash
./2_3 <array_size> <mode> <num_threads>
```

Where `mode`:
- `0` = serial mergesort
- `1` = parallel mergesort with tasks

Examples:
```bash
./2_3 1000000 0 1       # 1M elements, serial
./2_3 1000000 1 4       # 1M elements, parallel, 4 threads
./2_3 100000000 1 8     # 100M elements, parallel, 8 threads
```

---

## Automated Benchmarking

Each assignment includes a bash benchmark script that:
- Builds the executable
- Runs multiple test configurations with repetitions
- Computes averages and speedups
- Generates CSV results and human-readable reports
- Produces comparative analysis (serial vs. parallel, sparse vs. dense, etc.)

Run benchmarks:

```bash
bash run_2_1_bench.sh      # Polynomial multiplication benchmarks
bash run_2_2_bench.sh      # Sparse matrix benchmarks (comprehensive)
bash run_2_3_bench.sh      # Mergesort benchmarks
```

**Output Locations:**
- CSV data: `results/csv/results_2_X.csv`
- Text reports: `results/txt/results_2_X.txt`

---

## Compilation & Runtime Notes

- Compile with `-O2` optimization and `-fopenmp` for best performance
- Run on multi-core systems (2+ cores) to observe meaningful speedup
- Benchmark on consistent hardware for reproducible results
- Monitor thread scaling: diminishing returns expected as threads exceed core count

---

## Contributors

https://github.com/sdi2200200
