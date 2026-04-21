# Parallel Programming in C with Pthreads

A systems programming project that implements and benchmarks four multithreaded workloads in C using POSIX threads (`pthreads`).

This project was developed for the **Parallel Systems** course at the University of Athens -- Department of Informatics and Telecommunications.

The project focuses on:
- Correctness under concurrency
- Synchronization design trade-offs
- Performance measurement and repeatable benchmarking on Linux

## Project Scope

This repository contains four standalone programs (`1_1` to `1_4`) and benchmark scripts for each one.

### 1. Polynomial Multiplication (`1_1.c`)
- Generates two random dense polynomials of degree `n` (non-zero integer coefficients).
- Computes multiplication:
  - Serial baseline
  - Parallel version with work split across threads
- Verifies that serial and parallel results are identical.
- Reports:
  - Initialization time
  - Serial execution time
  - Parallel execution time

### 2. Shared Counter Synchronization (`1_2.c`)
- Multiple threads increment one shared counter.
- Implements and compares three synchronization approaches:
  - Mutex (`pthread_mutex_t`)
  - Read-write lock (`pthread_rwlock_t` with writer lock for increments)
  - Atomic operations (`__atomic_fetch_add`)
- Validates deterministic final counter value and reports execution time.

### 3. Parallel Array Analysis (`1_3.c`)
- Allocates and initializes four integer arrays with random values in `[0, 9]`.
- Counts non-zero elements:
  - Serial method
  - Parallel method with exactly 4 threads (one thread per array)
- Stores results in shared `array_stats` structure and checks correctness against serial output.
- Reports initialization, serial, and parallel times.

### 4. Bank Transaction Simulation (`1_4.c`)
- Simulates concurrent operations over a shared accounts array.
- Transaction types:
  - Transfer between accounts
  - Balance read/query
- Supports multiple lock strategies:
  - Coarse-grained global mutex (`global`)
  - Fine-grained per-account mutexes (`mutex`)
  - Fine-grained per-account read-write locks (`rwlock`)
- Includes configurable read ratio and simulated read critical-section cost.
- Verifies total account balance consistency after all transfers.

## Tech Stack

- Language: C
- Concurrency: POSIX Threads (`pthread`)
- Build: `gcc`, `Makefile`
- Runtime Platform: Linux (Ubuntu-compatible)
- Benchmarking: Bash scripts + CSV/TXT report generation

## Build

```bash
make
```

Build specific target:

```bash
make 1_1
make 1_2
make 1_3
make 1_4
```

Clean artifacts:

```bash
make clean
```

## Run

### Program `1_1`
```bash
./1_1 <polynomial_degree> <num_threads>
```
Example:
```bash
./1_1 100000 4
```

### Program `1_2`
```bash
./1_2 <num_threads> <reps_per_thread>
```
Example:
```bash
./1_2 8 100000
```

### Program `1_3`
```bash
./1_3 <num_elements_per_array>
```
Example:
```bash
./1_3 1000000
```

### Program `1_4`
```bash
./1_4 <num_accounts> <transactions_per_thread> <read_percentage> <mode> <num_threads>
```
Where `mode` is one of: `global`, `mutex`, `rwlock`.

Example:
```bash
./1_4 10000 10000 90 rwlock 4
```

## Benchmark Automation

The project includes repeatable benchmark scripts:
- `run_1_1_bench.sh`
- `run_1_2_bench.sh`
- `run_1_3_bench.sh`
- `run_1_4_bench.sh`

Each script:
- Builds the corresponding executable
- Runs multiple configurations and repetitions
- Stores machine-readable results in `results/csv/`
- Stores human-readable summaries in `results/txt/`
- Computes averages and comparative summaries

Run example:

```bash
bash run_1_4_bench.sh
```

## Notes

- The code is intended for Linux environments with `gcc` and `pthread` support.
- For best reproducibility, run experiments on the same machine and average multiple runs.

## Contributors

https://github.com/sdi2200200
