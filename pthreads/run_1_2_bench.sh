
set -euo pipefail

# output locations
OUTDIR_CSV="results/csv"
OUTDIR_TXT="results/txt"
OUTCSV="$OUTDIR_CSV/results_1_2.csv"
OUTTXT="$OUTDIR_TXT/results_1_2.txt"

REPS_STR="1000 10000 100000"
THREADS_STR="2 4 10"
REPEATS=4

read -r -a REPS <<< "$REPS_STR"
read -r -a THREADS <<< "$THREADS_STR"

mkdir -p "$OUTDIR_CSV" "$OUTDIR_TXT"

# CSV header (add per-approach correctness flags)
echo "reps,threads,run,mutex_s,rwlock_s,atomic_s,mutex_ok,rwlock_ok,atomic_ok" > "$OUTCSV"
echo "1_2 benchmark run" > "$OUTTXT"
echo "$(date)" >> "$OUTTXT"
echo "" >> "$OUTTXT"

echo "Building 1_2..."
make 1_2 >/dev/null

for reps in "${REPS[@]}"; do
  for th in "${THREADS[@]}"; do
    for run in $(seq 1 $REPEATS); do
      printf "Running reps=%s threads=%s run=%s\n" "$reps" "$th" "$run"
      out=$(make run-1_2 ARGS="$th $reps" 2>&1 || true)

      mutex_line=$(printf "%s" "$out" | grep -i "^mutex:" | head -n1)
      rwlock_line=$(printf "%s" "$out" | grep -i "^rwlock:" | head -n1)
      atomic_line=$(printf "%s" "$out" | grep -i "^atomic:" | head -n1)

      mutex=$(printf "%s" "$mutex_line" | awk -F"time=" '{print $2}' | awk '{print $1}')
      rwlock=$(printf "%s" "$rwlock_line" | awk -F"time=" '{print $2}' | awk '{print $1}')
      atomic=$(printf "%s" "$atomic_line" | awk -F"time=" '{print $2}' | awk '{print $1}')

      # parse expected and actual counts (note: original program prints 'actuall')
      mutex_expected=$(printf "%s" "$mutex_line" | sed -n 's/.*expected=\([0-9]*\).*/\1/p')
      mutex_actual=$(printf "%s" "$mutex_line" | sed -n 's/.*actuall=\([0-9]*\).*/\1/p')
      rwlock_expected=$(printf "%s" "$rwlock_line" | sed -n 's/.*expected=\([0-9]*\).*/\1/p')
      rwlock_actual=$(printf "%s" "$rwlock_line" | sed -n 's/.*actuall=\([0-9]*\).*/\1/p')
      atomic_expected=$(printf "%s" "$atomic_line" | sed -n 's/.*expected=\([0-9]*\).*/\1/p')
      atomic_actual=$(printf "%s" "$atomic_line" | sed -n 's/.*actuall=\([0-9]*\).*/\1/p')

      # correctness flags (yes/no)
      mutex_ok=no
      rwlock_ok=no
      atomic_ok=no
      if [ -n "$mutex_expected" ] && [ -n "$mutex_actual" ] && [ "$mutex_expected" -eq "$mutex_actual" ]; then mutex_ok=yes; fi
      if [ -n "$rwlock_expected" ] && [ -n "$rwlock_actual" ] && [ "$rwlock_expected" -eq "$rwlock_actual" ]; then rwlock_ok=yes; fi
      if [ -n "$atomic_expected" ] && [ -n "$atomic_actual" ] && [ "$atomic_expected" -eq "$atomic_actual" ]; then atomic_ok=yes; fi

      mutex=${mutex:-0}
      rwlock=${rwlock:-0}
      atomic=${atomic:-0}

      # append CSV (include per-approach correctness)
      echo "$reps,$th,$run,$mutex,$rwlock,$atomic,$mutex_ok,$rwlock_ok,$atomic_ok" >> "$OUTCSV"

      # human readable line + correctness summary
      printf "reps=%s threads=%s run=%s: mutex=%s s rwlock=%s s atomic=%s s\n" \
        "$reps" "$th" "$run" "$mutex" "$rwlock" "$atomic" >> "$OUTTXT"
      printf "  correctness: mutex=%s rwlock=%s atomic=%s\n" "$mutex_ok" "$rwlock_ok" "$atomic_ok" >> "$OUTTXT"

      # compute number of runs so far for this (reps,th)
      runs_so_far=$(awk -F, -v r=$reps -v t=$th '$1==r && $2==t {count++} END{print count+0}' "$OUTCSV")

      # every 4 runs print average of last 4
      if [ $(( runs_so_far % 4 )) -eq 0 ]; then
        vals=$(awk -F, -v r=$reps -v t=$th '$1==r && $2==t {print $4","$5","$6}' "$OUTCSV" | tail -n 4)
        if [ -n "$vals" ]; then
          sum_m=0
          sum_rw=0
          sum_a=0
          cnt=0
          while IFS=, read -r m rw a; do
            sum_m=$(awk -v a=$sum_m -v b=$m 'BEGIN{printf "%.10f", a + b}')
            sum_rw=$(awk -v a=$sum_rw -v b=$rw 'BEGIN{printf "%.10f", a + b}')
            sum_a=$(awk -v a=$sum_a -v b=$a 'BEGIN{printf "%.10f", a + b}')
            cnt=$((cnt+1))
          done <<< "$vals"
          avg_m=$(awk -v a=$sum_m -v n=$cnt 'BEGIN{if(n==0)print 0; else printf "%.6f", a/n}')
          avg_rw=$(awk -v a=$sum_rw -v n=$cnt 'BEGIN{if(n==0)print 0; else printf "%.6f", a/n}')
          avg_a=$(awk -v a=$sum_a -v n=$cnt 'BEGIN{if(n==0)print 0; else printf "%.6f", a/n}')

          # print average times and full ordering + pairwise diffs
          printf "AVERAGE (last %d) reps=%s threads=%s: mutex=%s s rwlock=%s s atomic=%s s\n" "$cnt" "$reps" "$th" "$avg_m" "$avg_rw" "$avg_a" | tee -a "$OUTTXT"
          # compute ordering and differences
          ordering=$(awk -v m=$avg_m -v r=$avg_rw -v a=$avg_a 'BEGIN{names[1]="mutex";v[1]=m; names[2]="rwlock";v[2]=r; names[3]="atomic";v[3]=a; for(i=1;i<=3;i++) for(j=i+1;j<=3;j++) if(v[i]>v[j]){tmp=v[i];v[i]=v[j];v[j]=tmp; tn=names[i];names[i]=names[j];names[j]=tn} printf "%s>%s>%s", names[1], names[2], names[3]}')
          # pairwise diffs: faster is earlier in ordering
          diff_lines=$(awk -v m=$avg_m -v r=$avg_rw -v a=$avg_a 'BEGIN{names["mutex"]=m; names["rwlock"]=r; names["atomic"]=a; ord=ARGV[1]; split(ord, o, ">"); ARGV[1]=""; for(i=1;i<=3;i++) for(j=i+1;j<=3;j++){fast=o[i]; slow=o[j]; f=names[fast]; s=names[slow]; abs=s-f; pct=(s==0?0:(abs/s)*100); printf "%s vs %s: %+.6fs (%.2f%% faster)\n", fast, slow, abs, pct}}' "$ordering")
          printf "\n=== Comparison: %s ===\n" "$ordering" | tee -a "$OUTTXT"
          # concise mutex vs rwlock percent summary
          mr_pct=$(awk -v m=$avg_m -v r=$avg_rw 'BEGIN{ if(m==r) printf "equal"; else if(r==0) printf "rwlock=0"; else if(m<r) printf "mutex is %.2f%% faster", (r-m)/r*100; else printf "rwlock is %.2f%% faster", (m-r)/m*100 }')
          printf "  [mutex vs rwlock] %s\n" "$mr_pct" | tee -a "$OUTTXT"
          # print each diff on its own prefixed line for visibility
          printf "%s" "$diff_lines" | while IFS= read -r line; do printf "  - %s\n" "$line" ; done | tee -a "$OUTTXT"
          printf "\n" >> "$OUTTXT"
        fi
      fi

    done
    echo "" >> "$OUTTXT"
  done
done

# Final averages
echo "" >> "$OUTTXT"
echo "FINAL AVERAGES:" >> "$OUTTXT"
for reps in "${REPS[@]}"; do
  for th in "${THREADS[@]}"; do
    vals=$(awk -F, -v r=$reps -v t=$th '$1==r && $2==t {print $4","$5","$6}' "$OUTCSV")
    if [ -n "$vals" ]; then
      sum_m=0
      sum_rw=0
      sum_a=0
      cnt=0
      while IFS=, read -r m rw a; do
        sum_m=$(awk -v a=$sum_m -v b=$m 'BEGIN{printf "%.10f", a + b}')
        sum_rw=$(awk -v a=$sum_rw -v b=$rw 'BEGIN{printf "%.10f", a + b}')
        sum_a=$(awk -v a=$sum_a -v b=$a 'BEGIN{printf "%.10f", a + b}')
        cnt=$((cnt+1))
      done <<< "$vals"
      if [ $cnt -gt 0 ]; then
        avg_m=$(awk -v a=$sum_m -v n=$cnt 'BEGIN{printf "%.6f", a/n}')
        avg_rw=$(awk -v a=$sum_rw -v n=$cnt 'BEGIN{printf "%.6f", a/n}')
        avg_a=$(awk -v a=$sum_a -v n=$cnt 'BEGIN{printf "%.6f", a/n}')

        printf "FINAL AVG reps=%s threads=%s over %d runs: mutex=%s s rwlock=%s s atomic=%s s\n" "$reps" "$th" "$cnt" "$avg_m" "$avg_rw" "$avg_a" | tee -a "$OUTTXT"
        ordering=$(awk -v m=$avg_m -v r=$avg_rw -v a=$avg_a 'BEGIN{names[1]="mutex";v[1]=m; names[2]="rwlock";v[2]=r; names[3]="atomic";v[3]=a; for(i=1;i<=3;i++) for(j=i+1;j<=3;j++) if(v[i]>v[j]){tmp=v[i];v[i]=v[j];v[j]=tmp; tn=names[i];names[i]=names[j];names[j]=tn} printf "%s>%s>%s", names[1], names[2], names[3]}')
        diff_lines=$(awk -v m=$avg_m -v r=$avg_rw -v a=$avg_a 'BEGIN{names["mutex"]=m; names["rwlock"]=r; names["atomic"]=a; ord=ARGV[1]; split(ord, o, ">"); ARGV[1]=""; for(i=1;i<=3;i++) for(j=i+1;j<=3;j++){fast=o[i]; slow=o[j]; f=names[fast]; s=names[slow]; abs=s-f; pct=(s==0?0:(abs/s)*100); printf "%s vs %s: %+.6fs (%.2f%% faster)\n", fast, slow, abs, pct}}' "$ordering")
        printf "\n=== Comparison: %s ===\n" "$ordering" | tee -a "$OUTTXT"
        mr_pct=$(awk -v m=$avg_m -v r=$avg_rw 'BEGIN{ if(m==r) printf "equal"; else if(r==0) printf "rwlock=0"; else if(m<r) printf "mutex is %.2f%% faster", (r-m)/r*100; else printf "rwlock is %.2f%% faster", (m-r)/m*100 }')
        printf "  [mutex vs rwlock] %s\n" "$mr_pct" | tee -a "$OUTTXT"
        printf "%s" "$diff_lines" | while IFS= read -r line; do printf "  - %s\n" "$line" ; done | tee -a "$OUTTXT"
        printf "\n" >> "$OUTTXT"
      fi
    fi
  done
done

echo "Done. CSV -> $OUTCSV, report -> $OUTTXT"
