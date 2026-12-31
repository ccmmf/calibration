"""Cross-check the rewritten rapid-drain Evidence paragraph of
RICE_DRYDOWN_FOLLOWUP.md against the manifest-pinned results it cites."""
import csv, json, re, sys
from pathlib import Path

base = Path(sys.argv[1])
doc = (base / "RICE_DRYDOWN_FOLLOWUP.md").read_text()
para = re.search(r"A local sensitivity run set `waterDrainFrac` to 1.*?before the water state reaches `fAnoxia`\.", doc, re.S).group(0)
print("PARAGRAPH UNDER TEST:\n" + para + "\n")
nums = [float(x) for x in re.findall(r"\b0\.\d{3}\b", para)]
print("numbers quoted in paragraph:", nums)
omit_min, base_min, ch4 = nums[0:2], nums[2:4], nums[4:6]

rows = {(r["site_id"], r["candidate"]): r for r in csv.DictReader(open(base / "results/rice_drydown_followup.csv"))}
sites = ["413887", "535358"]
fail = []
def check(label, quoted, actual):
    ok = round(actual, 3) == quoted
    print(f"  {'PASS' if ok else 'FAIL'} {label}: doc {quoted} vs csv {actual!r} (rounded {round(actual,3)})")
    if not ok: fail.append(label)

print("\n[1] quoted numbers vs results/rice_drydown_followup.csv")
for i, s in enumerate(sites):
    o, b = rows[(s, "rapid_drain_14_day")], rows[(s, "rapid_drain_baseline")]
    check(f"{s} rapid_drain_14_day season minimum", omit_min[i], float(o["minimum_water_ratio"]))
    check(f"{s} rapid_drain_baseline season minimum", base_min[i], float(b["minimum_water_ratio"]))
    check(f"{s} rapid_drain_14_day seasonal CH4 ratio", ch4[i], float(o["seasonal_ch4_ratio"]))
    # pairing and ratio recomputed independently from the kg C/ha totals
    if o["matching_baseline"] != "rapid_drain_baseline": fail.append(f"{s} pairing")
    recomputed = float(o["seasonal_ch4_kg_C_ha"]) / float(b["seasonal_ch4_kg_C_ha"])
    check(f"{s} CH4 ratio recomputed from kg C/ha totals", ch4[i], recomputed)

print("\n[2] structural claims")
for s in sites:
    o, b = rows[(s, "rapid_drain_14_day")], rows[(s, "rapid_drain_baseline")]
    so, sb = rows[(s, "source_14_day")], rows[(s, "source_baseline")]
    fa = float(o["f_anoxia"])
    c = [
      ("omission minimum still above fAnoxia", float(o["minimum_water_ratio"]) > fa and o["years_reaching_f_anoxia"] == "0"),
      ("omission minimum sits below rapid-drain baseline minimum", float(o["minimum_water_ratio"]) < float(b["minimum_water_ratio"])),
      ("'Unlike the source-run minima': source omission minimum == source baseline minimum", so["minimum_water_ratio"] == sb["minimum_water_ratio"]),
      ("pair shares waterDrainFrac=1", o["water_drain_frac"] == b["water_drain_frac"] == "1.0"),
      ("pair differs only in omission window (baseline has none, omission 06-15..06-28)", b["irrigation_omission_start"] == "" and (o["irrigation_omission_start"], o["irrigation_omission_end"]) == ("06-15", "06-28")),
      ("pair shares prep_years and fAnoxia", o["prep_years"] == b["prep_years"] and o["f_anoxia"] == b["f_anoxia"]),
    ]
    for label, ok in c:
        print(f"  {'PASS' if ok else 'FAIL'} {s}: {label}")
        if not ok: fail.append(f"{s} {label}")

contract = json.load(open(base / "results/rice_drydown_provenance.json"))["candidate_contract"]
print("\n[3] candidate_contract:", contract)
for term in ["restart", "configuration", "climate", "crop operations", "parameters"]:
    ok = term in contract
    print(f"  {'PASS' if ok else 'FAIL'} contract covers shared '{term}' named in doc")
    if not ok: fail.append(term)
    ok2 = term in para
    print(f"  {'PASS' if ok2 else 'FAIL'} doc names shared '{term}'")
    if not ok2: fail.append("doc " + term)

print("\nRESULT:", "FAIL " + str(fail) if fail else "ALL CHECKS PASS")
sys.exit(1 if fail else 0)
