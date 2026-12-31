"""Contrast tables, member intervals, N2O emission factors and figures for the SIPNET main rerun (2026-12-24,
fullrun_main_20261224). Copy of analyze_jan1.py, run the same way on the main pass (new) and on the jan1 pass re-extracted
with extract_main.R (prev), so the comparison is like with like. Changes from analyze_jan1.py: a member with no finite
organic ratio is skipped instead of failing; runs that did not finish (years_ok < 8) are counted and left out like NaN runs.

Pools: soil only (TotSoilCarb - litter_carbon_content), litter, soil plus litter (TotSoilCarb); dsoc_MgC_ha,
soc_end_MgC_ha and soc_end_ratio_trt_over_ctrl are soil plus litter under their old names (read by calibration
reports/R/build_practice_v55.R, organization#288). N2O: ef_slope_mineral is the least-squares slope of N2O-N on mineral N
(an EF, kg/kg); dEF_dN_per_kgN_ha_y is the slope of the fertilizer-induced EF on the annual mineral N rate.

usage: python3 -I analyze_main.py <fullrun_dir> <new|prev>
  new:  reads analysis/arm_totals_full.csv + arm_totals_batch2.csv and analysis/events_identical.csv, writes analysis/*.
  prev: reads analysis/prev_arm_totals_all.csv (the jan1 pass extracted with extract_main.R) and
        analysis/prev_events_identical.csv, writes analysis/prev_*; no figures.
Both read runs/fallbacks*.csv, ens_*/cover_eligibility.csv and data/site_year_class_v55.csv (the #288 V5.5 recount).
"""
import csv, sys, math, pathlib, collections, statistics as st
import numpy as np

D = pathlib.Path(sys.argv[1]); MODE = sys.argv[2]; A = D / "analysis"; YEARS = 8
assert MODE in ("new", "prev")
PFX = "" if MODE == "new" else "prev_"
IN = ["arm_totals_full.csv", "arm_totals_batch2.csv"] if MODE == "new" else ["prev_arm_totals_all.csv"]
tot = {}
for f in IN:
    for r in csv.DictReader(open(A / f)):
        tot[(r["arm"], r["member"], r["site_id"])] = r
members = sorted({m for _, m, _ in tot}); sites = sorted({s for a, _, s in tot if a == "baseline"}, key=int)
rice_sites = sorted({s for a, _, s in tot if a == "rice_irrigated_reference"}, key=int)
fb = {}
for f in ("fallbacks.csv", "fallbacks_batch2.csv"):
    p = D / "runs" / f
    if p.exists():
        for r in csv.DictReader(open(p)): fb[(r["arm"], r["member"], r["site_id"])] = r["used"]
elig = collections.defaultdict(collections.Counter)
for m in members:
    for r in csv.DictReader(open(D / f"ens_{m}" / "cover_eligibility.csv")):
        elig[(m, r["site_id"])][r["cover_class"]] += 1
num = lambda r, k: float(r[k]) if r.get(k) not in (None, "", "NA") else float("nan")

# V5.5 eligibility as in build_practice_v55.R: cover and tillage where a crop year is annual or rice (59 sites);
# organic substitution also needs V5.5 mineral N in such a year, which three of those sites never have (56 sites).
sy = list(csv.DictReader(open(D / "data" / "site_year_class_v55.csv")))
annual_sites = sorted({r["parcel_id"] for r in sy if r["group"] in ("annual", "rice")}, key=int)
NO_MINERAL_N = {"589581", "285241", "597240"}
organic_sites = [s for s in annual_sites if s not in NO_MINERAL_N]
assert len(annual_sites) == 59 and len(organic_sites) == 56 and set(annual_sites) <= set(sites), (len(annual_sites), len(organic_sites))

# site-members whose treatment events and cycles equal the control's (tools/events_identical.py) count as untreated
ident = {(r["treatment"], r["control"], r["member"], r["site_id"]): int(r["identical"])
         for r in csv.DictReader(open(A / f"{PFX}events_identical.csv"))}
CONTRASTS = [  # name, treatment, control, sites, V5.5 eligible sites
    ("cover", "cover_annual", "cover_none", sites, annual_sites),
    ("cover_vs_split_diagnostic", "cover_annual", "cover_none_split", sites, annual_sites),
    ("tillage_zero", "tillage_zero", "tillage_reference", sites, annual_sites),
    ("tillage_reduced", "tillage_reduced", "tillage_reference", sites, annual_sites),
    ("organic_substitution", "organic_substitution", "fertilizer_reference", sites, organic_sites),
    ("mineral_N_zero", "mineral_N_zero", "fertilizer_reference", sites, organic_sites),
    ("mineral_N_half", "mineral_N_half", "fertilizer_reference", sites, organic_sites),
    ("mineral_N_one_half", "mineral_N_one_half", "fertilizer_reference", sites, organic_sites),
    ("rice_one_dry", "rice_one_dry", "rice_irrigated_reference", rice_sites, rice_sites),
    ("rice_two_dry", "rice_two_dry", "rice_irrigated_reference", rice_sites, rice_sites),
    ("baseline_vs_cover_none", "baseline", "cover_none", sites, sites),
    ("baseline_vs_tillage_reference", "baseline", "tillage_reference", sites, sites),
    ("baseline_vs_fertilizer_reference", "baseline", "fertilizer_reference", sites, sites),
]
POOLS = ["soil_only", "litter", "soil_litter"]
FLUX = ["n2o_kgN_ha", "ch4_kgC_ha", "npp_MgC_ha", "harvC_MgC_ha"]
# differences, treatment minus control: change over 2016-2023 and end stock per pool, flux totals and annual means,
# and the soil plus litter columns under their old names
DIFF = ([f"d_{p}_MgC_ha" for p in POOLS] + [f"end_{p}_MgC_ha" for p in POOLS] + [f"{v}_8y" for v in FLUX] +
        [f"{v}_per_y" for v in FLUX] + ["dsoc_MgC_ha", "soc_end_MgC_ha"])
RATIOS = ["end_ratio_soil_only", "end_ratio_soil_litter", "soc_end_ratio_trt_over_ctrl"]


def diffs(t, c):
    out = {}
    for p in POOLS:
        out[f"d_{p}_MgC_ha"] = num(t, f"d_{p}_MgC_ha") - num(c, f"d_{p}_MgC_ha")
        out[f"end_{p}_MgC_ha"] = num(t, f"{p}_end_MgC_ha") - num(c, f"{p}_end_MgC_ha")
    for v in FLUX:
        d = num(t, v) - num(c, v); out[f"{v}_8y"] = d; out[f"{v}_per_y"] = d / YEARS
    out["dsoc_MgC_ha"] = num(t, "dsoc_MgC_ha") - num(c, "dsoc_MgC_ha")
    out["soc_end_MgC_ha"] = num(t, "soc_end_MgC_ha") - num(c, "soc_end_MgC_ha")
    return out


rows = []
for name, t, c, ss, el in CONTRASTS:
    els = set(el)
    for m in members:
        for s in ss:
            a, b = tot[(t, m, s)], tot[(c, m, s)]
            r = dict(contrast=name, member=m, site_id=s, **{k: round(v, 6) for k, v in diffs(a, b).items()})
            for p in POOLS:  # end stocks kept apart from the differences
                r[f"ctrl_end_{p}_MgC_ha"] = round(num(b, f"{p}_end_MgC_ha"), 4)
                r[f"trt_end_{p}_MgC_ha"] = round(num(a, f"{p}_end_MgC_ha"), 4)
            r["end_ratio_soil_only"] = round(num(a, "soil_only_end_MgC_ha") / num(b, "soil_only_end_MgC_ha"), 6)
            r["end_ratio_soil_litter"] = round(num(a, "soil_litter_end_MgC_ha") / num(b, "soil_litter_end_MgC_ha"), 6)
            r["soc_end_ratio_trt_over_ctrl"] = round(num(a, "soc_end_MgC_ha") / num(b, "soc_end_MgC_ha"), 6)
            r["ctrl_soc_end_MgC_ha"] = r["ctrl_end_soil_litter_MgC_ha"]; r["trt_soc_end_MgC_ha"] = r["trt_end_soil_litter_MgC_ha"]
            e = elig[(m, s)]
            r.update(cover_main_years=e["main"], cover_sensitivity_years=e["sensitivity"],
                     no_treatment=int((t, m, s) in fb or ident.get((t, c, m, s), 0) == 1),
                     flag_ic_standing_biomass=int(num(b, "agb0_MgC_ha") > 1.0), v55_eligible=int(s in els))
            rows.append(r)
with open(A / f"{PFX}contrast_by_site_member_v2.csv", "w", newline="") as f:
    w = csv.DictWriter(f, list(rows[0])); w.writeheader(); w.writerows(rows)

q = lambda x, p: float(np.percentile(x, p))
SITE_VARS = DIFF + RATIOS
by = collections.defaultdict(list)
for r in rows: by[(r["contrast"], r["site_id"])].append(r)
site_rows = []
for (name, s), rs in by.items():
    r = dict(contrast=name, site_id=s, members=len(rs), members_treated=sum(1 - x["no_treatment"] for x in rs),
             cover_eligible_site_years=sum(x["cover_main_years"] + x["cover_sensitivity_years"] for x in rs),
             members_flag_ic_standing_biomass=sum(x["flag_ic_standing_biomass"] for x in rs), v55_eligible=rs[0]["v55_eligible"])
    for v in SITE_VARS:
        x = [y[v] for y in rs if y[v] != "" and math.isfinite(y[v])]
        if not x: r[f"{v}_mean"] = r[f"{v}_p05"] = r[f"{v}_p95"] = ""; continue
        r[f"{v}_mean"] = round(st.mean(x), 6); r[f"{v}_p05"] = round(q(x, 5), 6); r[f"{v}_p95"] = round(q(x, 95), 6)
    site_rows.append(r)
with open(A / f"{PFX}contrast_by_site_v2.csv", "w", newline="") as f:
    w = csv.DictWriter(f, list(site_rows[0])); w.writeheader(); w.writerows(site_rows)

# overall: per member, unweighted mean over the contrast's sites, then mean and 5-95% across the 20 members
SUBSETS = (("all sites, zero where untreated", lambda r: True),
           ("treated site-members only", lambda r: not r["no_treatment"]),
           ("treated, no IC standing biomass flag", lambda r: not r["no_treatment"] and not r["flag_ic_standing_biomass"]),
           ("V5.5 eligible sites (#288 sets)", lambda r: r["v55_eligible"] == 1))
over = []
for name, *_ in CONTRASTS:
    rc = [r for r in rows if r["contrast"] == name]
    for subset, keep in SUBSETS:
        for v in SITE_VARS:
            per_m = []
            for m in members:
                x = [r[v] for r in rc if r["member"] == m and keep(r) and r[v] != "" and math.isfinite(r[v])]
                if x: per_m.append(st.mean(x))
            if not per_m: continue
            n = sum(1 for r in rc if keep(r) and r[v] != "" and math.isfinite(r[v]))
            over.append(dict(contrast=name, subset=subset, variable=v, site_members=n, mean=round(st.mean(per_m), 6),
                             p05=round(q(per_m, 5), 6), p95=round(q(per_m, 95), 6)))
with open(A / f"{PFX}contrast_overall_v2.csv", "w", newline="") as f:
    w = csv.DictWriter(f, list(over[0])); w.writeheader(); w.writerows(over)

# organic substitution end-stock ratio (treatment / control end stock) per pool, all points and the 56 eligible
org = []
for pool, col in (("soil only", "end_ratio_soil_only"), ("soil plus litter", "end_ratio_soil_litter")):
    for label, S in (("all 100 points", set(sites)), ("56 eligible points", set(organic_sites))):
        x = [r for r in rows if r["contrast"] == "organic_substitution" and r["site_id"] in S and math.isfinite(r[col])]
        has = [m for m in members if any(r["member"] == m for r in x)]
        logm = [st.mean([math.log(r[col]) for r in x if r["member"] == m]) for m in has]
        arim = [st.mean([r[col] for r in x if r["member"] == m]) for m in has]
        org.append(dict(pool=pool, points=label, site_members=len(x),
                        geometric_mean=round(math.exp(st.mean(logm)), 4), geometric_p05=round(math.exp(q(logm, 5)), 4),
                        geometric_p95=round(math.exp(q(logm, 95)), 4), arithmetic_mean=round(st.mean(arim), 4),
                        arithmetic_p05=round(q(arim, 5), 4), arithmetic_p95=round(q(arim, 95), 4),
                        site_member_median=round(st.median([r[col] for r in x]), 4)))
with open(A / f"{PFX}organic_end_ratio.csv", "w", newline="") as f:
    w = csv.DictWriter(f, list(org[0])); w.writeheader(); w.writerows(org)

# cover per eligible site-year, main-only site-members vs those with sensitivity years
cy = []
for label, keep in (("main years only", lambda r: r["cover_main_years"] > 0 and r["cover_sensitivity_years"] == 0),
                    ("includes sensitivity years", lambda r: r["cover_sensitivity_years"] > 0),
                    ("all eligible", lambda r: r["cover_main_years"] + r["cover_sensitivity_years"] > 0)):
    for v in DIFF:
        per_m = []; yrs = 0; n = 0
        for m in members:
            x = [r for r in rows if r["contrast"] == "cover" and r["member"] == m and not r["no_treatment"] and keep(r)
                 and r[v] != "" and math.isfinite(r[v])]
            y = sum(r["cover_main_years"] + r["cover_sensitivity_years"] for r in x)
            if y: per_m.append(sum(r[v] for r in x) / y); yrs += y; n += len(x)
        if per_m:
            cy.append(dict(group=label, variable=v, site_members=n, eligible_site_years=yrs, per_site_year_mean=round(st.mean(per_m), 6),
                           p05=round(q(per_m, 5), 6), p95=round(q(per_m, 95), 6)))
with open(A / f"{PFX}cover_per_site_year_v2.csv", "w", newline="") as f:
    w = csv.DictWriter(f, list(cy[0])); w.writeheader(); w.writerows(cy)

# N2O from the mineral N arms (0, 0.5, 1, 1.5 x reference mineral N; organic inputs unchanged)
LEVELS = [("mineral_N_zero", 0.0), ("mineral_N_half", 0.5), ("fertilizer_reference", 1.0), ("mineral_N_one_half", 1.5)]
ef = []; ef_skipped = []  # site-members with a run that did not finish in one of the four mineral N levels
for m in members:
    for s in sites:
        rr = {a: tot[(a, m, s)] for a, _ in LEVELS}
        minN = [num(rr[a], "fert_minN_kgN_ha") for a, _ in LEVELS]
        totN = [num(rr[a], "fert_minN_kgN_ha") + num(rr[a], "fert_orgN_kgN_ha") for a, _ in LEVELS]
        n2o = [num(rr[a], "n2o_kgN_ha") for a, _ in LEVELS]
        if not all(math.isfinite(v) for v in minN + totN + n2o):
            ef_skipped.append((m, s)); continue
        r = dict(member=m, site_id=s, ref_minN_kgN_ha_8y=round(minN[2], 4), ref_orgN_kgN_ha_8y=round(totN[2] - minN[2], 4))
        for (a, lv), mn, tn, y in zip(LEVELS, minN, totN, n2o):
            r[f"n2o_{lv}x_kgN_ha_8y"] = round(y, 5)
            r[f"ef_level_{lv}x"] = round(y / tn, 6) if tn > 0 else ""          # N2O-N per kg N added (all N), incl. background
            if lv > 0:
                r[f"ef_above_zeroN_{lv}x"] = round((y - n2o[0]) / (mn - minN[0]), 6) if mn > minN[0] else ""
        if minN[2] > 0:
            slope = float(np.polyfit(minN, n2o, 1)[0])  # N2O-N per kg mineral N applied (an EF, kg/kg), not dEF/dN
            r["ef_slope_mineral"] = round(slope, 6); r["ef_marginal_kgN2ON_per_kgN"] = round(slope, 6)
            if minN[0] == 0:
                rate = np.array(minN[1:]) / YEARS                                    # kg N/ha/y at 0.5, 1, 1.5 x
                fie = (np.array(n2o[1:]) - n2o[0]) / np.array(minN[1:])           # fertilizer-induced EF, fraction
                r["dEF_dN_per_kgN_ha_y"] = round(float(np.polyfit(rate, fie, 1)[0]), 9)
            else:
                r["dEF_dN_per_kgN_ha_y"] = ""
        else:
            r["ef_slope_mineral"] = r["ef_marginal_kgN2ON_per_kgN"] = r["dEF_dN_per_kgN_ha_y"] = ""
        ef.append(r)
with open(A / f"{PFX}n2o_ef_by_site_member.csv", "w", newline="") as f:
    w = csv.DictWriter(f, list(ef[0])); w.writeheader(); w.writerows(ef)
efs = []
keys = ["ef_level_0.0x", "ef_level_0.5x", "ef_level_1.0x", "ef_level_1.5x", "ef_above_zeroN_0.5x", "ef_above_zeroN_1.0x",
        "ef_above_zeroN_1.5x", "ef_slope_mineral", "ef_marginal_kgN2ON_per_kgN", "dEF_dN_per_kgN_ha_y"]
for k in keys:
    per_m = []; n = 0
    for m in members:
        x = [r[k] for r in ef if r["member"] == m and r[k] != ""]
        if x: per_m.append(st.mean(x)); n += len(x)
    allx = [r[k] for r in ef if r[k] != ""]
    if per_m:
        efs.append(dict(quantity=k, site_members=n, mean_of_member_means=round(st.mean(per_m), 9), p05=round(q(per_m, 5), 9),
                        p95=round(q(per_m, 95), 9), site_member_median=round(st.median(allx), 9)))
with open(A / f"{PFX}n2o_ef_summary.csv", "w", newline="") as f:
    w = csv.DictWriter(f, list(efs[0])); w.writeheader(); w.writerows(efs)

if MODE == "new":
    import matplotlib; matplotlib.use("Agg"); import matplotlib.pyplot as plt

    def site_fig(name, path, title, vars_=("d_soil_litter_MgC_ha", "n2o_kgN_ha_8y", "harvC_MgC_ha_8y")):
        # sites where every member is excluded (aborted runs and their pairs) have no values and are left out of the figure
        ok = lambda r: all(isinstance(r[f"{v}_{s}"], (int, float)) for v in vars_ for s in ("mean", "p05", "p95"))
        rs = sorted([r for r in site_rows if r["contrast"] == name and r["members_treated"] > 0 and ok(r)], key=lambda r: r[f"{vars_[0]}_mean"])
        if not rs: return
        fig, axes = plt.subplots(1, len(vars_), figsize=(4.2 * len(vars_), 0.16 * len(rs) + 1.6), sharey=True)
        y = np.arange(len(rs))
        for ax, v in zip(axes, vars_):
            mean = np.array([r[f"{v}_mean"] for r in rs]); lo = np.array([r[f"{v}_p05"] for r in rs]); hi = np.array([r[f"{v}_p95"] for r in rs])
            flag = np.array([r["members_flag_ic_standing_biomass"] > 0 for r in rs])
            ax.hlines(y, lo, hi, color="#9aa5b1", lw=1)
            ax.plot(mean[~flag], y[~flag], "o", color="#1f5f8b", ms=3.5, label="site mean over members")
            ax.plot(mean[flag], y[flag], "o", color="#c0392b", ms=3.5, label="IC standing biomass > 1 Mg C/ha in a member")
            ax.axvline(1 if "ratio" in v else 0, color="#444", lw=0.8); ax.set_xlabel(v.replace("_", " ")); ax.grid(axis="x", alpha=0.3)
        axes[0].set_yticks(y); axes[0].set_yticklabels([r["site_id"] for r in rs], fontsize=6)
        axes[0].legend(fontsize=7, loc="lower right")
        fig.suptitle(title + "; bars: 5-95% across members", fontsize=10); fig.tight_layout(); fig.savefig(A / path, dpi=150); plt.close(fig)

    site_fig("cover", "fig_cover_sites_v2.png", "Cover crop minus no cover, 2016-2023 (soil + litter)")
    site_fig("tillage_zero", "fig_tillage_sites_v2.png", "No-till minus conventional tillage, 2016-2023 (soil + litter)")
    site_fig("organic_substitution", "fig_organic_sites_v2.png", "Organic substitution minus fertilizer reference, 2016-2023",
             ("d_soil_only_MgC_ha", "end_ratio_soil_only", "n2o_kgN_ha_8y"))
    site_fig("rice_one_dry", "fig_rice_sites_v2.png", "Rice one drying period minus V5.5-water reference, 2016-2023",
             ("d_soil_litter_MgC_ha", "n2o_kgN_ha_8y", "ch4_kgC_ha_8y"))
    fig, ax = plt.subplots(figsize=(5.5, 4))
    for m in members:
        x = [r for r in ef if r["member"] == m and r["ef_slope_mineral"] != ""]
        if not x: continue
        ax.plot([0, 0.5, 1.0, 1.5], [st.mean(r[f"n2o_{l}x_kgN_ha_8y"] for r in x) for l in (0.0, 0.5, 1.0, 1.5)], color="#1f5f8b", alpha=0.35, lw=1)
    ax.set_xlabel("mineral N, multiple of reference"); ax.set_ylabel("N2O, kg N/ha over 2016-2023 (site mean)")
    ax.set_title("N2O against mineral N rate; one line per member", fontsize=10); ax.grid(alpha=0.3)
    fig.tight_layout(); fig.savefig(A / "fig_n2o_mineral_N_v2.png", dpi=150); plt.close(fig)
print(MODE, "rows", len(rows), "site rows", len(site_rows), "overall", len(over), "ef rows", len(ef), "ef skipped", ef_skipped)
for o in org: print("organic end ratio", o["pool"], o["points"], "geometric", o["geometric_mean"], "arithmetic", o["arithmetic_mean"])
