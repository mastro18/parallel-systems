#!/usr/bin/env bash

set -euo pipefail

OUTDIR_CSV="results/csv"
OUTDIR_TXT="results/txt"
OUTCSV="$OUTDIR_CSV/results_1_4.csv"
OUTTXT="$OUTDIR_TXT/results_1_4.txt"

# sensible small defaults so smoke runs finish quickly; change as needed
ACCOUNTS_STR="10 1000 100000"
TRANS_STR="10 1000 10000"
READ_PCTS_STR="10 50 90"
MODES_STR="global mutex rwlock"
THREADS_STR="4"
REPEATS=4

read -r -a ACCS <<< "$ACCOUNTS_STR"
read -r -a TRANS <<< "$TRANS_STR"
read -r -a READS <<< "$READ_PCTS_STR"
read -r -a MODES <<< "$MODES_STR"
read -r -a THREADS <<< "$THREADS_STR"

mkdir -p "$OUTDIR_CSV" "$OUTDIR_TXT"

echo "accounts,trans_per_thread,read_pct,mode,threads,run,parallel_s,match" > "$OUTCSV"
echo "1_4 benchmark run" > "$OUTTXT"
echo "$(date)" >> "$OUTTXT"
echo "" >> "$OUTTXT"

echo "Building 1_4..."
make 1_4 >/dev/null

for acc in "${ACCS[@]}"; do
  for tr in "${TRANS[@]}"; do
    for rp in "${READS[@]}"; do
      for th in "${THREADS[@]}"; do
        # run each mode REPEATS times
        for mode in "${MODES[@]}"; do
          for run in $(seq 1 $REPEATS); do
            printf "Running accounts=%s trans=%s read=%s mode=%s threads=%s run=%s\n" "$acc" "$tr" "$rp" "$mode" "$th" "$run"
            out=$(make run-1_4 ARGS="$acc $tr $rp $mode $th" 2>&1 || true)

            parallel=$(printf "%s" "$out" | grep -i "parallel time" | head -n1 | awk -F":" '{print $2}' | awk '{print $1}')
            match=$(printf "%s" "$out" | grep -i "Account balances match" >/dev/null && echo yes || echo no)

            parallel=${parallel:-0}

            echo "$acc,$tr,$rp,$mode,$th,$run,$parallel,$match" >> "$OUTCSV"

            printf "accounts=%s trans=%s read=%s mode=%s threads=%s run=%s: parallel=%s s match=%s\n" "$acc" "$tr" "$rp" "$mode" "$th" "$run" "$parallel" "$match" >> "$OUTTXT"
            printf "\n" >> "$OUTTXT"
          done
        done

        # After we've run all modes REPEATS times, compute average per-mode and compare
        # gather averages for each mode
        avg_m_global=0; avg_m_mutex=0; avg_m_rw=0; cnt_g=0; cnt_mu=0; cnt_rw=0
        for mode in "${MODES[@]}"; do
          vals=$(awk -F, -v a=$acc -v t=$tr -v r=$rp -v m="$mode" -v th=$th '$1==a && $2==t && $3==r && $4==m && $5==th {print $7}' "$OUTCSV")
          if [ -n "$vals" ]; then
            sum=0; cnt=0
            while IFS= read -r v; do
              sum=$(awk -v a=$sum -v b=$v 'BEGIN{printf "%.10f", a + b}')
              cnt=$((cnt+1))
            done <<< "$vals"
            if [ $cnt -gt 0 ]; then
              avg=$(awk -v a=$sum -v n=$cnt 'BEGIN{printf "%.6f", a/n}')
            else
              avg=0
            fi
          else
            avg=0
            cnt=0
          fi
          case "$mode" in
            global) avg_m_global=$avg; cnt_g=$cnt ;;
            mutex) avg_m_mutex=$avg; cnt_mu=$cnt ;;
            rwlock) avg_m_rw=$avg; cnt_rw=$cnt ;;
          esac
        done

        # print averages and comparisons
        printf "AVERAGE (over runs) accounts=%s trans=%s read=%s threads=%s:\n" "$acc" "$tr" "$rp" "$th" | tee -a "$OUTTXT"
        printf "  global=%s s mutex=%s s rwlock=%s s\n" "$avg_m_global" "$avg_m_mutex" "$avg_m_rw" | tee -a "$OUTTXT"

        ordering=$(awk -v g=$avg_m_global -v m=$avg_m_mutex -v r=$avg_m_rw 'BEGIN{names[1]="global";v[1]=g; names[2]="mutex";v[2]=m; names[3]="rwlock";v[3]=r; for(i=1;i<=3;i++) for(j=i+1;j<=3;j++) if(v[i]>v[j]){tmp=v[i];v[i]=v[j];v[j]=tmp; tn=names[i];names[i]=names[j];names[j]=tn} printf "%s>%s>%s", names[1], names[2], names[3]}')

        printf "\n=== Comparison: %s ===\n" "$ordering" | tee -a "$OUTTXT"
        # concise summary for all pairwise comparisons
        pairs=("global mutex" "global rwlock" "mutex rwlock")
        for p in "${pairs[@]}"; do
          set -- $p
          a=$1; b=$2
          # map names to times
          ta=0; tb=0
          case "$a" in
            global) ta=$avg_m_global ;;
            mutex) ta=$avg_m_mutex ;;
            rwlock) ta=$avg_m_rw ;;
          esac
          case "$b" in
            global) tb=$avg_m_global ;;
            mutex) tb=$avg_m_mutex ;;
            rwlock) tb=$avg_m_rw ;;
          esac
          cmp=$(awk -v ta=$ta -v tb=$tb -v a="$a" -v b="$b" 'BEGIN{ if(ta==tb){ printf "[ %s vs %s ] equal", a, b; } else if(ta<tb){ pct=(tb-ta)/tb*100; printf "[ %s vs %s ] %s is %.2f%% faster", a, b, a, pct } else { pct=(ta-tb)/ta*100; printf "[ %s vs %s ] %s is %.2f%% faster", a, b, b, pct } }')
          printf "  %s\n" "$cmp" | tee -a "$OUTTXT"
        done
        printf "\n" >> "$OUTTXT"

      done
    done
  done
done

echo "Done. CSV -> $OUTCSV, report -> $OUTTXT"

# Final summary: aggregate by read percentage (ignore other variables)
printf "\nSUMMARY BY READ PERCENT (ignores accounts/trans/threads/mode)\n" | tee -a "$OUTTXT"
for rp in "${READS[@]}"; do
  # collect all parallel times for this read percent
  vals=$(awk -F, -v r=$rp 'NR>1 && $3==r {print $7}' "$OUTCSV")
  if [ -z "$vals" ]; then
    printf "read=%s: no data\n" "$rp" | tee -a "$OUTTXT"
    continue
  fi
  cnt=$(printf "%s\n" "$vals" | wc -l | tr -d ' ')
  sum=$(printf "%s\n" "$vals" | awk '{s+=$1} END{printf "%.6f", s}')
  avg=$(awk -v s=$sum -v n=$cnt 'BEGIN{ if(n==0) print "0.000000"; else printf "%.6f", s/n }')
  median=$(printf "%s\n" "$vals" | sort -n | awk -v n=$cnt ' {a[NR]=$1} END{ if(n==0) print "0.000000"; else if(n%2==1) printf "%.6f", a[(n+1)/2]; else printf "%.6f", (a[n/2]+a[n/2+1])/2 }')

  printf "\nread=%s: runs=%d overall_avg=%s s median=%s s\n" "$rp" "$cnt" "$avg" "$median" | tee -a "$OUTTXT"

  # per-mode averages for this read percent
  for mode in "${MODES[@]}"; do
    mv=$(awk -F, -v r=$rp -v m="$mode" 'NR>1 && $3==r && $4==m {print $7}' "$OUTCSV")
    if [ -z "$mv" ]; then
      printf "  %s: no data\n" "$mode" | tee -a "$OUTTXT"
      continue
    fi
    mcnt=$(printf "%s\n" "$mv" | wc -l | tr -d ' ')
    msum=$(printf "%s\n" "$mv" | awk '{s+=$1} END{printf "%.6f", s}')
    mavg=$(awk -v s=$msum -v n=$mcnt 'BEGIN{ if(n==0) print "0.000000"; else printf "%.6f", s/n }')
    printf "  %s: runs=%d avg=%s s\n" "$mode" "$mcnt" "$mavg" | tee -a "$OUTTXT"
    case "$mode" in
      global) summary_global_avg=$mavg ;;
      mutex) summary_mutex_avg=$mavg ;;
      rwlock) summary_rwlock_avg=$mavg ;;
    esac
  done

  # print mutex vs rwlock percentage (concise)
  smu=${summary_mutex_avg:-0}
  srw=${summary_rwlock_avg:-0}
  mr_pct=$(awk -v mu=$smu -v rw=$srw 'BEGIN{ if(mu==rw) printf "equal"; else if(mu<rw){ if(rw==0) printf "mutex=0"; else printf "mutex is %.2f%% faster", (rw-mu)/rw*100 } else { if(mu==0) printf "rwlock=0"; else printf "rwlock is %.2f%% faster", (mu-rw)/mu*100 } }')
  printf "  [mutex vs rwlock] %s\n" "$mr_pct" | tee -a "$OUTTXT"
done

# Additional summaries: group by accounts, transactions, mode, and threads (ignore other variables)
printf "\nSUMMARY BY ACCOUNTS (ignores trans/read/mode/threads)\n" | tee -a "$OUTTXT"
for acc in "${ACCS[@]}"; do
  vals=$(awk -F, -v a=$acc 'NR>1 && $1==a {print $7}' "$OUTCSV")
  if [ -z "$vals" ]; then
    printf "accounts=%s: no data\n" "$acc" | tee -a "$OUTTXT"
    continue
  fi
  cnt=$(printf "%s\n" "$vals" | wc -l | tr -d ' ')
  sum=$(printf "%s\n" "$vals" | awk '{s+=$1} END{printf "%.6f", s}')
  avg=$(awk -v s=$sum -v n=$cnt 'BEGIN{ if(n==0) print "0.000000"; else printf "%.6f", s/n }')
  median=$(printf "%s\n" "$vals" | sort -n | awk -v n=$cnt ' {a[NR]=$1} END{ if(n==0) print "0.000000"; else if(n%2==1) printf "%.6f", a[(n+1)/2]; else printf "%.6f", (a[n/2]+a[n/2+1])/2 }')
  printf "\naccounts=%s: runs=%d overall_avg=%s s median=%s s\n" "$acc" "$cnt" "$avg" "$median" | tee -a "$OUTTXT"
  for mode in "${MODES[@]}"; do
    mv=$(awk -F, -v a=$acc -v m="$mode" 'NR>1 && $1==a && $4==m {print $7}' "$OUTCSV")
    if [ -z "$mv" ]; then
      printf "  %s: no data\n" "$mode" | tee -a "$OUTTXT"
      continue
    fi
    mcnt=$(printf "%s\n" "$mv" | wc -l | tr -d ' ')
    msum=$(printf "%s\n" "$mv" | awk '{s+=$1} END{printf "%.6f", s}')
    mavg=$(awk -v s=$msum -v n=$mcnt 'BEGIN{ if(n==0) print "0.000000"; else printf "%.6f", s/n }')
    printf "  %s: runs=%d avg=%s s\n" "$mode" "$mcnt" "$mavg" | tee -a "$OUTTXT"
    case "$mode" in
      global) summary_global_avg=$mavg ;;
      mutex) summary_mutex_avg=$mavg ;;
      rwlock) summary_rwlock_avg=$mavg ;;
    esac
  done
  smu=${summary_mutex_avg:-0}
  srw=${summary_rwlock_avg:-0}
  mr_pct=$(awk -v mu=$smu -v rw=$srw 'BEGIN{ if(mu==rw) printf "equal"; else if(mu<rw){ if(rw==0) printf "mutex=0"; else printf "mutex is %.2f%% faster", (rw-mu)/rw*100 } else { if(mu==0) printf "rwlock=0"; else printf "rwlock is %.2f%% faster", (mu-rw)/mu*100 } }')
  printf "  [mutex vs rwlock] %s\n" "$mr_pct" | tee -a "$OUTTXT"
done

printf "\nSUMMARY BY TRANSACTIONS (ignores accounts/read/mode/threads)\n" | tee -a "$OUTTXT"
for tr in "${TRANS[@]}"; do
  vals=$(awk -F, -v t=$tr 'NR>1 && $2==t {print $7}' "$OUTCSV")
  if [ -z "$vals" ]; then
    printf "trans=%s: no data\n" "$tr" | tee -a "$OUTTXT"
    continue
  fi
  cnt=$(printf "%s\n" "$vals" | wc -l | tr -d ' ')
  sum=$(printf "%s\n" "$vals" | awk '{s+=$1} END{printf "%.6f", s}')
  avg=$(awk -v s=$sum -v n=$cnt 'BEGIN{ if(n==0) print "0.000000"; else printf "%.6f", s/n }')
  median=$(printf "%s\n" "$vals" | sort -n | awk -v n=$cnt ' {a[NR]=$1} END{ if(n==0) print "0.000000"; else if(n%2==1) printf "%.6f", a[(n+1)/2]; else printf "%.6f", (a[n/2]+a[n/2+1])/2 }')
  printf "\ntrans=%s: runs=%d overall_avg=%s s median=%s s\n" "$tr" "$cnt" "$avg" "$median" | tee -a "$OUTTXT"
  for mode in "${MODES[@]}"; do
    mv=$(awk -F, -v t=$tr -v m="$mode" 'NR>1 && $2==t && $4==m {print $7}' "$OUTCSV")
    if [ -z "$mv" ]; then
      printf "  %s: no data\n" "$mode" | tee -a "$OUTTXT"
      continue
    fi
    mcnt=$(printf "%s\n" "$mv" | wc -l | tr -d ' ')
    msum=$(printf "%s\n" "$mv" | awk '{s+=$1} END{printf "%.6f", s}')
    mavg=$(awk -v s=$msum -v n=$mcnt 'BEGIN{ if(n==0) print "0.000000"; else printf "%.6f", s/n }')
    printf "  %s: runs=%d avg=%s s\n" "$mode" "$mcnt" "$mavg" | tee -a "$OUTTXT"
    case "$mode" in
      global) summary_global_avg=$mavg ;;
      mutex) summary_mutex_avg=$mavg ;;
      rwlock) summary_rwlock_avg=$mavg ;;
    esac
  done
  smu=${summary_mutex_avg:-0}
  srw=${summary_rwlock_avg:-0}
  mr_pct=$(awk -v mu=$smu -v rw=$srw 'BEGIN{ if(mu==rw) printf "equal"; else if(mu<rw){ if(rw==0) printf "mutex=0"; else printf "mutex is %.2f%% faster", (rw-mu)/rw*100 } else { if(mu==0) printf "rwlock=0"; else printf "rwlock is %.2f%% faster", (mu-rw)/mu*100 } }')
  printf "  [mutex vs rwlock] %s\n" "$mr_pct" | tee -a "$OUTTXT"
done

printf "\nSUMMARY BY MODE (ignores accounts/trans/read/threads)\n" | tee -a "$OUTTXT"
for mode in "${MODES[@]}"; do
  vals=$(awk -F, -v m="$mode" 'NR>1 && $4==m {print $7}' "$OUTCSV")
  if [ -z "$vals" ]; then
    printf "mode=%s: no data\n" "$mode" | tee -a "$OUTTXT"
    continue
  fi
  cnt=$(printf "%s\n" "$vals" | wc -l | tr -d ' ')
  sum=$(printf "%s\n" "$vals" | awk '{s+=$1} END{printf "%.6f", s}')
  avg=$(awk -v s=$sum -v n=$cnt 'BEGIN{ if(n==0) print "0.000000"; else printf "%.6f", s/n }')
  median=$(printf "%s\n" "$vals" | sort -n | awk -v n=$cnt ' {a[NR]=$1} END{ if(n==0) print "0.000000"; else if(n%2==1) printf "%.6f", a[(n+1)/2]; else printf "%.6f", (a[n/2]+a[n/2+1])/2 }')
  printf "\nmode=%s: runs=%d overall_avg=%s s median=%s s\n" "$mode" "$cnt" "$avg" "$median" | tee -a "$OUTTXT"
done

printf "\nSUMMARY BY THREADS (ignores accounts/trans/read/mode)\n" | tee -a "$OUTTXT"
for th in "${THREADS[@]}"; do
  vals=$(awk -F, -v th=$th 'NR>1 && $5==th {print $7}' "$OUTCSV")
  if [ -z "$vals" ]; then
    printf "threads=%s: no data\n" "$th" | tee -a "$OUTTXT"
    continue
  fi
  cnt=$(printf "%s\n" "$vals" | wc -l | tr -d ' ')
  sum=$(printf "%s\n" "$vals" | awk '{s+=$1} END{printf "%.6f", s}')
  avg=$(awk -v s=$sum -v n=$cnt 'BEGIN{ if(n==0) print "0.000000"; else printf "%.6f", s/n }')
  median=$(printf "%s\n" "$vals" | sort -n | awk -v n=$cnt ' {a[NR]=$1} END{ if(n==0) print "0.000000"; else if(n%2==1) printf "%.6f", a[(n+1)/2]; else printf "%.6f", (a[n/2]+a[n/2+1])/2 }')
  printf "\nthreads=%s: runs=%d overall_avg=%s s median=%s s\n" "$th" "$cnt" "$avg" "$median" | tee -a "$OUTTXT"
done

