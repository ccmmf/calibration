"""Write analysis/contrast_summary.md for the SIPNET main rerun of the practice contrast full pass (2026-12-24,
fullrun_main_20261224; copy of write_summary_jan1.py). Every number in the tables is read from analysis/*.csv, runs/*.csv or
data/*.csv; nothing is typed in by hand except the fixed run facts.
Pools: soil only = TotSoilCarb - litter_carbon_content; litter; soil plus litter = TotSoilCarb (model2netcdf.SIPNET, env 1.18
and PEcAn develop alike, writes TotSoilCarb as soil + litter).
usage: python3 -I write_summary_main.py <fullrun_dir>
"""
import csv, sys, pathlib, collections, statistics as st

D = pathlib.Path(sys.argv[1]); A = D / "analysis"
rd = lambda f: list(csv.DictReader(open(A / f)))
over = rd("contrast_overall_v2.csv"); cy = rd("cover_per_site_year_v2.csv"); efs = rd("n2o_ef_summary.csv")
efm = rd("n2o_ef_by_site_member.csv"); eli = rd("eligibility_member001_before_after.csv"); org = rd("organic_end_ratio.csv")
jc = list(csv.DictReader(open(D / "runs" / "jan1_changes.csv"))); icc = list(csv.DictReader(open(D / "data" / "ic_check_jan1.csv")))
scan = list(csv.DictReader(open(D / "data" / "pft_mapping_scan.csv")))
chk = rd("run_checks_main.csv") if (A / "run_checks_main.csv").exists() else []
rice = rd("rice_water_member001.csv"); ident = rd("events_identical.csv")
O = {(r["contrast"], r["subset"], r["variable"]): r for r in over}


def cell(c, sub, v, nd=2):
    r = O.get((c, sub, v))
    if not r: return "n/a"
    f = (lambda x: f"{float(x):.{nd}f}") if "ratio" in v else (lambda x: f"{float(x):+.{nd}f}")
    return f"{f(r['mean'])} [{f(r['p05'])}, {f(r['p95'])}]"


def n(c, sub, v="d_soil_litter_MgC_ha"):
    r = O.get((c, sub, v)); return r["site_members"] if r else "0"


ALL, TRT, NOIC, ELIG = ("all sites, zero where untreated", "treated site-members only", "treated, no IC standing biomass flag",
                        "V5.5 eligible sites (#288 sets)")
CON = [("cover", "cover crop (cover_annual) minus no cover (cover_none)", "100 sites"),
       ("tillage_zero", "no till minus conventional tillage (tillage_reference)", "100 sites"),
       ("tillage_reduced", "reduced till minus conventional tillage (tillage_reference)", "100 sites"),
       ("organic_substitution", "organic substitution minus fertilizer reference", "100 sites"),
       ("mineral_N_zero", "mineral N x0 minus fertilizer reference (x1)", "100 sites"),
       ("mineral_N_half", "mineral N x0.5 minus fertilizer reference", "100 sites"),
       ("mineral_N_one_half", "mineral N x1.5 minus fertilizer reference", "100 sites"),
       ("rice_one_dry", "rice, one drying period minus rice reference (V5.5 water as soil irrigation)", "8 rice sites"),
       ("rice_two_dry", "rice, two drying periods minus rice reference", "8 rice sites"),
       ("cover_vs_split_diagnostic", "diagnostic: cover_annual minus cover_none_split", "100 sites"),
       ("baseline_vs_cover_none", "diagnostic: comparison baseline minus cover_none", "100 sites"),
       ("baseline_vs_tillage_reference", "diagnostic: comparison baseline minus tillage_reference", "100 sites"),
       ("baseline_vs_fertilizer_reference", "diagnostic: comparison baseline minus fertilizer_reference", "100 sites")]
BAREP = {"alfalfa", "broccoli", "corn", "cover_crop", "lettuce", "rice", "row", "soil", "soil_flooded", "spinach", "sudangrass", "tomato", "wheat"}
cls = lambda p: "bare" if p in BAREP else "standing"
tree = [r for r in scan if r["category"] == "site_info annual, V5.5 tree/vine"]
storN = sorted({r["top_plantStorageNInit"] for r in chk if r.get("top_plantStorageNInit")}, key=float)

L = []
w = L.append
w("# Practice contrast full pass on SIPNET main with the PEcAn develop writer: 100 sites x 20 members, 2016 to 2023")
w("")
w("Run folder `/projectnb/dietzelab/ccmmf/usr/adey2/tmp/contrasts_v55/fullrun_main_20261224/`: the jan1 pass "
  "(`fullrun_jan1_20261222`) rerun on SIPNET main 41b008e1 with the PEcAn develop PEcAn.SIPNET (6dcf0f47) as an overlay on env "
  "1.18; pins in `RUN_RECORD.md`, changes in section 4. The comparison with the jan1 pass mixes three changes, SIPNET main, soil "
  "N read from the IC instead of 135, and merged same pft segments (section 9). Fifteen arms, each 100 design points x 20 members (rice arms: the 8 rice sites), all set up from "
  "one 20-row design (`design/input_design.csv`) so every treatment and its control share weather, initial conditions and "
  "parameter draws, and differ only in their events. The design's IC column points each member at its own path, which for "
  "every site is the IC file built for its first-crop PFT from the same replicate draw used before. Each value is a treatment "
  "minus control difference for the same site and member.")
w("")
w("How to read the numbers: for each member, take the unweighted mean over sites; the table gives the mean of those 20 "
  "member values and their 5th to 95th percentile `[p05, p95]`. Carbon pools, in Mg C/ha: **soil only** = TotSoilCarb minus "
  "litter_carbon_content; **litter** = litter_carbon_content; **soil + litter** = TotSoilCarb (model2netcdf.SIPNET "
  "writes TotSoilCarb as soil plus litter). A change is last output step minus first. Fluxes are 2016 to "
  "2023 totals (8 years); divide by 8 for an annual mean (`*_per_y` columns in the CSV). End stocks and their ratios are "
  "separate columns. The CSV columns `dsoc_MgC_ha`, `soc_end_MgC_ha` and `soc_end_ratio_trt_over_ctrl` are soil + litter "
  "under their old names, kept for `build_practice_v55.R` (#288).")
w("")
w("A site-member counts as untreated when its treatment events and crop cycle files are byte-identical to the control's "
  "(`analysis/events_identical.csv`). `all sites` keeps those as zero; `treated` drops them. `V5.5 eligible` uses the #288 "
  "site sets: 59 sites with an annual or rice crop year for cover and tillage, 56 of those with V5.5 mineral N for the "
  "organic and mineral N arms, the 8 rice sites for rice.")
w("")
w("## Caveats")
w("")
for c in [
    "Parameters are the current draws: v1.6 priors for the changed crop PFTs, taken from `-v55-d-shared`. Nothing is calibrated.",
    "Soil N now starts from the IC files (median soil C:N about 10); the jan1 pass started every run at 135 g N/m2 (section 4).",
    "Three changes land at once (SIPNET main, soil N from the IC, merged same pft segments), so differences from the jan1 pass "
    "cannot be split between them. cover_none_split no longer tests restarts: the develop writer merges its same pft segments.",
    ("Storage N: the top-level sipnet.param of the checked runs has plantStorageNInit " + ", ".join(storN) +
     " (section 7); later segment param files carry their own values, listed there." if storN else
     "Storage N: run checks not available (section 7)."),
    "Weather is ERA5, not the 3 km product. Growth respiration is off.",
    "All means are unweighted over the 100 design points; design_points.csv and site_info.csv carry no area weights.",
    "The first segment runs on the PFT of each member's first V5.5 crop, with initial vegetation for that PFT (the jan1 fix). "
    "The crop cycle files still miss some later perennial crop changes that have no planting event (e.g. 107465 runs D12 "
    "orchard years as grass); that is not fixed here.",
    "Alfalfa starts bare: its v1.6 PFT is in the 02_ic_build.R force_zero_agb class (leafGrowth 0), so rebuilding IC with that "
    "script gives it zero vegetation even though alfalfa is perennial. Where the raw V5.5 events cut alfalfa before any 2016 "
    "planting (baseline arm only), a Jan 1 planting with the member's own comparison_baseline P1 planting amounts stands in for "
    "the established stand, which is therefore far smaller than a real one. Treating alfalfa as standing would need the "
    "force_zero rule changed; not done here.",
    "Crops barely grow in many members (row PFT Amax prior about 7), so practice effects that work through crop growth are damped.",
    "Site 299613 is excluded in every non baseline arm: their crop cycle files put D** and P1 on the same day (2019-07-20), "
    "the develop writer makes a zero length segment from it and stops in subset_met_lines, so member 1 is only part segmented "
    "and members 2 to 20 keep unsegmented single run configs. None of them was run (`checks/<arm>/not_configured.txt`). The "
    "baseline arm has P1 on 2020-03-28 and ran. 299613 is not an annual or rice site, so it only leaves the N2O ladder and the "
    "all sites rows; in the jan1 pass it was included.",
    "Each non rice arm ran in two jobs: 05_run_model.R stops after its first launcher batch of 1000 runs when any run in it "
    "fails (SIPNET main aborts on negative stocks), so `tools/run_rest_main.qsub` ran the rest with the launcher's own command "
    "(`logs/rest_<arm>.log`). The runs are the same either way.",
    "Cover crops use the cover_crop PFT. The cover arm runs SIPNET with a crop change at each cover planting and termination; "
    "cover_none_split now has the same segments as cover_none (merged), so it cannot show a restart effect; see the restart test in section 4.",
]: w(f"- {c}")
w("")
# ---- flags (read from the analysis tables; written before section 1)
_pr = list(csv.DictReader(open(D / "data" / "storageN_probe.csv")))
_sN = sorted(float(r["develop_soilOrgNInit"]) for r in _pr)
_cn = sorted(float(r["soilInit"]) / float(r["develop_soilOrgNInit"]) for r in _pr)
_cn0 = sorted(float(r["soilInit"]) / float(r["old_soilOrgNInit"]) for r in _pr)
_tot = {(r["arm"], r["member"], r["site_id"]): r for f in ("arm_totals_full.csv", "arm_totals_batch2.csv") for r in rd(f)}
_prev = {(r["arm"], r["member"], r["site_id"]): r for r in rd("prev_arm_totals_all.csv")}
_f = lambda r, k: float(r[k]) if r.get(k) not in (None, "", "NA", "nan") else float("nan")
def _n2o(t, arm):
    x = [_f(r, "n2o_kgN_ha") for (a, m, s), r in t.items() if a == arm]
    x = sorted(v for v in x if v == v)
    return st.median(x), st.mean(x), x[int(0.95 * (len(x) - 1))], len(x)
_pef = {r["quantity"]: r for r in rd("prev_n2o_ef_summary.csv")}; _nef = {r["quantity"]: r for r in rd("n2o_ef_summary.csv")}
_map = {(r["site_id"], f"{int(r['member']):03d}"): r["pft"] for r in csv.DictReader(open(D / "design" / "ic_member_map.csv"))}
_alf = sorted(_f(r, "max_lai") for (a, m, s), r in _tot.items() if a == "cover_none" and _map.get((s, m)) == "alfalfa" and _f(r, "max_lai") == _f(r, "max_lai"))
_alf0 = sorted(_f(r, "max_lai") for (a, m, s), r in _prev.items() if a == "cover_none" and _map.get((s, m)) == "alfalfa" and _f(r, "max_lai") == _f(r, "max_lai"))
_lai = [r for r in _pr if abs(float(r["develop_laiInit"]) - float(r["old_laiInit"])) > 1e-9]
_ex = rd("excluded_runs_main.csv") if (A / "excluded_runs_main.csv").exists() else []
w("## Flags")
w("")
a, b = _n2o(_prev, "fertilizer_reference"), _n2o(_tot, "fertilizer_reference")
w(f"- **N2O rises with soil N from the IC files.** soilOrgNInit is now the IC soil N, median {_sN[len(_sN) // 2]:.0f} g N/m2 "
  f"(range {_sN[0]:.0f} to {_sN[-1]:.0f}) against 135 in every jan1 run; soil C:N median {_cn0[len(_cn0) // 2]:.0f} -> "
  f"{_cn[len(_cn) // 2]:.0f}. Fertilizer reference N2O over 2016 to 2023, per site-member: median {a[0]:.0f} -> {b[0]:.0f}, "
  f"mean {a[1]:.0f} -> {b[1]:.0f}, 95th percentile {a[2]:.0f} -> {b[2]:.0f} kg N/ha. Emission factors (mean of member means): "
  + ", ".join(f"{k} {float(_pef[k]['mean_of_member_means']):.4g} -> {float(_nef[k]['mean_of_member_means']):.4g}"
              for k in ("ef_level_1.0x", "ef_above_zeroN_1.0x", "ef_slope_mineral", "dEF_dN_per_kgN_ha_y") if k in _pef and k in _nef) +
  ". The #288 N2O rows read these, so they now carry the IC soil N: check the soil N initialisation before using N2O from this pass.")
if _alf:
    w(f"- **Alfalfa max LAI.** With regrowth after harvest fixed in SIPNET main, alfalfa max LAI per site-member (cover_none arm) is "
      f"median {st.median(_alf):.1f}, max {_alf[-1]:.1f} (jan1: median {st.median(_alf0):.1f}, max {_alf0[-1]:.1f}); "
      f"{sum(v > 8 for v in _alf)} of {len(_alf)} exceed 8. The highest values come from a few parameter members (section 9) and are well above field alfalfa LAI, which points at the alfalfa PFT parameters.")
w(f"- **Develop writer side effects.** Grass starts with {st.median(float(r['develop_laiInit']) / float(r['old_laiInit']) for r in _lai):.2f} "
  f"times the jan1 laiInit ({len(_lai)} runs, {len({r['site_id'] for r in _lai})} sites; `prepare_pools` now takes SLA per kg C). "
  "At site 16073 (member 016, events with leafon/leafoff) leafOnDay, leafOffDay and gddLeafOn are set to 0, so only the events drive phenology.")
if _ex:
    cc = collections.Counter(r["cause"] for r in _ex)
    w(f"- **Excluded runs.** {len(_ex)} runs abort on one of SIPNET main's new checks or were not configured, and are dropped with "
      "their pairs (section 7b, `excluded_runs_main.csv`, `excluded_pairs_main.csv`): " + "; ".join(f"{k} {v}" for k, v in cc.most_common()) + ".")
    _nc = [r for r in _ex if r["cause"].startswith("not configured")]
    if _nc:
        w(f"- **Site 299613 excluded in every non baseline arm** ({len(_nc)} runs in {len({r['arm'] for r in _nc})} arms, "
          f"sites {', '.join(sorted({r['site_id'] for r in _nc}))}): the develop writer stops on a zero length segment there "
          "(caveats). In the jan1 pass these runs were included, so the all sites rows differ from jan1 by this site too.")
w("")
w("## 1. All comparisons")
w("")
w("Differences over 2016 to 2023, mean [p05, p95] across the 20 members.")
w("")
w("| Comparison | Subset | Site-members | Soil only change, Mg C/ha | Soil + litter change, Mg C/ha | N2O, kg N/ha (8 y) | "
  "CH4, kg C/ha (8 y) | NPP, Mg C/ha (8 y) | Harvested C, Mg C/ha (8 y) |")
w("|---|---|---|---|---|---|---|---|---|")
for c, desc, ss in CON:
    for lab, sub in (("all sites", ALL), ("treated", TRT), ("V5.5 eligible", ELIG)):
        if not O.get((c, sub, "d_soil_litter_MgC_ha")): continue
        if lab == "V5.5 eligible" and (c.startswith(("baseline", "cover_vs", "rice"))): continue
        w(f"| {c} | {lab} | {n(c, sub)} | {cell(c, sub, 'd_soil_only_MgC_ha')} | {cell(c, sub, 'd_soil_litter_MgC_ha')} | "
          f"{cell(c, sub, 'n2o_kgN_ha_8y')} | {cell(c, sub, 'ch4_kgC_ha_8y', 3)} | {cell(c, sub, 'npp_MgC_ha_8y')} | "
          f"{cell(c, sub, 'harvC_MgC_ha_8y')} |")
w("")
w("What each comparison is:")
w("")
for c, desc, ss in CON: w(f"- `{c}`: {desc}, {ss}.")
w("")
w("Litter change and the `treated, no IC standing biomass flag` subset (drops site-members whose control starts with more "
  "than 1 Mg C/ha of standing biomass) are in `contrast_overall_v2.csv`; for cover:")
w("")
w("| Subset | Site-members | Soil only change | Litter change | Soil + litter change | N2O (8 y) |")
w("|---|---|---|---|---|---|")
for lab, sub in (("all sites", ALL), ("treated", TRT), ("treated, no IC flag", NOIC), ("V5.5 eligible", ELIG)):
    w(f"| {lab} | {n('cover', sub)} | {cell('cover', sub, 'd_soil_only_MgC_ha')} | {cell('cover', sub, 'd_litter_MgC_ha')} | "
      f"{cell('cover', sub, 'd_soil_litter_MgC_ha')} | {cell('cover', sub, 'n2o_kgN_ha_8y')} |")
w("")
w("### End stocks and ratios")
w("")
w("End stock differences and end-stock response ratios (treatment / control, mean over members of each member's mean "
  "ratio), all sites.")
w("")
w("| Comparison | End soil only difference | End litter difference | End soil + litter difference | Soil only end ratio | "
  "Soil + litter end ratio |")
w("|---|---|---|---|---|---|")
for c, desc, ss in CON:
    if not O.get((c, ALL, "end_soil_only_MgC_ha")): continue
    w(f"| {c} | {cell(c, ALL, 'end_soil_only_MgC_ha')} | {cell(c, ALL, 'end_litter_MgC_ha')} | {cell(c, ALL, 'end_soil_litter_MgC_ha')} | "
      f"{cell(c, ALL, 'end_ratio_soil_only', 3)} | {cell(c, ALL, 'end_ratio_soil_litter', 3)} |")
w("")
w("### Organic substitution end-stock ratio")
w("")
w("Organic substitution end stock over fertilizer reference end stock. Geometric = exp of the mean over members of each "
  "member's mean log ratio (the #288 method); arithmetic = mean over members of each member's mean ratio; [p05, p95] across "
  "members.")
w("")
w("| Pool | Points | Site-members | Geometric | Arithmetic | Site-member median |")
w("|---|---|---|---|---|---|")
for r in org:
    w(f"| {r['pool']} | {r['points']} | {r['site_members']} | {float(r['geometric_mean']):.3f} [{float(r['geometric_p05']):.3f}, "
      f"{float(r['geometric_p95']):.3f}] | {float(r['arithmetic_mean']):.3f} [{float(r['arithmetic_p05']):.3f}, "
      f"{float(r['arithmetic_p95']):.3f}] | {float(r['site_member_median']):.3f} |")
w("")
w("## 2. Cover crop per eligible site-year")
w("")
w("Sum of the cover minus no cover differences over the treated site-members in each group, divided by their eligible cover "
  "years (main: fallow gap of 90 days or more; sensitivity: 60 to 89 days), per member; mean [p05, p95] across members.")
w("")
w("| Group | Site-members | Eligible site-years | Soil + litter, Mg C/ha per site-year | Soil only, Mg C/ha per site-year | "
  "N2O, kg N/ha per site-year | NPP, Mg C/ha per site-year | Harvested C, Mg C/ha per site-year |")
w("|---|---|---|---|---|---|---|---|")
CY = {(r["group"], r["variable"]): r for r in cy}
for g in ("main years only", "includes sensitivity years", "all eligible"):
    def cc(v):
        r = CY.get((g, v)); return "n/a" if not r else f"{float(r['per_site_year_mean']):+.3f} [{float(r['p05']):+.3f}, {float(r['p95']):+.3f}]"
    r0 = CY.get((g, "d_soil_litter_MgC_ha"))
    if r0: w(f"| {g} | {r0['site_members']} | {r0['eligible_site_years']} | {cc('d_soil_litter_MgC_ha')} | {cc('d_soil_only_MgC_ha')} | "
             f"{cc('n2o_kgN_ha_8y')} | {cc('npp_MgC_ha_8y')} | {cc('harvC_MgC_ha_8y')} |")
w("")
w("## 3. N2O from the mineral N arms")
w("")
refN = [float(r["ref_minN_kgN_ha_8y"]) for r in efm]
refO = [float(r["ref_orgN_kgN_ha_8y"]) for r in efm]
w(f"The four arms apply 0, 0.5, 1 and 1.5 x the reference mineral N with organic inputs unchanged. Reference mineral N over "
  f"2016 to 2023: median {st.median(refN):.0f} kg N/ha per site-member ({st.median(refN) / 8:.0f} per year), "
  f"{sum(x > 0 for x in refN)} of {len(refN)} site-members above zero; reference organic N median {st.median(refO):.0f} kg N/ha.")
w("")
w("All of these except the last are emission factors, kg N2O-N per kg N (multiply by 100 for %):")
w("")
w("- `ef_level_kx`: N2O-N over 8 years divided by all N added at that level (mineral plus organic). It includes background N2O, so it is not an IPCC-style factor.")
w("- `ef_above_zeroN_kx`: (N2O at level k minus N2O at zero mineral N) / (mineral N at k minus mineral N at zero); the IPCC-style fertilizer-induced factor.")
w("- `ef_slope_mineral` (= `ef_marginal_kgN2ON_per_kgN`): least-squares slope of N2O-N on mineral N across the four levels, "
  "per site-member with reference mineral N above zero. This is N2O-N per kg N applied (EF), the marginal factor; it is not a dEF/dN.")
w("- `dEF_dN_per_kgN_ha_y`: dEF/dN, computed separately as the least-squares slope of the fertilizer-induced EF "
  "(`ef_above_zeroN_kx`, as a fraction) on the annual mineral N rate (kg N/ha/y) across the 0.5, 1 and 1.5 x levels "
  "(Shcherbak et al. 2014); units fraction per kg N/ha/y.")
w("")
w("| Quantity | Site-members | Mean of member means, kg N2O-N per kg N | p05 | p95 | Site-member median | Mean as % |")
w("|---|---|---|---|---|---|---|")
for r in efs:
    if r["quantity"] in ("ef_marginal_kgN2ON_per_kgN", "dEF_dN_per_kgN_ha_y"): continue
    lab = r["quantity"] + (" (EF: N2O-N per kg N applied)" if r["quantity"] == "ef_slope_mineral" else "")
    w(f"| {lab} | {r['site_members']} | {float(r['mean_of_member_means']):.4f} | {float(r['p05']):.4f} | "
      f"{float(r['p95']):.4f} | {float(r['site_member_median']):.4f} | {100 * float(r['mean_of_member_means']):.2f}% |")
w("")
de = next((r for r in efs if r["quantity"] == "dEF_dN_per_kgN_ha_y"), None)
if de:
    w(f"dEF/dN (fraction per kg N/ha/y): mean of member means {float(de['mean_of_member_means']):.2e} "
      f"[{float(de['p05']):.2e}, {float(de['p95']):.2e}], site-member median {float(de['site_member_median']):.2e}, "
      f"{de['site_members']} site-members (as % per kg N/ha/y, multiply by 100).")
    w("")
w("Per site-member values: `n2o_ef_by_site_member.csv`; figure `fig_n2o_mineral_N_v2.png`.")
w("")
# notes computed from the batch 2 totals
t2 = {(r["arm"], r["member"], r["site_id"]): r for r in rd("arm_totals_batch2.csv")}
g2 = lambda r, k: float(r[k])
pairs = [(t2[k], t2[("fertilizer_reference", k[1], k[2])]) for k in t2 if k[0] == "organic_substitution"]
NEED = ("fert_orgC_kgC_ha", "fert_orgN_kgN_ha", "fert_minN_kgN_ha", "d_soil_only_MgC_ha", "d_soil_litter_MgC_ha",
        "soil_litter_start_MgC_ha", "n2o_kgN_ha")
ok = lambda r: all(r.get(k) not in (None, "", "NA") for k in NEED)
pairs = [(a, b) for a, b in pairs if ok(a) and ok(b)]
oc = [g2(a, "fert_orgC_kgC_ha") / 1000 for a, b in pairs]; on = [g2(a, "fert_orgN_kgN_ha") for a, b in pairs]
dso = [g2(a, "d_soil_only_MgC_ha") - g2(b, "d_soil_only_MgC_ha") for a, b in pairs]
dsl = [g2(a, "d_soil_litter_MgC_ha") - g2(b, "d_soil_litter_MgC_ha") for a, b in pairs]
s0d = [g2(a, "soil_litter_start_MgC_ha") - g2(b, "soil_litter_start_MgC_ha") for a, b in pairs]
pct = lambda x, p: sorted(x)[min(len(x) - 1, int(p * len(x)))]
n2r = [g2(r, "n2o_kgN_ha") for k, r in t2.items() if k[0] == "fertilizer_reference" and ok(r)]
sl = [float(r["ef_slope_mineral"]) for r in efm if r["ef_slope_mineral"] != ""]
w("### Notes on the batch 2 numbers")
w("")
w(f"- Organic substitution replaces the reference mineral N (median {st.median([g2(b, 'fert_minN_kgN_ha') for a, b in pairs]):.0f} kg N/ha over 8 y) "
  f"with organic inputs carrying a median {st.median(on):.0f} kg N/ha and {st.median(oc):.1f} Mg C/ha "
  f"(range {min(oc):.1f} to {max(oc):.1f}); its organic arm median mineral N is {st.median([g2(a, 'fert_minN_kgN_ha') for a, b in pairs]):.0f}. "
  f"The soil only C gain is a median {st.median([d / c for d, c in zip(dso, oc) if c > 0]):.2f} of the organic C added "
  f"(soil + litter {st.median([d / c for d, c in zip(dsl, oc) if c > 0]):.2f}).")
w(f"- {sum(abs(x) > 1e-6 for x in s0d)} of {len(s0d)} organic site-members start higher at the first output step "
  f"(soil + litter, mean {st.mean(s0d):+.2f}, max {max(s0d):+.2f} Mg C/ha), because an amendment falls on the first day; so the end-stock "
  "difference is larger than the change for that arm.")
w(f"- Reference N2O over 2016 to 2023 is heavily skewed: median {st.median(n2r):.0f}, mean {st.mean(n2r):.0f}, "
  f"95th percentile {pct(n2r, .95):.0f}, max {max(n2r):.0f} kg N/ha. The marginal EF (N2O-N per kg N applied, `ef_slope_mineral`) "
  f"per site-member: 10th {pct(sl, .1):.3f}, median {pct(sl, .5):.3f}, 90th {pct(sl, .9):.3f} kg N2O-N per kg N "
  f"(median {100 * pct(sl, .5):.1f}% of applied N); {sum(x > 0.01 for x in sl) / len(sl):.0%} are above 0.01 (the IPCC default "
  "direct factor). The mean is pulled up by a few sites; read the medians.")
w(f"- `ef_level_0.0x` divides by organic N alone where the reference has some, so it is not meaningful as a factor.")
w("")
w("## 4. What changed from the jan1 pass")
w("")
w("Inputs are the jan1 pass's: same `design/input_design.csv` and `samples.Rdata`, events and crop cycle files byte identical "
  "(`tools/verify_build.sh`), and IC files that are per member copies of the jan1 files with one variable added. What changed:")
w("")
pr = list(csv.DictReader(open(D / "data" / "storageN_probe.csv")))
icw = list(csv.DictReader(open(D / "data" / "ic_storageN_written.csv")))
sN = sorted(float(r["develop_soilOrgNInit"]) for r in pr)
cn = sorted(float(r["soilInit"]) / float(r["develop_soilOrgNInit"]) for r in pr)
cn0 = sorted(float(r["soilInit"]) / float(r["old_soilOrgNInit"]) for r in pr)
pos = collections.defaultdict(list)
for r in icw: pos[r["pft"]].append(float(r["plantStorageNInit"]))
lai = [r for r in pr if abs(float(r["develop_laiInit"]) - float(r["old_laiInit"])) > 1e-9]
aud = rd("param_audit.csv") if (A / "param_audit.csv").exists() else []
seg = collections.defaultdict(int)
for r in aud: seg[r["arm"]] += int(r["segments"] or 0)
rt = rd("restart_test.csv") if (A / "restart_test.csv").exists() else []
w(f"1. **SIPNET main** 41b008e1 (`builds_20261224/sipnet_main/sipnet`, `--version` 2.2.0-22-g41b008e1b2) instead of v2.2.0 "
  "(`sipnet_3ccc41c`). Main fixes alfalfa regrowth after harvest, makes balance and negative stock failures fatal, requires "
  "positive allocations and rejects events after the last climate date.")
w(f"2. **Soil N from the IC files.** The develop writer sets soilOrgNInit from `soil_organic_nitrogen_content`; env 1.18 ignored it "
  f"and every jan1 run started at 135 g N/m2. Now {sN[0]:.0f} to {sN[-1]:.0f} g N/m2, median {sN[len(sN) // 2]:.0f}; soil C:N "
  f"median {cn[len(cn) // 2]:.1f} (range {cn[0]:.1f} to {cn[-1]:.1f}) against {cn0[len(cn0) // 2]:.1f} in the jan1 pass.")
w("3. **Merged segments.** The develop segment writer joins consecutive segments with the same PFT, so runs restart only where "
  "the PFT changes" + (f" (baseline segment count: {seg.get('baseline', 0)} here; 4560 from the 1.18 writer on the same inputs)" if seg else "") +
  ". cover_none_split therefore collapses to cover_none and no longer tests restarts; `cover_vs_split_diagnostic` is kept "
  "only for continuity.")
if rt:
    x = [r for r in rt if r["complete"] == "TRUE" and int(r["segments_split"]) > int(r["segments_merged"])]
    if x:
        d = [float(r["d_soc_end_MgC_ha"]) for r in x]
        w(f"   Restart test (`restart_test.csv`, sites 14956 and 293793, 20 members): with the same pft segments kept split, end soil + "
          f"litter C differs from the merged run by {st.mean(d):+.3f} Mg C/ha on average (range {min(d):+.3f} to {max(d):+.3f}) "
          f"over {len(x)} site-members; {sum(r['identical_soc'] == 'TRUE' for r in x)} are identical.")
w(f"4. **Storage N held at the jan1 value** (decision of 2026-12-24). The develop writer takes plantStorageNInit from the IC file "
  "and the default param has 0, so standing plants would have started with none. Each member's IC copy carries the 1.18 "
  "writer's formula value from that member's own draws (leaf C for one flush x (1/leafCN - 1/woodCN)), checked against a 1.18 "
  "config probe of all 2000 baseline runs (max difference below 1e-13): " +
  ", ".join(f"{p} {sum(v > 0 for v in pos[p])}/{len(pos[p])} > 0 (median of those {st.median([v for v in pos[p] if v > 0]):.2f})" for p in ("almond", "grass", "woody_perennial")) +
  " g N/m2; bare starts 0. workflows#85 instead leaves plants on the template value (0 now, 5 intended); not reconciled here.")
w(f"5. **Smaller writer changes.** Grass starts with {st.median(float(r['develop_laiInit']) / float(r['old_laiInit']) for r in lai):.2f} times "
  f"the jan1 laiInit ({len(lai)} runs at {len({r['site_id'] for r in lai})} sites): `prepare_pools` now takes SLA per kg C from "
  "leafCSpWt. Where a member's events have leafon/leafoff, leafOnDay, leafOffDay and gddLeafOn are set to 0 so only the events "
  "drive phenology (20 baseline runs, site 16073). Every other segment 1 parameter is identical between the two writers "
  "(config probes of all 2000 baseline runs, `logs/param_diff_probes.log`).")
w("")
w("Because these land together, a change from the jan1 numbers is their sum (section 9).")
w("")
w("## 5. Cover crop eligibility, member 001, before and after requiring a recorded harvest")
w("")
w("| Version | Class | Site-years | Sites |")
w("|---|---|---|---|")
for r in eli: w(f"| {r['version']} | {r['cover_class']} | {r['site_years']} | {r['sites']} |")
w("")
w("## 6. Rice water per season, member 001")
w("")
cols = [("v5.5_as_monitored", "V5.5 as monitored"), ("comparison_baseline", "comparison baseline"),
        ("reference_v55_default", "reference (V5.5 water, soil)"), ("reference_fixed_rule", "old fixed rule"),
        ("one_dry_v55", "one drying period"), ("two_dry_v55", "two drying periods")]
w(f"{len(rice)} rice seasons at the 8 rice sites. Water from planting to harvest, mm.")
w("")
w("| Version | Mean | Median | Min | Max | Irrigation method (0 canopy, 1 soil) |")
w("|---|---|---|---|---|---|")
for k, lab in cols:
    x = [float(r[f"{k}_mm"]) for r in rice]
    meth = sorted({m.split(":")[0] for r in rice for m in r[f"{k}_methods"].split(";") if m})
    w(f"| {lab} | {st.mean(x):.0f} | {st.median(x):.0f} | {min(x):.0f} | {max(x):.0f} | {', '.join(meth)} |")
w("")
w("## 7. Run checks (member 1 run dirs kept after setup, `checks/<arm>/`)")
w("")
if chk:
    w("| Arm | Site | First segments (start..end, crop, PFT) | IC file | plantWoodInit | laiInit | plantStorageNInit (top) | "
      "plantStorageNInit (segments) | First events |")
    w("|---|---|---|---|---|---|---|---|---|")
    for r in chk:
        w(f"| {r['arm']} | {r['site_id']} | {r['first_segments']} | `{r['ic_file']}` | {r['top_plantWoodInit']} | {r['top_laiInit']} | "
          f"{r['top_plantStorageNInit']} | {r['segment_storageN']} | {r['first_events']} |")
else:
    w("Run checks not available.")
w("")
w("Previous pass check, unchanged here: in the cover arm the cover segments use cover_crop draws and the cash segments their "
  "crop's draws (site 293793, member 1).")
w("")
tot_all = [r for f in ("arm_totals_full.csv", "arm_totals_batch2.csv") for r in rd(f)]
nan_rows = sorted({(r["arm"], r["member"], r["site_id"]) for r in tot_all if r.get("soil_only_end_MgC_ha") in (None, "", "NA")})
unfinished = {(r["arm"], r["member"], r["site_id"]) for r in tot_all if int(float(r["years_ok"])) < 8}
nan_sm = collections.defaultdict(list)
for a, m, s in nan_rows: nan_sm[(m, s)].append(a)
w("## 7b. Runs with NaN soil and litter C or not finished (excluded)")
w("")
w(f"{len(nan_rows)} arm runs ({len(nan_sm)} site-members) have no finite end soil and litter C ({len(unfinished)} of them did not "
  "finish all 8 years) and are left out of every statistic above; a contrast drops a site-member only where either of its two "
  "arms is affected. All other runs are finite. `main_unusable_runs.csv` lists them for both passes.")
w("")
w("| Member | Site | Arms |")
w("|---|---|---|")
for (m, s), arms in sorted(nan_sm.items())[:60]:
    w(f"| {m} | {s} | {len(arms)}: {', '.join(sorted(arms))} |")
if len(nan_sm) > 60: w(f"| ... | {len(nan_sm) - 60} more site-members | in `excluded_runs_main.csv` |")
w("")
fnf = {(r["arm"], r["member"], r["site_id"]): r.get("first_nonfinite_soc", "") for r in tot_all}
exr = rd("excluded_runs_main.csv") if (A / "excluded_runs_main.csv").exists() else []
if exr:
    w("| Arm | Excluded runs | Causes |")
    w("|---|---|---|")
    for arm in sorted({r["arm"] for r in exr}):
        cc = collections.Counter(r["cause"] for r in exr if r["arm"] == arm)
        w(f"| {arm} | {sum(cc.values())} | " + "; ".join(f"{k} {v}" for k, v in cc.most_common()) + " |")
    w("")
    w("| Arm | Member | Site | Cause | Stock | Value | Date |")
    w("|---|---|---|---|---|---|---|")
    for r in exr[:60]:
        w(f"| {r['arm']} | {r['member']} | {r['site_id']} | {r['cause']} | {r['stock']} | {r['value']} | {r['date']} |")
    if len(exr) > 60: w(f"| ... | | | {len(exr) - 60} more in `excluded_runs_main.csv` | | | |")
    w("")
nf_rows = [k for k in nan_rows if k not in unfinished]
if nf_rows:
    w("First non finite soil C date per run: " + "; ".join(f"{a} {m} {s}: {fnf.get((a, m, s)) or 'no output'}" for a, m, s in nf_rows[:40]) +
      (" ..." if len(nf_rows) > 40 else "") + ".")
w("")
w("## 8. Treated and untreated site-members")
w("")
w("| Treatment | Control | Site-members | Events identical to control |")
w("|---|---|---|---|")
cnt = collections.Counter((r["treatment"], r["control"]) for r in ident)
same = collections.Counter((r["treatment"], r["control"]) for r in ident if r["identical"] == "1")
for k in cnt: w(f"| {k[0]} | {k[1]} | {cnt[k]} | {same[k]} |")
w("")
w("## Files")
w("")
w("- `arm_totals_full.csv` (9 batch 1 arms) and `arm_totals_batch2.csv` (6 fertilizer and tillage arms): one row per arm, member and site; "
  "`soil_only_*`, `litter_*`, `soil_litter_*` pools (and `soc_*` = soil + litter under the old names).")
w("- `contrast_by_site_member_v2.csv`, `contrast_by_site_v2.csv`, `contrast_overall_v2.csv`, `cover_per_site_year_v2.csv`, `organic_end_ratio.csv`.")
w("- `n2o_ef_by_site_member.csv`, `n2o_ef_summary.csv`, `events_identical.csv`, `run_checks_main.csv`, `param_audit.csv`, `restart_test.csv`, `../runs/jan1_changes.csv`, "
  "`../data/ic_check_jan1.csv`, `../data/pft_mapping_scan.csv`, `eligibility_member001_before_after.csv`, `rice_water_member001.csv`.")
w("- Figures: `fig_cover_sites_v2.png`, `fig_tillage_sites_v2.png`, `fig_organic_sites_v2.png`, `fig_rice_sites_v2.png`, `fig_n2o_mineral_N_v2.png`.")
w("- Comparison with the jan1 pass: `main_compare_contrasts.csv`, `main_compare_arm_levels.csv`, `main_compare_organic_ratio.csv`, "
  "`main_compare_alfalfa.csv`, `main_sites_changed_most.csv`, `main_unusable_runs.csv`. `prev_*` files are the jan1 pass re-extracted "
  "(`prev_arm_totals_all.csv`, extract_main.R) and re-tabulated (analyze_main.py prev); `jan1_published/` holds its own tables as published.")
w("")
L.extend((A / "main_compare.md").read_text().splitlines())
w("")
(A / "contrast_summary.md").write_text("\n".join(L) + "\n")
print("wrote", A / "contrast_summary.md", len(L), "lines")
