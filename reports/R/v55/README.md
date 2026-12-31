# Scripts behind the V5.5 contrast run (organization#288)

Copies of the scripts that wrote the inputs of `reports/R/build_practice_v55.R`:
the analysis folder of the paired run `fullrun_main_20261224` and the V5.5
eligibility recount. The run itself stays on SCC under
`/projectnb/dietzelab/ccmmf/usr/adey2/tmp/contrasts_v55/`; the build manifest,
`reports/data/statewide_v55/manifest.json`, records every file the build reads
with its sha256.

| File | Writes | Read by the build |
|---|---|---|
| `RUN_RECORD.md` | | the run record: pins, jobs, what went differently, excluded runs, md5 of every tool |
| `post_main.sh` | | the order the analysis scripts ran in (the run record says how it was resumed) |
| `extract_main.R` | `arm_totals_full.csv`, `arm_totals_batch2.csv`, `prev_arm_totals_all.csv` | all three |
| `events_identical.py` | `events_identical.csv` | yes |
| `aborted_runs.py` | `excluded_runs_main.csv`, `excluded_pairs_main.csv` | `excluded_runs_main.csv` |
| `analyze_main.py` | `contrast_*_v2.csv`, `cover_per_site_year_v2.csv`, `n2o_ef_*.csv`, `organic_end_ratio.csv` and their `prev_*` versions | `contrast_by_site_member_v2.csv`, `contrast_overall_v2.csv`, `cover_per_site_year_v2.csv`, `n2o_ef_by_site_member.csv`, `n2o_ef_summary.csv`, `prev_cover_per_site_year_v2.csv`, `prev_n2o_ef_by_site_member.csv` |
| `compare_main.py` | `main_compare*` and the other `main_*` tables | `main_compare_arm_levels.csv`, `main_compare_alfalfa.csv` |
| `write_summary_main.py` | `contrast_summary.md` | yes |
| `recount_v55.R` | `site_year_class_v55.csv`, `eligible_pairs_v55.csv`, `mineral_n_sites_v55.csv` | all three, kept in `reports/data/statewide_v55/` |

`prev_*` files are the earlier December pass (`fullrun_jan1_20261222`, SIPNET
v2.2.0) extracted and tabulated by the same scripts.

The run scripts and `RUN_RECORD.md` are byte-identical to the copies in the run
folder (`tools/` and the folder root); the run record lists the tools' md5s.
They hold the SCC paths they ran with and are kept as a record, not as a
portable workflow. `recount_v55.R` is the version that wrote the eligibility
tables plus the write of `mineral_n_sites_v55.csv`; rerun on SCC on 2026-12-31
into `contrasts_v55/recount_20261231/`, it reproduced the other two tables byte
for byte. It ran from `contrasts_v55/` with the `pecan-all-1.18` env:

```sh
O=/projectnb/dietzelab/ccmmf/usr/adey2/inventory_rerun_ic296/magic-inventory-outputs-100sites-v55-d
Rscript recount_v55.R "$O/site_info.csv" "$O/data_raw/management" \
  /projectnb/dietzelab/ccmmf/management/inventory_v5.5/LandIQ-gapfilled-v5.5/crops_all_years.parq \
  exposure.csv out "$O/data_raw/crop2pft.csv"
```
