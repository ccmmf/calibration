set -u
T=$1
mut() { # name file python-replace-old python-replace-new
  name=$1; file=$2; old=$3; new=$4
  rm -rf $T/mut && cp -r $T/head/examples/4_controlled_benchmark $T/mut && cd $T/mut
  python3 - "$file" "$old" "$new" <<'PY'
import sys; f,old,new=sys.argv[1:]; s=open(f).read(); assert s.count(old)==1,(old,s.count(old)); open(f,'w').write(s.replace(old,new))
PY
  echo "=== Mutant $name: in $file replace [$old] -> [$new] ==="
  for t in test_pilot_checks test_pilot; do
    out=$(PYTHONDONTWRITEBYTECODE=1 python3 -m unittest $t 2>&1); st=$?
    echo "--- python3 -m unittest $t -> exit $st"; echo "$out" | grep -E "^(FAIL|ERROR):|AssertionError|^Ran |^OK|^FAILED" | head -6
  done
  echo
}
mut "leap-blind calendar (calendar() converts dates with a common year 2017)" prepare_pilot.py "rows.append((doy(year, date), len(rows), typ, list(vals)))" "rows.append((doy(2017, date), len(rows), typ, list(vals)))"
mut "unsorted calendar (calendar() drops sorted())" prepare_pilot.py "for day, _, typ, vals in sorted(rows)]" "for day, _, typ, vals in rows]"
mut "clamp regex that misses SIPNET's clamp line" audit_logs.py "Non-negative stock constraint applied.*?value" "Non-negative constraint applied.*?value"
mut "clamp magnitude without abs()" audit_logs.py "clamps=[abs(float(x))" "clamps=[(float(x))"
rm -rf $T/mut
