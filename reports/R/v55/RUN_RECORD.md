# Run record: fullrun_main_20261224

Paired V5.5 practice contrasts (organization#288), rerun on SIPNET main with the PEcAn develop SIPNET writer.
Same design, events, crop cycles and parameter draws as `../fullrun_jan1_20261222/`, which was only read.

## Pins

| Item | Value |
|---|---|
| SIPNET binary | `/projectnb/dietzelab/ccmmf/usr/adey2/builds_20261224/sipnet_main/sipnet` |
| SIPNET commit | 41b008e1b2d24f8021663caf31a1f3c93af9ad6f (main, 2026-12-15), the commit used for the December SIPNET diagnostics |
| SIPNET `--version` | `SIPNET version 2.2.0 (v2.2.0-22-g41b008e1b2)` |
| SIPNET sha256 | a9bcf3c788ef73ab1fd8bf5c646a990f96f0be46820ee87454b96a5a681f57e7 (local compile; the stock build of the same commit is 811ff59b…) |
| settings `<revision>` | 2.2.0 (the develop writer treats it as v2, N cycle on) |
| PEcAn develop | 6dcf0f473bda17ec0acd6f6087edbebf8b1a1020 (2026-12-24), shallow clone `builds_20261224/pecan_develop` |
| R overlay | `builds_20261224/Rlib`: PEcAn.SIPNET 1.10.9000 only, built from that clone with the env's R; loaded with `R_LIBS=builds_20261224/Rlib R_LIBS_USER="" R_LIBS_SITE=""`. Every other PEcAn package comes from the env and has the same version number as develop |
| Conda env | `/projectnb/dietzelab/ccmmf/usr/adey2/envs/pecan-all-1.18` (`module load miniconda parallel/2019-02-22`) |
| Workflows | `/projectnb/dietzelab/ccmmf/usr/adey2/inventory_rerun_ic296/workflows_d` at f0c199ff (clean): `workflow/05_run_model.R` (md5 0a22dfbf…). Setup uses `tools/04_set_up_runs.R`, the jan1 pass's copy (md5 752669bc…, identical to jan1) |
| Previous pass | `fullrun_jan1_20261222`: SIPNET v2.2.0 `sipnet_3ccc41c`, PEcAn.SIPNET from env 1.18 |

## Jobs

| Job | Ids | What |
|---|---|---|
| Arms | 9465078 to 9465092 (`m_<arm>`, `tools/run_arm_main.qsub`, submitted by `tools/submit_full.sh` 2026-12-29 04:35 EST) | setup with `tools/04_set_up_runs.R`, then `05_run_model.R` |
| Rest of each non rice arm | 9465883 to 9465894 (`r_<arm>`, `tools/run_rest_main.qsub`, each held on its `m_<arm>`) | the runs the arm job never started (below) |
| cover_none remainder | 9466095 (`r2_cover_none`, `tools/run_rest_kill_main.qsub`) | see "cover_none" below; `r_cover_none` 9465884 was deleted before it ran |
| Extraction and analysis | 9465093 (`m_extract`, `tools/extract_main.qsub` -> `tools/post_main.sh`) | held on all of the above |

## What went differently from the plan

1. **Arms stopped after their first launcher batch.** `05_run_model.R` launches runs in batches of 1000 (`<modellauncher><Njobmax>1000`). With stop_on_error TRUE for these settings, a failed run in a batch (GNU parallel exits with the failed count) makes `check_model_run` call logger.severe, so no non rice arm reached its second batch (the rice arms have 160 runs, one batch). jan1 never hit this because no v2.2.0 run failed. `tools/run_rest_main.qsub` ran the remaining runs with the launcher's own command (`parallel --will-cite -j 16 {}/job.sh`), only those with no output logfile and a complete segment set, so nothing ran twice. The runs are the same whichever job ran them.
2. **Site 299613 is excluded in every non baseline arm.** Those arms' crop cycle files put D** and P1 on the same day (2019-07-20). The develop writer (`segment_dataframe()`, `end_date = lead(start_date - 1)`) makes a zero length woody segment from it and `subset_met_lines()` stops ("raw_txt[[1]] subscript out of bounds"); papply logs a warning and moves on. Member 1 is left part segmented and members 2 to 20 keep the unsegmented single run `job.sh` written before segmentation, so none of the 20 runs was run (`checks/<arm>/not_configured.txt`). The baseline arm has P1 on 2020-03-28 and ran. jan1 had the same zero length segment and the 1.18 writer ran it. 299613 is not an annual or rice site, so it only leaves the N2O ladder and the all sites rows.
3. **cover_none ran about 12 times slower** on its node (scc-dd4: setup 33 min against 8, then about 11 runs a minute). I stopped my own job 9465079 at 05:35:40 EST (exit 137) with 272 of its first 1000 runs started, deleted the held `r_cover_none`, and ran the rest as `r2_cover_none` on scc-cb8. That job counts a run as done when it has 2023.nc and its logfile was last written more than 5 minutes before the kill, or when its logfile records an error, and reruns the 64 others that had started. 48 of those 64 had finished, and their run folders were already removed by the postrun step, so they could not be rerun and are listed in `checks/cover_none/not_configured.txt` next to the 20 299613 runs; all 48 have all eight years of output and are used. The other 16 were rerun.
4. **More runs abort than the smoke test showed.** SIPNET main stops a run on a stock below -1e-8 (v2.2.0 set it to 0 and went on), and on a day whose harvest events together remove more than the whole pool: at sites 107465, 15499 and 237955 the events have a 27.4% harvest and a full termination on the same day (2020 day 52 at 15499), which v2.2.0 ran. Every aborted run is dropped with its pair and listed with its cause in `analysis/excluded_runs_main.csv`.
5. **Post processing ran in three steps.** `m_extract` (`post_main.sh`) extracted both passes and wrote `excluded_runs_main.csv`, then `analyze_main.py` stopped on sites with no values in its site figure. After that fix, `m_post` 9466425 (`tools/post_resume.qsub`) ran analyze (new and prev), run checks, param audit, the restart test and `compare_main.py`. `write_summary_main.py` then stopped on a name error in section 4. I fixed it and reran `aborted_runs.py` (to tie the plant death cause to the same model step), `compare_main.py` and `write_summary_main.py` on the login node (light Python only). The md5s below are the versions that wrote the current `analysis/`.

## Runs

| Arm | Runs | Complete (8 years) | Excluded |
|---|---|---|---|
| baseline | 2000 | 1820 | 180 |
| cover_none | 2000 | 1849 | 151 |
| cover_none_split | 2000 | 1849 | 151 |
| cover_annual | 2000 | 1823 | 177 |
| tillage_reference | 2000 | 1849 | 151 |
| tillage_zero | 2000 | 1852 | 148 |
| tillage_reduced | 2000 | 1851 | 149 |
| fertilizer_reference | 2000 | 1853 | 147 |
| organic_substitution | 2000 | 1891 | 109 |
| mineral_N_zero | 2000 | 1836 | 164 |
| mineral_N_half | 2000 | 1849 | 151 |
| mineral_N_one_half | 2000 | 1863 | 137 |
| rice_irrigated_reference | 160 | 150 | 10 |
| rice_one_dry | 160 | 153 | 7 |
| rice_two_dry | 160 | 155 | 5 |
| **all** | **24480** | **22643** | **1837** |

Excluded runs by cause (`analysis/excluded_runs_main.csv`, with stock, value and date per run):

| Cause | Runs | Stock |
|---|---|---|
| rounding size negative (\|value\| < 1e-4) | 808 | litterN 498, minN 249, plantWoodC 60 (all on 2016-01-01, first step of a grass first segment: baseline at 299613 18, 15499 15 and 237955 15, and one member at 597240 in all 12 non rice arms; whether the develop writer's larger grass laiInit causes it is not checked), litterC 1 |
| same day harvest events remove more than 100% (events input) | 690 | 107465 (2016-04-15), 237955 (2019-04-25), 15499 (2020-02-21): a 27.4% harvest and a full termination on one day |
| not configured: develop writer stops on a zero length segment | 220 | 299613, every non baseline arm |
| negative stock at plant death: harvest kill | 84 | minN -0.0001 to -0.0006 on the step a harvest kills the crop |
| negative stock at plant death: wood or root C below zero | 35 | litterC, the tree death at 26336 and the like |

No run ends with non finite output (jan1: 26). 252 site-members are hit. Points 107465, 15499 and 237955 have no complete run in any arm; of these only 237955 is a #288 eligible point (annual 2021 to 2023). Pairs dropped per contrast: cover 183, tillage_zero 151, tillage_reduced 151, organic_substitution 151, mineral_N_zero 175, mineral_N_half 156, mineral_N_one_half 147, rice_one_dry 10, rice_two_dry 10.

## Flags

- **N2O rises with soil N from the IC files.** The median soilOrgNInit is 660 g N/m2, against 135 in every jan1 run, so the soil C:N median falls from 48 to 10. Fertilizer reference N2O per site-member over 8 years goes from median 78 to 154, and from mean 280 to 698 kg N/ha. Every #288 N2O row carries this.
- **Alfalfa** regrows after harvest on SIPNET main. Its GPP over 8 years (cover_none, member mean of site means) goes from 28.3 to 68.8 Mg C/ha. Max LAI per site-member has median 5.6 and max 35.0 (jan1 13.5), and 21 of 136 are above 15, mostly members 004, 015 and 018.
- **Grass** starts with 2.08 times the jan1 laiInit (develop `prepare_pools`, 180 runs at 9 sites). Its GPP over 8 years goes from 30.4 to 78.6 and its max LAI from 4.9 to 9.6.
- **Site 16073**, member 016: phenology is driven by the events only (leafOnDay, leafOffDay and gddLeafOn are 0).
- **Restart test** (sites 14956 and 293793): split and merged runs are bit identical in 38 of 38 complete site-members, so merged segments change nothing.

## Tools (md5 of the copies in `tools/` that produced `analysis/`)

```
752669bc018e99b620f2084b6984f91d  04_set_up_runs.R      (jan1 copy)
664e0cd1dec245b8c88471479c303b13  run_arm_main.qsub
6a4986bbfa898bd381e30ee95b0f2cb1  run_rest_main.qsub
f0db742793a1c91d8136f3af06d14bbe  run_rest_kill_main.qsub
a9a618ac1dca8f2792fb5d9ee5d457e9  submit_full.sh
6dada97778d2085e32695779cee6670a  extract_main.qsub
f27a8aef81e044a2a38a6f68f3ea5000  post_main.sh
157bd4b617fbde01db5c6e32d8cd0e40  post_resume.qsub
546aaf65c4f7056d74601a10595cf884  extract_main.R
f84d3236aa5656ce726eb0cf70a014ee  events_identical.py
d11d071cce0bc3289eefefd0fec10ad0  aborted_runs.py
2de1407a2e639c016580dba4c0bbbf0f  analyze_main.py
5bf72c0952697dd0b216b31ba049218a  run_checks_main.py
c76dd147902a8060f0e943429ae254c2  param_audit.py
96e54f381e66f5111a8ccec788793a28  restart_compare.R
0a3a01144adb106cc6c43f73b2ba845a  compare_main.py
866c204b8bf84e4ef1ce9556406cd259  write_summary_main.py
d58c5c99409205f754c3c1c3a5456ebb  ic_storageN.R
80037917173db8ab1aec035664e430cf  build_main.py
```

## Downstream

The #288 table was rebuilt from this `analysis/` in calibration `practice-v55-comparison` (ccmmf/calibration#26), local commit e10cdae ("Rerun on main"), which is not pushed. `reports/data/statewide_v55/manifest.json` records the sha256 of every file the build uses.
