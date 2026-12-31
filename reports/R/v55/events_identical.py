"""For every contrast pair, flag site-members whose treatment events and cycles files are byte-identical to the
control's (the treatment changes nothing there). Writes analysis/events_identical.csv. Read-only on the runs.
usage: python3 -I events_identical.py <fullrun_dir>"""
import csv, sys, pathlib, filecmp
D = pathlib.Path(sys.argv[1])
PAIRS = [("cover_annual", "cover_none"), ("cover_annual", "cover_none_split"), ("tillage_zero", "tillage_reference"),
         ("tillage_reduced", "tillage_reference"), ("organic_substitution", "fertilizer_reference"),
         ("mineral_N_zero", "fertilizer_reference"), ("mineral_N_half", "fertilizer_reference"),
         ("mineral_N_one_half", "fertilizer_reference"), ("rice_one_dry", "rice_irrigated_reference"),
         ("rice_two_dry", "rice_irrigated_reference"), ("baseline", "cover_none"), ("baseline", "tillage_reference"),
         ("baseline", "fertilizer_reference")]
out = []
for t, c in PAIRS:
    for ev in sorted((D / "runs" / t / "events").glob("events-*.in")):
        m, s = ev.stem.split("-", 2)[1:]
        cev = D / "runs" / c / "events" / ev.name
        if not cev.exists(): continue
        cy_t = D / "runs" / t / "events" / f"cycles-{m}-{s}.csv"; cy_c = D / "runs" / c / "events" / f"cycles-{m}-{s}.csv"
        same = filecmp.cmp(ev, cev, shallow=False) and filecmp.cmp(cy_t, cy_c, shallow=False)
        out.append(dict(treatment=t, control=c, member=m, site_id=s, identical=int(same)))
with open(D / "analysis" / "events_identical.csv", "w", newline="") as f:
    w = csv.DictWriter(f, list(out[0])); w.writeheader(); w.writerows(out)
import collections
n = collections.Counter((r["treatment"], r["control"]) for r in out); k = collections.Counter((r["treatment"], r["control"]) for r in out if r["identical"])
for p in PAIRS: print(f"{p[0]} vs {p[1]}: {n[p]} site-members, identical {k[p]}")
