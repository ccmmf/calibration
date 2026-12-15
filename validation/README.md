# Validation: SIPNET ensembles against the cal/val observations

First validation pass for ccmmf/organization#238 under the validation plan in
ccmmf/organization#250: the Salinas SOCS, Modesto Nichols and Russell Ranch
ensembles read onto the curated observations, sim vs obs figures, bias, MAE and
RMSE, and paired treatment effects.

## Run it

Two steps, from the calibration repo root. The first runs where the model output
is (SCC); the second runs anywhere with the two tables it writes.

```sh
# on SCC: read the runs listed in runs.csv into data/model_at_obs.csv and data/model_band.csv
Rscript validation/extract_scc.R \
  --observations /path/to/cal-val-data/data/observations.csv \
  --root /projectnb/dietzelab/ccmmf/usr --outdir validation/data

# anywhere: align, score, effects, figures
Rscript validation/align_plot.R --cal-val-data /path/to/cal-val-data
```

The validation reads cal-val-data's variable names after organization#302
(cal-val-data#29); an older checkout stops and names the mapped variables it
lacks. The committed outputs were built from cal-val-data#29 at `8b31b09`.

On SCC the extraction ran with the `pecan-all` conda R (4.3.3, PEcAn.utils
1.8.2.9000, ncdf4) against cal-val-data `8f88e95`, under the names before
organization#302; the `obs_variable` keys of `data/model_at_obs.csv` were then
renamed. Its 94 site, treatment, variable and window keys are the ones
`extract_scc.R` reads from cal-val-data#29, so the model values did not need a
new extraction.

| file | what it is |
|---|---|
| `runs.csv` | which model run covers each site and treatment; `out_dir` is relative to `--root` |
| `variable_map.csv` | which model output, read how, and converted how, for each observed variable |
| `validation_helpers.R` | the operator, unit conversion, alignment, metrics and effects; sourced by both scripts and by `tests/testthat/test_validation.R` |
| `data/model_at_obs.csv` | per run, member, mapping and observation window: the model value in its own unit |
| `data/model_band.csv` | ensemble mean and 5, 50, 95% quantiles over time, in the model unit |
| `output/aligned.csv` | one row per observation cell and mapping: observed mean, sd, n (plots), se, the rows behind them, and the ensemble summary in the observation unit |
| `output/metrics.csv` | bias, MAE, RMSE and 90% coverage per site and per treatment |
| `output/treatment_effects.csv` | practice minus baseline, observed and modelled, per date and as a period mean |
| `figures/*.png` | sim vs obs per site, and the paired effects; written by `align_plot.R` and not committed |

## Runs

| site, treatments | run (under `/projectnb/dietzelab/ccmmf/usr`) | parameters | members | events | initial conditions |
|---|---|---|---|---|---|
| Salinas SOCS `socs_sys1` to `socs_sys8`, 2005 to 2011; Modesto `compost`, `no_compost`, 2018 to 2019 | `akash/cal_val_joint/pass11a_soilonly/output/itr4/out` (2026-10-20), the posterior forward run of the joint calibration | calibrated: `turn_over_time`, `som_respiration_rate`, `fracLitterRespired` and one `soilInit` per Salinas system, fitted by EKI (3 iterations) to the Salinas 2005 to 2011 soil carbon period mean and contrasts, soil pool only; the Modesto N2O contrast held out | 50 parameter sets, one ERA5 member | `cal_val_joint/inputs/salinas/<system>/events.in` (2026-08-31); `cal_val_joint/inputs/modesto/<treatment>/events_ens_01.in` (2026-08-28, from cal-val-data `40c5005`) | `akash/calval_sa_v3_20260821/inputs/IC/<site>/<id>/IC_site_<id>_1.nc` (2026-08-21); Salinas soil carbon replaced per parameter set |
| Russell Ranch `conv_corn_tomato`, 1992 to 2014 | `adey2/runs/russell-ranch-1992-conv-corn-tomato` and `-conv-tomato-corn` (2026-10-30), one run per rotation phase | uncalibrated: `annual_crop` PFT posterior, not fitted to site observations | 20 per phase | calibration `86e1370` phase files, written with `write.events.SIPNET` | the pre organization#296 files, since moved to `adey2/backups/ic_20261102/russell-ranch-1992/` |

## How observations meet the model

Model values are converted to the observation's published unit, with one
exception: Modesto soil carbon, published as a concentration, is converted to a
stock.

| observed variable | model output | read as | conversion |
|---|---|---|---|
| `soil_organic_carbon_content`, 0 to 30 cm (Salinas, Russell) | soil carbon; soil plus litter as a second mapping | the 00:00 step of the window midpoint, the calibration's `read_output_to_G` operator (a 1 October to 1 November window reads 17 October) | kg C m-2 x 10 = Mg C ha-1 |
| Modesto `soil_total_carbon_concentration` (% dry weight), 0 to 30 cm, scored as `soil_carbon_content_from_total_carbon` | soil carbon; soil plus litter | as above | observed stock = total C % x the treatment's mean ring `soil_bulk_density` (g cm-3) x 30 cm, in Mg C ha-1 |
| `N2O_flux` (Modesto, g N2O-N ha-1 day-1) | `N2O_flux` | the 00:00 step of the sampling day; the day's mean as a second mapping | kg N m-2 s-1 x 8.64e11 = g N ha-1 day-1 |
| `aboveground_dry_biomass`, crop `corn` (Russell) | `AGB` | the largest value from 1 January to the harvest date, in the phase run harvesting corn that year (`runs/russell_ranch/events_treatments/phase_year_summary.csv`) | kg C m-2 x 1e4 / 0.45 = kg dry matter ha-1; the 0.45 g C per g dry matter is assumed |

Russell soil carbon is the published `raffeld_2024` per plot stock (0 to 30 cm
by equivalent soil mass, September 1993 and October 2012), compared as
published. It is not rebuilt from the Russell total C and bulk density rows,
which pair on plot, year and depth for only 279 of 2,180 carbon rows and have no
1993 bulk density (cal-val-data `raffeld_2024` report). Modesto publishes no
stock, so its stock is the only derived one, and `modesto_stock_rows()` stops if
cal-val-data starts publishing one there.

Russell `aboveground_dry_biomass` also holds sudangrass and cover crop rows (in
`conv_corn_tomato`, the 2009 sudangrass), so the map's `obs_crop` keeps corn
only. A variable name no longer fixes its unit (`N2O_flux` is g N2O-N ha-1 day-1
at Modesto and mg N2O m-2 d-1 for the Bouldin chambers), so alignment stops
where the observed unit differs from the map's `comparison_unit`.

Model soil carbon is the output's `soil_organic_carbon_content` where it has one
and `TotSoilCarb` minus `litter_carbon_content` where it does not (the Russell
runs). `TotSoilCarb` is soil plus litter. Russell soil carbon averages the two
phase runs member by member; the phase runs drew their parameters separately, so
that pairing is arbitrary.

Observation cells are means over plots with their standard error. Russell rows
carry the Century Experiment plot label, with E or W for the east or west half
(`1-4E`; `raffeld_2024` writes `1_3`), so the halves of a plot are averaged first
and `obs_n` counts plots, `obs_rows` the rows behind them. In 11 of the 16 Russell
corn cells both halves were sampled, 6 rows on 3 plots; from 2003 to 2007 one
half of each plot was. Salinas blocks and Modesto replicates are one row each.
Metrics score the ensemble mean, and coverage is the share of observed means
inside the ensemble 5 to 95% range.

## Results

Site level, from `output/metrics.csv`. "Fitted" means the observations were in
the calibration's likelihood, so the Salinas rows describe fit, not independent
skill.

| site | variable (unit) | mapping | role | cells | observed mean | model mean | bias | MAE | RMSE | coverage |
|---|---|---|---|---|---|---|---|---|---|---|
| Salinas | soil carbon (Mg C ha-1) | soil | fitted | 56 | 30.4 | 31.0 | 0.56 | 2.94 | 3.72 | 0.61 |
| Salinas | soil carbon (Mg C ha-1) | soil plus litter | fitted | 56 | 30.4 | 39.9 | 9.53 | 9.63 | 10.9 | 0.27 |
| Modesto | N2O (g N2O-N ha-1 day-1) | 00:00 step | held out | 18 | 1.75 | 75.4 | 73.7 | 73.7 | 114 | 0.06 |
| Modesto | N2O (g N2O-N ha-1 day-1) | daily mean | held out | 18 | 1.75 | 76.8 | 75.1 | 75.3 | 116 | 0.00 |
| Modesto | soil carbon from total C (Mg C ha-1) | soil | not in calibration | 2 | 48.5 | 50.8 | 2.35 | 10.9 | 11.1 | 0.00 |
| Modesto | soil carbon from total C (Mg C ha-1) | soil plus litter | not in calibration | 2 | 48.5 | 55.0 | 6.51 | 8.57 | 10.8 | 0.50 |
| Russell | soil carbon (Mg C ha-1) | soil | uncalibrated | 2 | 42.3 | 24.1 | -18.1 | 23.5 | 29.7 | 0.50 |
| Russell | corn aboveground biomass (kg ha-1) | peak AGB | uncalibrated | 16 | 27,850 | 203 | -27,650 | 27,650 | 27,890 | 0.00 |

The Russell soil carbon bias averages two different failures. In September 1993
the model reads 47.2 (5 to 95%: 33.7 to 65.6) against 41.9 +/- 1.6 observed; by
October 2012 it reads 1.0 (0.5 to 2.6) against 42.7 +/- 1.2. The Russell runs
carry no litter, so soil and soil plus litter are identical there.

Paired effects, practice minus baseline, from `output/treatment_effects.csv`.
The pairs are those in cal-val-data `treatment_pairs.csv` with
`use_for_validation` TRUE whose two treatments were both run; `treatment_id_1`
is the baseline. Salinas and Modesto N2O rows are period means of the per date
effects; the observed standard error is the spread of the per date effects over
the square root of their number, as in the calibration's
`period_mean_contrast`. The modelled effect is the member by member difference.

| pair | effect | observed +/- SE | model, soil: mean (5 to 95%) | model, soil plus litter |
|---|---|---|---|---|
| 1 | Salinas `socs_sys2` - `socs_sys1`, compost, Mg C ha-1, 2005 to 2011 | 8.57 +/- 0.89 | 8.54 (6.82 to 10.16) | 17.38 (13.08 to 20.82) |
| 2 | Salinas `socs_sys4` - `socs_sys2`, annual vs quadrennial cover crop | 2.81 +/- 1.03 | 3.15 (1.91 to 4.49) | 3.44 (2.14 to 4.83) |
| 3 | Salinas `socs_sys5` - `socs_sys4`, mustard vs legume rye | -0.65 +/- 0.51 | -0.36 (-1.60 to 0.83) | -0.38 (-1.62 to 0.81) |
| 4 | Salinas `socs_sys7` - `socs_sys4`, cereal rye vs legume rye | -0.81 +/- 0.92 | -0.81 (-2.78 to 1.01) | -0.83 (-2.80 to 0.99) |
| 5 | Salinas `socs_sys7` - `socs_sys5`, cereal rye vs mustard | -0.16 +/- 0.88 | -0.44 (-2.43 to 1.23) | -0.45 (-2.44 to 1.22) |
| 9 | Modesto `compost` - `no_compost`, soil carbon, Mg C ha-1, August 2019 | 22.6 +/- 9.3 | 0.85 (0.27 to 1.66) | 5.47 (3.00 to 7.05) |
| 9 | Modesto `compost` - `no_compost`, N2O, g N2O-N ha-1 day-1, mean of 9 dates | -0.95 +/- 0.67 | 10.9 (2.7 to 23.9) at 00:00 | 11.2 (2.8 to 24.5) as daily mean |

Salinas pairs 1 and 2 are differences of calibrated contrasts, so their
agreement is expected. The Russell pairs are not scored: only `conv_corn_tomato`
was run.

The extraction reproduces the calibration's own predictions: all 2,800 Salinas
soil carbon member values and all 900 Modesto N2O member values equal
`cache_pass11a/result.rds` `G_raw_post` to within 1e-13, and the N2O contrast
scores (bias 11.88, RMSE 18.63, coverage 2 of 9) equal the run's
`figures/scores_validation.csv`.

## Caveats

- Every run predates the organization#296 initial condition rebuild. In the
  Salinas and Russell runs `soilWFracInit` is about 0.005 (a placeholder percent
  read as a fraction), and the Salinas runs start with `laiInit` 0.601.
- The Salinas events predate the organization#297 rebuild: the cover crop
  calendar runs a year late, pelleted fertilizer and transplant potting mix are
  absent, and the compost dates are 30 and 14 days after the record. The Russell
  events predate calibration PR #10 rounds 8 to 10.
- The Modesto runs start in 2018 from one initial condition for both
  treatments, so the six compost applications from 2012 to 2017 that separate the
  observed soils are absent; the only modelled compost is the 2018-10-01
  application, which goes to litter. The compost composition (20% C, 1.6% N) is
  assumed and spring 2018 fertigation is not in the record.
- Depth and basis differ. Salinas and Russell stocks are 0 to 30 cm by
  equivalent soil mass; the Modesto stock is fixed depth, from total C (pH 6.2 to
  6.7, so carbonate is small) and a bulk density from rings about 5 cm tall at an
  unreported depth. The model soil pool has no depth.
- Modesto N2O is chamber scale upscaled to the emitter: the curated value is one
  fifth of the highest chamber. SIPNET writes fluxes to 1e-6 g m-2 per 3 hour
  step, so the 00:00 values come in steps of 0.08 g ha-1 day-1.
- The Russell runs are known to fail: the crops reach a leaf area of about 0.06
  and soil carbon falls from about 63 Mg C ha-1 in 1992 to 1 by 2012.
- Salinas observations from 2003 and 2004 fall before the 2005 run start: 16
  cells, kept in `aligned.csv` with a note and shown hollow in the figure.
