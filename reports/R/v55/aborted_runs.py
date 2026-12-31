"""Runs of the SIPNET main rerun that abort (no 2023.nc; SIPNET main exits when a stock falls below -1e-8) or end with
non finite output, and the contrast pairs they remove. Reads runs/<arm>/output/out/ENS-*/logfile.txt and the arm totals.
Writes analysis/excluded_runs_main.csv (arm, member, site, cause, stock, value, date, message) and
analysis/excluded_pairs_main.csv (contrast, member, site, which arm is excluded). usage: python3 -I aborted_runs.py <dir>"""
import csv, sys, re, pathlib, collections, datetime
D = pathlib.Path(sys.argv[1]); A = D / "analysis"
# SIPNET main rejects a day whose harvest events together remove or transfer more than the whole pool (v2.2.0 ran them).
HARV = re.compile(r"Harvest event\(s\) at year (\d+) day (\d+) has total above-ground or below-ground removal \+ transfer fraction > 1\.0 \(above ([0-9.]+)")
PAT = re.compile(r"Non-negative stock constraint violated for (\S+) \(value\s*(\S+)\) year (\d+) day (\d+)")
tot = {}
for f in ("arm_totals_full.csv", "arm_totals_batch2.csv"):
    for r in csv.DictReader(open(A / f)): tot[(r["arm"], r["member"], r["site_id"])] = r
# Runs that run_rest_main.qsub found without a complete segment set (checks/<arm>/not_configured.txt) were never run.
_nc = {}
def s_nc(arm, m, s):
    if arm not in _nc:
        f = D / "checks" / arm / "not_configured.txt"
        _nc[arm] = set(f.read_text().split()) if f.exists() else set()
    return f"ENS-{int(m):05d}-{s}" in _nc[arm]
rows = []
for (arm, m, s), r in sorted(tot.items()):
    yo = int(float(r["years_ok"])); nf = r.get("nonfinite", "")
    if yo == 8 and nf not in ("", "NA") and float(nf) == 0: continue
    log = D / "runs" / arm / "output" / "out" / f"ENS-{int(m):05d}-{s}" / "logfile.txt"
    text = log.read_text(errors="replace") if log.exists() else ""
    e = PAT.search(text)
    err = next((l.strip() for l in text.splitlines() if "[ERROR" in l), "")
    row = dict(arm=arm, member=m, site_id=s, years_ok=yo, stock="", value="", date="", cause="", message=err[:200])
    if yo == 8:
        row["cause"] = "non finite output (run finished)"
    elif e:
        v = float(e.group(2)); y, d = int(e.group(3)), int(e.group(4))
        row.update(stock=e.group(1), value=e.group(2), date=str(datetime.date(y, 1, 1) + datetime.timedelta(d - 1)))
        # plant mortality logged on the same model step as the error (SIPNET prints "year Y day D time T" on both lines)
        step = re.search(r"year \d+ day \d+ time\s+[0-9.]+", text[e.start():e.start() + 300]).group(0)
        mort = [l for l in text[:e.start()].splitlines()[-5:] if "Plant mortality detected" in l and step in l]
        row["cause"] = ("rounding size negative (|value| < 1e-4)" if abs(v) < 1e-4 else
                        "negative stock at plant death: wood or root C below zero" if mort and "wood or total root" in mort[-1] else
                        "negative stock at plant death: harvest kill" if mort else "negative stock, other")
    elif HARV.search(text):
        h = HARV.search(text); y, d = int(h.group(1)), int(h.group(2))
        row.update(stock="harvest fraction", value=h.group(3), date=str(datetime.date(y, 1, 1) + datetime.timedelta(d - 1)))
        row["cause"] = "same day harvest events remove more than 100% (events input)"
    elif s_nc(arm, m, s):
        row["cause"] = "not configured: develop writer stops on a zero length segment"
    else:
        row["cause"] = "aborted, other error" if err else "no output, no error in log"
    rows.append(row)
cols = ["arm", "member", "site_id", "years_ok", "cause", "stock", "value", "date", "message"]
with open(A / "excluded_runs_main.csv", "w", newline="") as f:
    w = csv.DictWriter(f, cols); w.writeheader(); w.writerows(rows)
bad = {(r["arm"], r["member"], r["site_id"]) for r in rows}
PAIRS = [("cover", "cover_annual", "cover_none"), ("cover_vs_split_diagnostic", "cover_annual", "cover_none_split"),
         ("tillage_zero", "tillage_zero", "tillage_reference"), ("tillage_reduced", "tillage_reduced", "tillage_reference"),
         ("organic_substitution", "organic_substitution", "fertilizer_reference"), ("mineral_N_zero", "mineral_N_zero", "fertilizer_reference"),
         ("mineral_N_half", "mineral_N_half", "fertilizer_reference"), ("mineral_N_one_half", "mineral_N_one_half", "fertilizer_reference"),
         ("rice_one_dry", "rice_one_dry", "rice_irrigated_reference"), ("rice_two_dry", "rice_two_dry", "rice_irrigated_reference")]
pairs = []
for c, t, k in PAIRS:
    for (arm, m, s) in tot:
        if arm != t: continue
        tb, kb = (t, m, s) in bad, (k, m, s) in bad
        if tb or kb: pairs.append(dict(contrast=c, member=m, site_id=s, treatment_excluded=int(tb), control_excluded=int(kb)))
with open(A / "excluded_pairs_main.csv", "w", newline="") as f:
    w = csv.DictWriter(f, ["contrast", "member", "site_id", "treatment_excluded", "control_excluded"]); w.writeheader(); w.writerows(pairs)
n = collections.Counter(a for a, _, _ in tot)
print("excluded runs", len(rows), "of", len(tot))
for arm in sorted(n):
    c = collections.Counter(r["cause"] for r in rows if r["arm"] == arm)
    print(f"  {arm:26s} {sum(c.values()):4d} of {n[arm]:5d}  " + "; ".join(f"{k} {v}" for k, v in c.most_common()))
print("by cause:", dict(collections.Counter(r["cause"] for r in rows)))
print("by stock:", dict(collections.Counter(r["stock"] for r in rows)))
print("site-members affected:", len({(m, s) for _, m, s in bad}), "| sites:", sorted({s for _, _, s in bad}, key=int))
print("pairs dropped per contrast:", dict(collections.Counter(p["contrast"] for p in pairs)))
