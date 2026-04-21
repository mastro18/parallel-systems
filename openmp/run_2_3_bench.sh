#!/bin/bash

# Benchmark script for 2_3 (Mergesort)

OUTCSV="results/csv/results_2_3.csv"
OUTTXT="results/txt/results_2_3.txt"

# Create directories if they don't exist
mkdir -p results/csv
mkdir -p results/txt

# Parameters
SIZES=(10000 1000000 100000000)
THREADS=(2 4 10)
REPEATS=6

# Clear previous results
> "$OUTCSV"
> "$OUTTXT"

# CSV header
echo "size,threads,serial_time,parallel_time" >> "$OUTCSV"

echo "Building 2_3..."
make 2_3 >/dev/null

echo "=== Mergesort Benchmark ===" | tee -a "$OUTTXT"
echo "" | tee -a "$OUTTXT"

total_runs=$((${#SIZES[@]} * (1 + ${#THREADS[@]}) * REPEATS))
current_run=0

for size in "${SIZES[@]}"; do
  echo "=== Testing size=$size ===" | tee -a "$OUTTXT"
  
  # Run serial mode once for this size (multiple repeats)
  echo "Running serial mode..." | tee -a "$OUTTXT"
  serial_times=()
  for rep in $(seq 1 $REPEATS); do
    current_run=$((current_run + 1))
    echo "  Serial run $rep/$REPEATS (progress: $current_run/$total_runs)"
    
    serial_out=$(./2_3 $size 0 1 2>&1)
    serial_time=$(echo "$serial_out" | grep "Sorting time:" | awk '{print $3}')
    serial_times+=($serial_time)
    
    # Check if array is sorted correctly (only on first run)
    if [ $rep -eq 1 ]; then
      if echo "$serial_out" | grep -q "Array is sorted"; then
        echo "  ✓ Serial: Results verified (array is sorted)" | tee -a "$OUTTXT"
      else
        echo "  ✗ Serial: ERROR - Array is NOT sorted!" | tee -a "$OUTTXT"
      fi
    fi
  done
  
  # Calculate serial average
  sum_serial=0
  for i in $(seq 0 $((REPEATS - 1))); do
    sum_serial=$(awk -v a=$sum_serial -v b=${serial_times[$i]} 'BEGIN{printf "%.10f", a + b}')
  done
  avg_serial=$(awk -v a=$sum_serial -v n=$REPEATS 'BEGIN{printf "%.6f", a/n}')
  echo "  Serial average: $avg_serial s" | tee -a "$OUTTXT"
  echo "" | tee -a "$OUTTXT"
  
  # Now run parallel mode for each thread count
  for num_threads in "${THREADS[@]}"; do
    echo "Running parallel mode with threads=$num_threads..." | tee -a "$OUTTXT"
    
    parallel_times=()
    
    for rep in $(seq 1 $REPEATS); do
      current_run=$((current_run + 1))
      echo "  Parallel run $rep/$REPEATS (progress: $current_run/$total_runs)"
      
      parallel_out=$(./2_3 $size 1 $num_threads 2>&1)
      parallel_time=$(echo "$parallel_out" | grep "Sorting time:" | awk '{print $3}')
      parallel_times+=($parallel_time)
      
      # Check if array is sorted correctly (only on first run)
      if [ $rep -eq 1 ]; then
        if echo "$parallel_out" | grep -q "Array is sorted"; then
          echo "  ✓ Parallel ($num_threads threads): Results verified (array is sorted)" | tee -a "$OUTTXT"
        else
          echo "  ✗ Parallel ($num_threads threads): ERROR - Array is NOT sorted!" | tee -a "$OUTTXT"
        fi
      fi
      
      # Write to CSV - pair each parallel run with corresponding serial run
      echo "$size,$num_threads,${serial_times[$((rep-1))]},$parallel_time" >> "$OUTCSV"
    done
    
    # Calculate parallel average
    sum_parallel=0
    for i in $(seq 0 $((REPEATS - 1))); do
      sum_parallel=$(awk -v a=$sum_parallel -v b=${parallel_times[$i]} 'BEGIN{printf "%.10f", a + b}')
    done
    avg_parallel=$(awk -v a=$sum_parallel -v n=$REPEATS 'BEGIN{printf "%.6f", a/n}')
    
    # Determine which is faster and by what percentage
    faster_label=$(awk -v s=$avg_serial -v p=$avg_parallel 'BEGIN{ if(s>p) {f="parallel"; faster=p; slower=s} else if(p>s) {f="serial"; faster=s; slower=p} else {f="equal"; faster=0; slower=1} if(f=="equal") printf "%s", f; else printf "%s %.10f %.10f", f, faster, slower }')
    
    if [ "$faster_label" != "equal" ]; then
      read -r flabel fval sval <<< "$faster_label"
      pct=$(awk -v f=$fval -v s=$sval 'BEGIN{ if(s==0) print "0.00"; else printf "%.2f", (s - f)/s * 100 }')
      printf "  Size=%d, Threads=%d: serial=%s s, parallel=%s s (%s is faster by %s%%)\n" "$size" "$num_threads" "$avg_serial" "$avg_parallel" "$flabel" "$pct" | tee -a "$OUTTXT"
    else
      printf "  Size=%d, Threads=%d: serial=%s s, parallel=%s s (equal)\n" "$size" "$num_threads" "$avg_serial" "$avg_parallel" | tee -a "$OUTTXT"
    fi
    
    echo "" | tee -a "$OUTTXT"
  done
  echo "" | tee -a "$OUTTXT"
done

echo "" | tee -a "$OUTTXT"
echo "Benchmark complete. Results saved to:" | tee -a "$OUTTXT"
echo "  CSV: $OUTCSV" | tee -a "$OUTTXT"
echo "  TXT: $OUTTXT" | tee -a "$OUTTXT"
