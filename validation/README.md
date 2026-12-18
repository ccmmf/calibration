# Validation: SIPNET ensembles against field observations

## Question

How closely do the SIPNET ensembles behind the CCMMF soil carbon and greenhouse
gas estimates reproduce field measurements, and do they reproduce the measured
differences between management practices?

## What this workflow does

It compares model ensembles with curated field observations from three
California trials:

- **Salinas** organic cropping systems trial: soil organic carbon in eight
  cropping systems. The model parameters were calibrated to the 2005 to 2011
  stocks, so these comparisons measure fit, not independent skill.
- **Modesto** almond trial, `compost` and `no_compost`: N2O flux on 9 dates from
  December 2018 to August 2019, and soil total carbon in August 2019. Neither was
  used in the calibration.
- **Russell Ranch** Century Experiment, conventional corn and tomato rotation:
  soil organic carbon in 1993 and 2012 and corn aboveground biomass. These runs
  use uncalibrated parameters.

Each observation cell (one site, treatment, variable, depth and sampling window)
is paired with the model value read over the same window, converted to the
observation's unit. Plots are averaged into an observed mean with its standard
error. The workflow then reports bias, mean absolute error (MAE), root mean
square error (RMSE) and 90% interval coverage per site and treatment, and
practice minus baseline effects for the registered treatment pairs.

## Main findings

- **Salinas soil carbon (fitted).** The calibrated soil pool matches the stocks
  it was fitted to: bias 0.56 Mg C ha-1 and RMSE 3.72 Mg C ha-1 over 56 cells,
  with 61% of observed means inside the ensemble 90% range. It also reproduces
  the compost effect, 8.54 Mg C ha-1 modelled against 8.57 +/- 0.89 observed.
- **Modesto N2O (held out).** The modelled flux averages 75.4 g N2O-N ha-1
  day-1 against 1.75 observed, about 43 times higher, and the modelled compost
  effect has the opposite sign: +10.9 against -0.95 +/- 0.67 observed.
- **Modesto soil carbon (not in the calibration).** The observed compost effect
  in August 2019 is 22.6 +/- 9.3 Mg C ha-1; the model gives 0.85, because the
  runs start in 2018 and omit the earlier compost applications.
- **Russell Ranch (uncalibrated).** The crops barely grow (corn peak biomass 203
  against 27,850 kg dry matter ha-1 observed), and modelled soil carbon falls by
  98% between September 1993 and October 2012, from 47.2 to 1.0 Mg C ha-1,
  while measured soil carbon stays near 42 Mg C ha-1.

Full results, figures and their interpretation are on the project site, in
[Validation against field observations][site] (source
`reports/validation.qmd`).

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

The workflow reads cal-val-data's current variable names, in which each quantity
has one name and its unit and crop are in their own columns[^rename]. An older
cal-val-data checkout stops with a message naming the variables it lacks. The
committed outputs were built from cal-val-data `8b31b09`.

On SCC the extraction ran with the `pecan-all` conda R (4.3.3, PEcAn.utils
1.8.2.9000, ncdf4) against cal-val-data `8f88e95`, under the earlier variable
names; the `obs_variable` keys of `data/model_at_obs.csv` were then renamed. Its
94 site, treatment, variable and window keys are the ones `extract_scc.R` reads
from the current names, so the model values did not need a new extraction.

The site page shows the figures that `align_plot.R` writes to
`validation/figures/`, which are not committed; run `align_plot.R` against
cal-val-data `8b31b09`, the commit the page's numbers come from, before
rendering or publishing the site.

| file | what it is |
|---|---|
| `runs.csv` | which model run covers each site and treatment; `out_dir` is relative to `--root` |
| `variable_map.csv` | which model output, read how, and converted how, for each observed variable |
| `validation_helpers.R` | the read operator, unit conversion, alignment, metrics and effects; sourced by both scripts and by `tests/testthat/test_validation.R` |
| `data/model_at_obs.csv` | per run, member, mapping and observation window: the model value in its own unit |
| `data/model_band.csv` | ensemble mean and 5, 50, 95% quantiles over time, in the model unit |
| `output/aligned.csv` | one row per observation cell and mapping: observed mean, sd, n (plots), se, the rows behind them, and the ensemble summary in the observation unit |
| `output/metrics.csv` | bias, MAE, RMSE and 90% coverage per site and per treatment |
| `output/treatment_effects.csv` | practice minus baseline, observed and modelled, per date and as a period mean |
| `figures/*.png` | model against observations per site, and the paired effects; written by `align_plot.R` and not committed |

## Runs

| site, treatments | run (under `/projectnb/dietzelab/ccmmf/usr`) | parameters | members | events | initial conditions |
|---|---|---|---|---|---|
| Salinas SOCS `socs_sys1` to `socs_sys8`, 2005 to 2011; Modesto `compost`, `no_compost`, 2018 to 2019 | `akash/cal_val_joint/pass11a_soilonly/output/itr4/out` (2026-10-20), the posterior forward run of the joint calibration | calibrated: `turn_over_time`, `som_respiration_rate`, `fracLitterRespired` and one `soilInit` per Salinas system, fitted by ensemble Kalman inversion (3 iterations) to the Salinas 2005 to 2011 soil carbon period mean and contrasts, soil pool only; the Modesto N2O contrast held out | 50 parameter sets, one ERA5 weather member | `cal_val_joint/inputs/salinas/<system>/events.in` (2026-08-31); `cal_val_joint/inputs/modesto/<treatment>/events_ens_01.in` (2026-08-28, from cal-val-data `40c5005`) | `akash/calval_sa_v3_20260821/inputs/IC/<site>/<id>/IC_site_<id>_1.nc` (2026-08-21); Salinas soil carbon replaced per parameter set |
| Russell Ranch `conv_corn_tomato`, 1992 to 2014 | `adey2/runs/russell-ranch-1992-conv-corn-tomato` and `-conv-tomato-corn` (2026-10-30), one run per rotation phase | uncalibrated: `annual_crop` PFT posterior, not fitted to site observations | 20 per phase | calibration `86e1370` phase files, written with `write.events.SIPNET` | the initial condition files from before their rebuild[^ic], since moved to `adey2/backups/ic_20261102/russell-ranch-1992/` |

## How observations are matched to model values

Model values are converted to the observation's published unit, with one
exception: Modesto soil carbon, published as a concentration, is converted to a
stock.

| observed variable | model output | model value used | conversion |
|---|---|---|---|
| `soil_organic_carbon_content`, 0 to 30 cm (Salinas, Russell) | soil carbon; soil plus litter as a second mapping | the 00:00 state on the midpoint of the sampling window, the calibration's `read_output_to_G` operator (a 1 October to 1 November window reads 17 October) | kg C m-2 x 10 = Mg C ha-1 |
| Modesto `soil_total_carbon_concentration` (% dry weight), 0 to 30 cm, scored as `soil_carbon_content_from_total_carbon` | soil carbon; soil plus litter | as above | observed stock = total C % x the treatment's mean ring `soil_bulk_density` (g cm-3) x 30 cm, in Mg C ha-1; total C is taken as organic C (soil pH 6.2 to 6.7, so carbonate is small) |
| `N2O_flux` (Modesto, g N2O-N ha-1 day-1) | `N2O_flux` | the flux at the 00:00 step of the sampling day; the day's mean flux as a second mapping | kg N m-2 s-1 x 8.64e11 = g N ha-1 day-1 |
| `aboveground_dry_biomass`, crop `corn` (Russell) | `AGB` | the largest value from 1 January to the harvest date, in the phase run that grows corn that year (`runs/russell_ranch/events_treatments/phase_year_summary.csv`) | kg C m-2 x 1e4 / 0.45 = kg dry matter ha-1; the 0.45 g C per g dry matter is assumed |

Russell soil carbon is the published per plot stock (0 to 30 cm by equivalent
soil mass, September 1993 and October 2012)[^raffeld], compared as published.
It is not rebuilt from the Russell total C and bulk density rows, which pair on
plot, year and depth for only 279 of 2,180 carbon rows and have no 1993 bulk
density. Modesto publishes no stock, so its stock is the only derived one, and
`modesto_stock_rows()` stops if cal-val-data starts publishing one there.

Russell `aboveground_dry_biomass` also holds sudangrass and cover crop rows (in
`conv_corn_tomato`, the 2009 sudangrass), so the map's `obs_crop` keeps corn
only. A variable name does not fix its unit (`N2O_flux` is g N2O-N ha-1 day-1
at Modesto and mg N2O m-2 d-1 for the Bouldin chambers), so alignment stops
where the observed unit differs from the map's `comparison_unit`.

Model soil carbon is the output's `soil_organic_carbon_content` where it has one
and `TotSoilCarb` minus `litter_carbon_content` where it does not (the Russell
runs). `TotSoilCarb` is soil plus litter. Russell soil carbon averages the two
phase runs member by member; the phase runs drew their parameters separately, so
that pairing is arbitrary.

Observed means average plots, with their standard error. Russell rows carry the
Century Experiment plot label, with E or W for the east or west half (`1-4E`;
the source writes `1_3`), so the halves of a plot are averaged first and `obs_n`
counts plots, `obs_rows` the rows behind them. In 11 of the 16 Russell corn
cells both halves were sampled, 6 rows on 3 plots; from 2003 to 2007 one half
of each plot was. Salinas blocks and Modesto replicates are one row each.

Metrics score the ensemble mean. Coverage is the share of observed means inside
the ensemble 5 to 95% range. A paired effect is practice minus baseline for the
pairs in cal-val-data `treatment_pairs.csv` with `use_for_validation` TRUE whose
two treatments were both run. For Salinas and Modesto N2O it is the mean of the
per date effects, with the observed standard error taken as the spread of the
per date effects over the square root of their number, as in the calibration's
`period_mean_contrast`; the modelled effect is the member by member difference.

## Known problems in the run inputs

These shape the results and are explained on the site page.

- Every run predates the rebuild of the initial condition files[^ic]. In the
  Salinas and Russell runs `soilWFracInit` is about 0.005 (a placeholder percent
  read as a fraction), and the Salinas runs start with `laiInit` 0.601.
- The Salinas events predate the rebuild of the Salinas event files[^salinas]:
  the cover crop calendar runs a year late, pelleted fertilizer and transplant
  potting mix are absent, and the compost dates are 30 and 14 days after the
  record. The Russell events predate later revisions of the Russell event
  files[^russell].
- The Modesto runs start in 2018 from one initial condition for both
  treatments, so the six compost applications from 2012 to 2017 are absent; the
  only modelled compost is the 2018-10-01 application, which goes to litter. The
  compost composition (20% C, 1.6% N) is assumed and spring 2018 fertigation is
  not in the record.
- Salinas observations from 2003 and 2004 fall before the 2005 run start: 16
  cells, kept in `aligned.csv` with a note and shown hollow in the figure.

[site]: https://ccmmf.github.io/calibration/reports/validation.html

[^rename]: The renaming is ccmmf/organization#302, made in ccmmf/cal-val-data#29
    and ccmmf/calibration#22. This first validation pass is tracked in
    ccmmf/organization#238, under the validation plan in ccmmf/organization#250.
[^ic]: ccmmf/organization#296.
[^salinas]: ccmmf/organization#297.
[^russell]: Rounds 8 to 10 of ccmmf/calibration#10.
[^raffeld]: The `raffeld_2024` dataset in cal-val-data; the pairing counts are
    from its data entry report.
