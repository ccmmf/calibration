"""Compare the SIPNET main rerun (fullrun_main_20261224) with the jan1 pass (fullrun_jan1_20261222), like with like.

Both passes are extracted with extract_main.R and tabulated with analyze_main.py (prev_* = the jan1 pass), so the jan1
numbers here are recomputed from its own model outputs, not copied from its summary.

usage: python3 -I compare_main.py <main fullrun dir>
Reads analysis/{contrast_overall_v2,contrast_by_site_v2,organic_end_ratio,cover_per_site_year_v2,n2o_ef_summary}.csv and
their prev_* versions, analysis/{arm_totals_full,arm_totals_batch2,prev_arm_totals_all}.csv, design/ic_member_map.csv,
data/ic_storageN_written.csv, data/ic_soilN.csv. Writes analysis/main_compare_contrasts.csv, main_compare_arm_levels.csv,
main_compare_organic_ratio.csv, main_compare_alfalfa.csv, main_sites_changed_most.csv, main_unusable_runs.csv and
main_compare.md (the comparison section of contrast_summary.md).
"""
import csv, sys, math, pathlib, collections, statistics as st
import numpy as np

D = pathlib.Path(sys.argv[1]); A = D / "analysis"
rd = lambda f: list(csv.DictReader(open(f)))
q = lambda x, p: float(np.percentile(x, p))
fl = lambda v: float(v) if v not in (None, "", "NA", "nan") else float("nan")

pft = {(r["site_id"], f"{int(r['member']):03d}"): r["pft"] for r in rd(D / "design" / "ic_member_map.csv")}
site_pft = {s: p for (s, m), p in pft.items()}
STANDING = {"almond", "grass", "woody_perennial"}

# 1. contrasts, jan1 vs main
old = {(r["contrast"], r["subset"], r["variable"]): r for r in rd(A / "prev_contrast_overall_v2.csv")}
new = {(r["contrast"], r["subset"], r["variable"]): r for r in rd(A / "contrast_overall_v2.csv")}
VARS = ["d_soil_only_MgC_ha", "d_litter_MgC_ha", "d_soil_litter_MgC_ha", "end_soil_only_MgC_ha", "end_soil_litter_MgC_ha",
        "n2o_kgN_ha_8y", "ch4_kgC_ha_8y", "npp_MgC_ha_8y", "harvC_MgC_ha_8y", "end_ratio_soil_only", "end_ratio_soil_litter"]
cc = []
for k in new:
    if k[2] not in VARS or k not in old: continue
    o, n = old[k], new[k]
    cc.append(dict(contrast=k[0], subset=k[1], variable=k[2], jan1_site_members=o["site_members"], main_site_members=n["site_members"],
                   jan1_mean=o["mean"], jan1_p05=o["p05"], jan1_p95=o["p95"], main_mean=n["mean"], main_p05=n["p05"], main_p95=n["p95"],
                   change=round(float(n["mean"]) - float(o["mean"]), 6)))
with open(A / "main_compare_contrasts.csv", "w", newline="") as f:
    w = csv.DictWriter(f, list(cc[0])); w.writeheader(); w.writerows(cc)

po = {(r["pool"], r["points"]): r for r in rd(A / "prev_organic_end_ratio.csv")}
no = {(r["pool"], r["points"]): r for r in rd(A / "organic_end_ratio.csv")}
orr = [dict(pool=k[0], points=k[1], main_site_members=no[k]["site_members"], jan1_site_members=po[k]["site_members"],
            jan1_geometric=po[k]["geometric_mean"], main_geometric=no[k]["geometric_mean"], main_geometric_p05=no[k]["geometric_p05"],
            main_geometric_p95=no[k]["geometric_p95"], jan1_arithmetic=po[k]["arithmetic_mean"], main_arithmetic=no[k]["arithmetic_mean"],
            jan1_median=po[k]["site_member_median"], main_median=no[k]["site_member_median"]) for k in no if k in po]
with open(A / "main_compare_organic_ratio.csv", "w", newline="") as f:
    w = csv.DictWriter(f, list(orr[0])); w.writeheader(); w.writerows(orr)
pcy = {(r["group"], r["variable"]): r for r in rd(A / "prev_cover_per_site_year_v2.csv")}
ncy = {(r["group"], r["variable"]): r for r in rd(A / "cover_per_site_year_v2.csv")}
pef = {r["quantity"]: r for r in rd(A / "prev_n2o_ef_summary.csv")}; nef = {r["quantity"]: r for r in rd(A / "n2o_ef_summary.csv")}

# 2. arm levels, per member unweighted site mean then mean and 5-95% across members, by first segment pft group
def load_tot(files):
    t = collections.defaultdict(dict)
    for f in files:
        for r in rd(f): t[r["arm"]][(r["member"], r["site_id"])] = r
    return t
pt = load_tot([A / "prev_arm_totals_all.csv"]); nt = load_tot([A / "arm_totals_full.csv", A / "arm_totals_batch2.csv"])
LV = [("agb0_MgC_ha", "initial AGB"), ("gpp_MgC_ha", "GPP 8 y"), ("npp_MgC_ha", "NPP 8 y"), ("npp_2016_MgC_ha", "2016 NPP"),
      ("harvC_MgC_ha", "harvested C 8 y"), ("max_lai", "max LAI"), ("soil_only_start_MgC_ha", "soil only start"),
      ("soil_only_end_MgC_ha", "soil only end"), ("d_soil_only_MgC_ha", "soil only change"), ("litter_end_MgC_ha", "litter end"),
      ("d_soil_litter_MgC_ha", "soil + litter change"), ("n2o_kgN_ha", "N2O 8 y, kg N/ha"), ("ch4_kgC_ha", "CH4 8 y, kg C/ha")]
GROUPS = [("all sites", lambda s: True), ("bare start (annual crops and alfalfa)", lambda s: site_pft[s] not in STANDING),
          ("standing start (almond, grass, woody)", lambda s: site_pft[s] in STANDING),
          ("alfalfa", lambda s: site_pft[s] == "alfalfa"), ("almond", lambda s: site_pft[s] == "almond"),
          ("grass", lambda s: site_pft[s] == "grass"), ("woody_perennial", lambda s: site_pft[s] == "woody_perennial"),
          ("row", lambda s: site_pft[s] == "row"), ("corn", lambda s: site_pft[s] == "corn"), ("rice", lambda s: site_pft[s] == "rice")]

def lev(t, arm, v, keep):
    per = collections.defaultdict(list)
    for (m, s), r in t[arm].items():
        x = fl(r.get(v))
        if keep(s) and math.isfinite(x): per[m].append(x)
    mm = [st.mean(x) for x in per.values() if x]
    return (st.mean(mm), q(mm, 5), q(mm, 95), sum(len(x) for x in per.values())) if mm else None

al = []
for arm in nt:
    if arm not in pt: continue
    for g, keep in GROUPS:
        for v, lab in LV:
            o, n = lev(pt, arm, v, keep), lev(nt, arm, v, keep)
            if not o or not n: continue
            al.append(dict(arm=arm, group=g, variable=v, label=lab, main_site_members=n[3], jan1_site_members=o[3],
                           jan1_mean=round(o[0], 4), jan1_p05=round(o[1], 4), jan1_p95=round(o[2], 4), main_mean=round(n[0], 4),
                           main_p05=round(n[1], 4), main_p95=round(n[2], 4), change=round(n[0] - o[0], 4)))
with open(A / "main_compare_arm_levels.csv", "w", newline="") as f:
    w = csv.DictWriter(f, list(al[0])); w.writeheader(); w.writerows(al)
AL = {(r["arm"], r["group"], r["variable"]): r for r in al}

# 3. alfalfa site by site (cover_none arm, the control of the cover contrast; and baseline)
alf = []
for arm in ("cover_none", "baseline"):
    for s in sorted({s for s, p in site_pft.items() if p == "alfalfa"}, key=int):
        r = dict(arm=arm, site_id=s)
        for v in ("gpp_MgC_ha", "npp_MgC_ha", "harvC_MgC_ha", "max_lai", "n_harv", "d_soil_only_MgC_ha", "n2o_kgN_ha"):
            for lab, t in (("jan1", pt), ("main", nt)):
                x = [fl(t[arm][(m, s)].get(v)) for m in sorted({m for m, ss in t[arm] if ss == s})]
                x = [y for y in x if math.isfinite(y)]
                r[f"{lab}_{v}"] = round(st.mean(x), 4) if x else ""
        alf.append(r)
with open(A / "main_compare_alfalfa.csv", "w", newline="") as f:
    w = csv.DictWriter(f, list(alf[0])); w.writeheader(); w.writerows(alf)

# 4. sites whose contrasts changed most
os_ = {(r["contrast"], r["site_id"]): r for r in rd(A / "prev_contrast_by_site_v2.csv")}
ns_ = {(r["contrast"], r["site_id"]): r for r in rd(A / "contrast_by_site_v2.csv")}
MAIN = ["cover", "tillage_zero", "tillage_reduced", "organic_substitution", "mineral_N_zero", "mineral_N_one_half", "rice_one_dry", "rice_two_dry"]
sc = []
for c in MAIN:
    for v in ("d_soil_litter_MgC_ha", "d_soil_only_MgC_ha", "n2o_kgN_ha_8y"):
        rows = []
        for (cn, s), n in ns_.items():
            if cn != c or (c, s) not in os_ or "" in (n[f"{v}_mean"], os_[(c, s)][f"{v}_mean"]): continue
            a, b = float(os_[(c, s)][f"{v}_mean"]), float(n[f"{v}_mean"])
            rows.append(dict(contrast=c, variable=v, site_id=s, first_pft=site_pft[s], jan1_site_mean=round(a, 4),
                             main_site_mean=round(b, 4), change=round(b - a, 4)))
        rows.sort(key=lambda r: -abs(r["change"])); sc += [dict(r, rank=i + 1) for i, r in enumerate(rows[:10])]
with open(A / "main_sites_changed_most.csv", "w", newline="") as f:
    w = csv.DictWriter(f, list(sc[0])); w.writeheader(); w.writerows(sc)

# 5. runs that did not finish or end with non finite values, in each pass
un = []
for lab, t in (("jan1", pt), ("main", nt)):
    for arm, rr in t.items():
        for (m, s), r in rr.items():
            yo = int(float(r["years_ok"])); nf = fl(r.get("nonfinite"))
            if yo < 8 or (math.isfinite(nf) and nf > 0):
                un.append(dict(pass_=lab, arm=arm, member=m, site_id=s, first_pft=site_pft[s], years_ok=yo,
                               nonfinite=r.get("nonfinite", ""), first_nonfinite_soc=r.get("first_nonfinite_soc", "")))
with open(A / "main_unusable_runs.csv", "w", newline="") as f:
    w = csv.DictWriter(f, ["pass_", "arm", "member", "site_id", "first_pft", "years_ok", "nonfinite", "first_nonfinite_soc"])
    w.writeheader(); w.writerows(un)

# markdown
L = []; w = L.append
def cmp(c, sub, v, nd=2):
    o, n = old.get((c, sub, v)), new.get((c, sub, v))
    if not o or not n: return "n/a | n/a"
    f = (lambda x: f"{float(x):.{nd}f}") if "ratio" in v else (lambda x: f"{float(x):+.{nd}f}")
    return f"{f(o['mean'])} | {f(n['mean'])} [{f(n['p05'])}, {f(n['p95'])}]"
ALL = "all sites, zero where untreated"; ELIG = "V5.5 eligible sites (#288 sets)"
w("## 9. Change from the jan1 pass (fullrun_jan1_20261222)")
w("")
w("Same 20-row design, events, crop cycles, met, parameter and IC draws (IC copies add only plantStorageNInit, equal to the "
  "jan1 writer's value). Three things changed at once, so a difference below is their sum and cannot be split between them: "
  "(1) SIPNET main 41b008e1 instead of v2.2.0; (2) soil organic N starts from the IC files (develop writer) instead of 135 "
  "g N/m2 in every run; (3) the develop segment writer merges consecutive segments with the same PFT, so runs restart less "
  "often. Smaller writer changes ride along: event driven phenology turns off the internal leaf on/off days where the "
  "events have leafon/leafoff. cover_none_split now collapses to cover_none and no longer tests restarts; the restart test "
  "(section 4) found split and merged runs bit identical, so (3) changes nothing there and the difference is (1) plus (2).")
w("")
fr = lambda arm, g, v: AL.get((arm, g, v))
w("Flags:")
w("")
r = fr("fertilizer_reference", "all sites", "n2o_kgN_ha")
if r: w(f"- N2O: fertilizer reference arm level {r['jan1_mean']:.0f} -> {r['main_mean']:.0f} kg N/ha over 8 y (per member site mean); "
        "the rise comes with soil N read from the IC (median 660 against 135 g N/m2, soil C:N 48 -> 10), and carries into every N2O "
        "row of the #288 table.")
r = fr("cover_none", "alfalfa", "max_lai")
if r:
    def _top(t):
        x = [(fl(v.get("max_lai")), m, s) for (m, s), v in t["cover_none"].items() if site_pft[s] == "alfalfa"]
        return sorted((y for y in x if math.isfinite(y[0])), reverse=True)  # drop NaN before sorting
    tn, tp = _top(nt), _top(pt)
    w(f"- Alfalfa max LAI (cover_none, member mean of site means): {r['jan1_mean']:.1f} -> {r['main_mean']:.1f}; site-member maximum "
      f"{tp[0][0]:.1f} -> {tn[0][0]:.1f}, and {sum(y[0] > 15 for y in tn)} of {len(tn)} site-members are above 15 (jan1 "
      f"{sum(y[0] > 15 for y in tp)}), mostly members " + ", ".join(sorted({m for _, m, _ in tn[:8]})) + ".")
g, gl = fr("cover_none", "grass", "gpp_MgC_ha"), fr("cover_none", "grass", "max_lai")
w("- Develop writer: grass laiInit x2.08 (180 runs, 9 sites) and event-only phenology at site 16073 member 016." +
  (f" Grass sites (cover_none) also grow much more: GPP 8 y {g['jan1_mean']:.1f} -> {g['main_mean']:.1f} Mg C/ha, max LAI "
   f"{gl['jan1_mean']:.1f} -> {gl['main_mean']:.1f}, from the start LAI and SIPNET main together." if g and gl else ""))
w("")
w("| Contrast | Subset | Variable | jan1 mean | main mean [p05, p95] |")
w("|---|---|---|---|---|")
for c in ("cover", "tillage_zero", "tillage_reduced", "organic_substitution", "mineral_N_zero", "mineral_N_one_half", "rice_one_dry",
          "rice_two_dry", "cover_vs_split_diagnostic"):
    for sub in (ALL, ELIG):
        if c.startswith(("rice", "cover_vs")) and sub == ELIG: continue
        for v in ("d_soil_only_MgC_ha", "d_soil_litter_MgC_ha", "n2o_kgN_ha_8y"):
            if (c, sub, v) in new: w(f"| {c} | {'all' if sub == ALL else 'V5.5 eligible'} | {v} | {cmp(c, sub, v)} |")
w("")
w("Cover per eligible site-year (treated site-members), Mg C/ha per site-year:")
w("")
w("| Group | Variable | jan1 | main [p05, p95] |")
w("|---|---|---|---|")
for g in ("main years only", "all eligible"):
    for v in ("d_soil_litter_MgC_ha", "d_soil_only_MgC_ha", "n2o_kgN_ha_8y"):
        o, n = pcy.get((g, v)), ncy.get((g, v))
        if o and n: w(f"| {g} | {v} | {float(o['per_site_year_mean']):+.3f} | {float(n['per_site_year_mean']):+.3f} "
                      f"[{float(n['p05']):+.3f}, {float(n['p95']):+.3f}] |")
w("")
w("Organic substitution end-stock ratio (geometric, #288 method):")
w("")
w("| Pool | Points | jan1 | main [p05, p95] | site-members jan1 / main |")
w("|---|---|---|---|---|")
for r in orr:
    w(f"| {r['pool']} | {r['points']} | {float(r['jan1_geometric']):.3f} | {float(r['main_geometric']):.3f} "
      f"[{float(r['main_geometric_p05']):.3f}, {float(r['main_geometric_p95']):.3f}] | {r['jan1_site_members']} / {r['main_site_members']} |")
w("")
w("N2O emission factors (mean of member means, kg N2O-N per kg N):")
w("")
w("| Quantity | jan1 | main | site-members jan1 / main |")
w("|---|---|---|---|")
for k in ("ef_level_1.0x", "ef_above_zeroN_1.0x", "ef_slope_mineral", "dEF_dN_per_kgN_ha_y"):
    if k in pef and k in nef:
        fmt = (lambda x: f"{float(x):.2e}") if k.startswith("dEF") else (lambda x: f"{float(x):.4f}")
        w(f"| {k} | {fmt(pef[k]['mean_of_member_means'])} | {fmt(nef[k]['mean_of_member_means'])} | {pef[k]['site_members']} / {nef[k]['site_members']} |")
w("")
w("Arm levels, cover_none arm (per member site mean, then mean over members):")
w("")
w("| Group | Variable | jan1 | main | change |")
w("|---|---|---|---|---|")
for g, _ in GROUPS[:7]:
    for v in ("gpp_MgC_ha", "npp_MgC_ha", "harvC_MgC_ha", "max_lai", "soil_only_end_MgC_ha", "d_soil_only_MgC_ha", "n2o_kgN_ha"):
        r = AL.get(("cover_none", g, v))
        if r: w(f"| {g} | {r['label']} | {r['jan1_mean']:.2f} | {r['main_mean']:.2f} | {r['change']:+.2f} |")
w("")
w("Alfalfa sites, cover_none arm, mean over members (`main_compare_alfalfa.csv` also has baseline):")
w("")
w("| Site | GPP 8 y jan1 / main, Mg C/ha | NPP 8 y | Harvested C 8 y | Max LAI | Harvests | Soil only change | N2O 8 y, kg N/ha |")
w("|---|---|---|---|---|---|---|---|")
for r in alf:
    if r["arm"] != "cover_none": continue
    g = lambda v, nd=2: f"{r['jan1_' + v]:.{nd}f} / {r['main_' + v]:.{nd}f}" if "" not in (r["jan1_" + v], r["main_" + v]) else "n/a"
    w(f"| {r['site_id']} | {g('gpp_MgC_ha')} | {g('npp_MgC_ha')} | {g('harvC_MgC_ha')} | {g('max_lai')} | {g('n_harv', 1)} | "
      f"{g('d_soil_only_MgC_ha')} | {g('n2o_kgN_ha', 1)} |")
w("")
cnt = collections.Counter((r["pass_"], "not finished" if r["years_ok"] < 8 else "non finite") for r in un)
w(f"Unusable runs (`main_unusable_runs.csv`): jan1 {cnt[('jan1', 'not finished')]} not finished, {cnt[('jan1', 'non finite')]} non finite; "
  f"main {cnt[('main', 'not finished')]} not finished, {cnt[('main', 'non finite')]} non finite.")
w("")
w("Sites whose contrast changed most: `main_sites_changed_most.csv`; full tables: `main_compare_contrasts.csv`, "
  "`main_compare_arm_levels.csv`, `main_compare_organic_ratio.csv`.")
(A / "main_compare.md").write_text("\n".join(L) + "\n")
print("wrote main_compare.md", len(L), "lines;", len(cc), "contrast rows;", len(al), "arm level rows;", len(un), "unusable runs")
