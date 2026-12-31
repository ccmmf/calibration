set -u
T=$1
run() { echo "\$ Rscript reports/R/build_controlled_benchmark.R   # in $(basename $PWD)"; Rscript reports/R/build_controlled_benchmark.R 2>&1 | tail -4; echo "exit status: ${PIPESTATUS[0]}"; }
echo "=== Case A: HEAD builder with the Feb 29 drop line removed (reintroduces the original bug) ==="
rm -rf $T/guardA && cp -r $T/head $T/guardA && cd $T/guardA
sed -i '/daily <- daily\[daily\$month_day != "02-29", \]/d' reports/R/build_controlled_benchmark.R
grep -c '02-29", ]' reports/R/build_controlled_benchmark.R | sed 's/^/remaining drop lines: /'
run
echo
echo "=== Case B: HEAD builder, one annual year missing for one plotted calendar day (site 14, cover, 2018 day 100) ==="
rm -rf $T/guardB && cp -r $T/head $T/guardB && cd $T/guardB
python3 - <<'PY'
import csv, hashlib, json
p='examples/4_controlled_benchmark/results/daily_diagnostics.csv'
rows=list(csv.reader(open(p))); h=rows[0]; i={k:j for j,k in enumerate(h)}
keep=[r for r in rows[1:] if not (r[i['system']]=='annual' and r[i['site_id']]=='14' and r[i['variant']]=='cover' and r[i['prep_years']]=='8' and r[i['year']]=='2018' and r[i['day']]=='100')]
print('rows removed:', len(rows)-1-len(keep))
with open(p,'w',newline='') as f: w=csv.writer(f, lineterminator='\n'); w.writerow(h); w.writerows(keep)
m='examples/4_controlled_benchmark/results/manifest.json'; man=json.load(open(m))
for rec in man['files']:
    if rec['file']=='results/daily_diagnostics.csv': rec['sha256']=hashlib.sha256(open(p,'rb').read()).hexdigest(); print('disposable manifest re-pinned for', rec['file'])
json.dump(man, open(m,'w'), indent=2)
PY
run
echo
echo "=== Case C: HEAD builder, one rice year missing for one plotted calendar day (rice, baseline, 2019 June 20) ==="
rm -rf $T/guardC && cp -r $T/head $T/guardC && cd $T/guardC
python3 - <<'PY'
import csv, hashlib, json, datetime as dt
p='examples/4_controlled_benchmark/results/daily_diagnostics.csv'
rows=list(csv.reader(open(p))); h=rows[0]; i={k:j for j,k in enumerate(h)}
d=str(dt.date(2019,6,20).timetuple().tm_yday)
keep=[r for r in rows[1:] if not (r[i['system']]=='rice' and r[i['variant']]=='baseline' and r[i['prep_years']]=='8' and r[i['year']]=='2019' and r[i['day']]==d)]
print('rows removed:', len(rows)-1-len(keep))
with open(p,'w',newline='') as f: w=csv.writer(f, lineterminator='\n'); w.writerow(h); w.writerows(keep)
m='examples/4_controlled_benchmark/results/manifest.json'; man=json.load(open(m))
for rec in man['files']:
    if rec['file']=='results/daily_diagnostics.csv': rec['sha256']=hashlib.sha256(open(p,'rb').read()).hexdigest(); print('disposable manifest re-pinned for', rec['file'])
json.dump(man, open(m,'w'), indent=2)
PY
run
