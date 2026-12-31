#!/bin/bash
# Post processing for the SIPNET main rerun; called by extract_main.qsub (env 1.18 active, R_LIBS empty).
set -euo pipefail
N=/projectnb/dietzelab/ccmmf/usr/adey2/tmp/contrasts_v55/fullrun_main_20261224
O=/projectnb/dietzelab/ccmmf/usr/adey2/tmp/contrasts_v55/fullrun_jan1_20261222
P="/share/pkg.8/python3/3.12.4/install/bin/python3 -I"
export TMPDIR=$N/tmp
cd $N
echo "post start $(date)"
EXTRACT_OUT=$N/analysis/arm_totals_full.csv Rscript tools/extract_main.R $N 16 baseline cover_none cover_none_split cover_annual tillage_reference tillage_zero rice_irrigated_reference rice_one_dry rice_two_dry
EXTRACT_OUT=$N/analysis/arm_totals_batch2.csv Rscript tools/extract_main.R $N 16 tillage_reduced fertilizer_reference organic_substitution mineral_N_zero mineral_N_half mineral_N_one_half
[ -s $N/analysis/prev_arm_totals_all.csv ] || EXTRACT_OUT=$N/analysis/prev_arm_totals_all.csv Rscript tools/extract_main.R $O 16
$P tools/events_identical.py $N
# events and cycles are byte identical between the passes (verify_build.sh), so the jan1 table must match
cmp analysis/events_identical.csv analysis/jan1_published/events_identical.csv && cp -p analysis/events_identical.csv analysis/prev_events_identical.csv
$P tools/aborted_runs.py $N
$P tools/analyze_main.py $N new
$P tools/analyze_main.py $N prev
$P tools/run_checks_main.py $N
$P tools/param_audit.py $N
Rscript tools/restart_compare.R
$P tools/compare_main.py $N
$P tools/write_summary_main.py $N
echo "EXTRACT_DONE $(date)"
