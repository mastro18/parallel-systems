
set -euo pipefail

OUTDIR_CSV="results/csv"
OUTDIR_TXT="results/txt"
OUTCSV="$OUTDIR_CSV/results_1_3.csv"
OUTTXT="$OUTDIR_TXT/results_1_3.txt"

SIZES_STR="10000 100000 1000000"
REPEATS=4

read -r -a SIZES <<< "$SIZES_STR"

mkdir -p "$OUTDIR_CSV" "$OUTDIR_TXT"

echo "size,run,creation_s,serial_s,parallel_s,match" > "$OUTCSV"
echo "1_3 benchmark run" > "$OUTTXT"
echo "$(date)" >> "$OUTTXT"
echo "" >> "$OUTTXT"

echo "Building 1_3..."
make 1_3 >/dev/null

for n in "${SIZES[@]}"; do
  for run in $(seq 1 $REPEATS); do
    printf "Running size=%s run=%s\n" "$n" "$run"
    out=$(make run-1_3 ARGS="$n" 2>&1 || true)

    creation=$(printf "%s" "$out" | grep -i "creation" | head -n1 | awk -F":" '{print $2}' | awk '{print $1}')
    serial=$(printf "%s" "$out" | grep -i "serial time" | head -n1 | awk -F":" '{print $2}' | awk '{print $1}')
    parallel=$(printf "%s" "$out" | grep -i "parallel time" | head -n1 | awk -F":" '{print $2}' | awk '{print $1}')
    match=$(printf "%s" "$out" | grep -i "Results match" >/dev/null && echo yes || echo no)

    creation=${creation:-0}
    serial=${serial:-0}
    parallel=${parallel:-0}

    echo "$n,$run,$creation,$serial,$parallel,$match" >> "$OUTCSV"

    printf "size=%s run=%s: serial=%s s parallel=%s s match=%s\n" "$n" "$run" "$serial" "$parallel" "$match" >> "$OUTTXT"

  done

  # After repeats, compute average and compare
  vals=$(awk -F, -v s=$n '$1==s {print $3","$4","$5","$6}' "$OUTCSV" | tail -n $REPEATS)
  if [ -n "$vals" ]; then
    sum_creation=0; sum_serial=0; sum_parallel=0; cnt=0
    while IFS=, read -r c s p m; do
      sum_creation=$(awk -v a=$sum_creation -v b=$c 'BEGIN{printf "%.10f", a + b}')
      sum_serial=$(awk -v a=$sum_serial -v b=$s 'BEGIN{printf "%.10f", a + b}')
      sum_parallel=$(awk -v a=$sum_parallel -v b=$p 'BEGIN{printf "%.10f", a + b}')
      cnt=$((cnt+1))
    done <<< "$vals"
    avg_creation=$(awk -v a=$sum_creation -v n=$cnt 'BEGIN{if(n==0)print 0; else printf "%.6f", a/n}')
    avg_serial=$(awk -v a=$sum_serial -v n=$cnt 'BEGIN{if(n==0)print 0; else printf "%.6f", a/n}')
    avg_parallel=$(awk -v a=$sum_parallel -v n=$cnt 'BEGIN{if(n==0)print 0; else printf "%.6f", a/n}')

    printf "AVERAGE (last %d) size=%s: serial=%s s parallel=%s s\n" "$cnt" "$n" "$avg_serial" "$avg_parallel" | tee -a "$OUTTXT"

    # compare serial vs parallel
    if awk 'BEGIN{exit !(ARGV[1] < ARGV[2])}' "$avg_serial" "$avg_parallel" 2>/dev/null; then
      # serial < parallel => serial faster
      pct=$(awk -v s=$avg_serial -v p=$avg_parallel 'BEGIN{ if(p==0) print "0.00"; else printf "%.2f", (p - s)/p * 100 }')
      printf "\n=== Comparison: serial>parallel ===\n" | tee -a "$OUTTXT"
      printf "  serial is faster by %s%%\n" "$pct" | tee -a "$OUTTXT"
    elif awk 'BEGIN{exit !(ARGV[1] > ARGV[2])}' "$avg_serial" "$avg_parallel" 2>/dev/null; then
      pct=$(awk -v s=$avg_serial -v p=$avg_parallel 'BEGIN{ if(s==0) print "0.00"; else printf "%.2f", (s - p)/s * 100 }')
      printf "\n=== Comparison: parallel>serial ===\n" | tee -a "$OUTTXT"
      printf "  parallel is faster by %s%%\n" "$pct" | tee -a "$OUTTXT"
    else
      printf "\n=== Comparison: equal ===\n" | tee -a "$OUTTXT"
    fi

    printf "\n" >> "$OUTTXT"
  fi
done

echo "Done. CSV -> $OUTCSV, report -> $OUTTXT"
