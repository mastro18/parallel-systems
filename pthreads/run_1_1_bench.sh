
set -euo pipefail

# Use internal defaults (no arguments required)
# place CSVs and TXT reports into separate folders for tidy output
OUTDIR_CSV="results/csv"
OUTDIR_TXT="results/txt"
OUTCSV="$OUTDIR_CSV/results_1_1.csv"
OUTTXT="$OUTDIR_TXT/results_1_1.txt"
DEGREES_STR="10 10000 100000"
THREADS_STR="2 4 10"
REPEATS=4

read -r -a DEGREES <<< "$DEGREES_STR"
read -r -a THREADS <<< "$THREADS_STR"

# create output directories
mkdir -p "$OUTDIR_CSV" "$OUTDIR_TXT"

# initialize files
echo "degree,threads,run,creation_s,serial_s,parallel_s,match" > "$OUTCSV"
echo "1_1 run" > "$OUTTXT"
echo "$(date)" >> "$OUTTXT"
echo "" >> "$OUTTXT"

echo "Building 1_1..."
make 1_1 >/dev/null

for deg in "${DEGREES[@]}"; do
  for th in "${THREADS[@]}"; do
    for run in $(seq 1 $REPEATS); do
      printf "Running degree=%s threads=%s run=%s\n" "$deg" "$th" "$run"
      out=$(make run-1_1 ARGS="$deg $th" 2>&1 || true)

      creation=$(printf "%s" "$out" | grep -i "polynomial creation" | head -n1 | awk -F":" '{print $2}' | awk '{print $1}')
      serial=$(printf "%s" "$out" | grep -i "serial multiplication time" | head -n1 | awk -F":" '{print $2}' | awk '{print $1}')
      parallel=$(printf "%s" "$out" | grep -i "parallel multiplication time" | head -n1 | awk -F":" '{print $2}' | awk '{print $1}')
      match=$(printf "%s" "$out" | grep -i "Results match" >/dev/null && echo yes || echo no)

      creation=${creation:-0}
      serial=${serial:-0}
      parallel=${parallel:-0}

      # append CSV
      echo "$deg,$th,$run,$creation,$serial,$parallel,$match" >> "$OUTCSV"

      # append human readable line (use string formats to avoid printf numeric errors)
      printf "degree=%s threads=%s run=%s: serial=%s s parallel=%s s match=%s\n" \
        "$deg" "$th" "$run" "$serial" "$parallel" "$match" >> "$OUTTXT"

      # compute number of runs so far for this (deg,th)
      runs_so_far=$(awk -F, -v d=$deg -v t=$th '$1==d && $2==t {count++} END{print count+0}' "$OUTCSV")

      # every 4 runs print average of last 4
      if [ $(( runs_so_far % 4 )) -eq 0 ]; then
        # extract last 4 parallel and serial values for this deg/th
        vals=$(awk -F, -v d=$deg -v t=$th '$1==d && $2==t {print $4","$5","$6}' "$OUTCSV" | tail -n 4)
        if [ -n "$vals" ]; then
          sum_serial=0
          sum_parallel=0
          cnt=0
          while IFS=, read -r c s p; do
            sum_serial=$(awk -v a=$sum_serial -v b=$s 'BEGIN{printf "%.10f", a + b}')
            sum_parallel=$(awk -v a=$sum_parallel -v b=$p 'BEGIN{printf "%.10f", a + b}')
            cnt=$((cnt+1))
          done <<< "$vals"
          avg_serial=$(awk -v a=$sum_serial -v n=$cnt 'BEGIN{if(n==0)print 0; else printf "%.6f", a/n}')
          avg_parallel=$(awk -v a=$sum_parallel -v n=$cnt 'BEGIN{if(n==0)print 0; else printf "%.6f", a/n}')
          # determine which approach is faster and by what percentage
          faster=""
          pct="0.00"
          # avg_serial and avg_parallel are decimal strings; compute percent relative to slower time
          faster_label=$(awk -v s=$avg_serial -v p=$avg_parallel 'BEGIN{ if(s>p) {f="parallel"; faster=p; slower=s} else if(p>s) {f="serial"; faster=s; slower=p} else {f="equal"; faster=0; slower=1} if(f=="equal") printf "%s", f; else printf "%s %.10f %.10f", f, faster, slower }')
          if [ "$faster_label" != "equal" ]; then
            # split into label, faster, slower
            read -r flabel fval sval <<< "$faster_label"
            pct=$(awk -v f=$fval -v s=$sval 'BEGIN{ if(s==0) print "0.00"; else printf "%.2f", (s - f)/s * 100 }')
            printf "AVERAGE (last %d) degree=%s threads=%s: avg_serial=%s s avg_parallel=%s s\n" "$cnt" "$deg" "$th" "$avg_serial" "$avg_parallel" | tee -a "$OUTTXT"
            printf "%s is faster by %s%%\n" "$flabel" "$pct" | tee -a "$OUTTXT"
          else
            printf "AVERAGE (last %d) degree=%s threads=%s: avg_serial=%s s avg_parallel=%s s\n" "$cnt" "$deg" "$th" "$avg_serial" "$avg_parallel" | tee -a "$OUTTXT"
            printf "comparison: equal\n" | tee -a "$OUTTXT"
          fi
        fi
      fi

    done
    echo "" >> "$OUTTXT"
  done
done

# After all runs, compute final averages per (degree,threads)
echo "" >> "$OUTTXT"
echo "FINAL AVERAGES:" >> "$OUTTXT"
for deg in "${DEGREES[@]}"; do
  for th in "${THREADS[@]}"; do
    # collect serial and parallel times for this pair
    vals=$(awk -F, -v d=$deg -v t=$th '$1==d && $2==t {print $4","$5","$6}' "$OUTCSV")
    if [ -n "$vals" ]; then
      sum_serial=0
      sum_parallel=0
      cnt=0
      while IFS=, read -r c s p; do
        sum_serial=$(awk -v a=$sum_serial -v b=$s 'BEGIN{printf "%.10f", a + b}')
        sum_parallel=$(awk -v a=$sum_parallel -v b=$p 'BEGIN{printf "%.10f", a + b}')
        cnt=$((cnt+1))
      done <<< "$vals"
      if [ $cnt -gt 0 ]; then
        avg_serial=$(awk -v a=$sum_serial -v n=$cnt 'BEGIN{printf "%.6f", a/n}')
        avg_parallel=$(awk -v a=$sum_parallel -v n=$cnt 'BEGIN{printf "%.6f", a/n}')
        # determine which approach is faster and by what percentage for final averages
        faster_label=$(awk -v s=$avg_serial -v p=$avg_parallel 'BEGIN{ if(s>p) {f="parallel"; faster=p; slower=s} else if(p>s) {f="serial"; faster=s; slower=p} else {f="equal"; faster=0; slower=1} if(f=="equal") printf "%s", f; else printf "%s %.10f %.10f", f, faster, slower }')
        if [ "$faster_label" != "equal" ]; then
          read -r flabel fval sval <<< "$faster_label"
          pct=$(awk -v f=$fval -v s=$sval 'BEGIN{ if(s==0) print "0.00"; else printf "%.2f", (s - f)/s * 100 }')
          printf "FINAL AVG degree=%s threads=%s over %d runs: avg_serial=%s s avg_parallel=%s s\n" "$deg" "$th" "$cnt" "$avg_serial" "$avg_parallel" | tee -a "$OUTTXT"
          printf "%s is faster by %s%%\n" "$flabel" "$pct" | tee -a "$OUTTXT"
        else
          printf "FINAL AVG degree=%s threads=%s over %d runs: avg_serial=%s s avg_parallel=%s s\n" "$deg" "$th" "$cnt" "$avg_serial" "$avg_parallel" | tee -a "$OUTTXT"
          printf "comparison: equal\n" | tee -a "$OUTTXT"
        fi
      fi
    fi
  done
done

echo "Done. CSV -> $OUTCSV, report -> $OUTTXT"
