# events.json generators

The scripts that produced the `events.json` files under `runs/`. They are here so the
derivation is reviewable and re-runnable; previously the files named a generator in their
`provenance.generator` field that existed only on SCC or in a scratch directory.

| script | produces | source of truth |
|---|---|---|
| `pull_inputs.sh` | local copy of the monitoring product | CCMMF S3 (`s3://carb/management/`) |
| `extract_parcel_csvs.R` | per-parcel `own_*.csv` | the pulled statewide products |
| `step3_assemble_events.R` | US-Bi2 | statewide monitoring product + fertilization parquet |
| `step3_delta_assemble.R` | US-Bi1, US-Twt 2017-2023 | as above, Delta sites |
| `step3_delta_ensemble.R` | 20-member event ensembles | as above, one realization per member |
| `us_twt_build_events.R` | US-Twt 2010-2016 | Knox et al. 2016 + curated `cal-val-data` managements |
| `us_twt_irrigation_schedule.R` | rewrites US-Twt irrigation | 2017-2023 monitoring rate and interval |
| `us_twt_merge_2010_2023.R` | merges the two US-Twt windows | both of the above |
| `russell_split_phases.R` | Russell Ranch, one file per treatment and rotation phase | `generator_stacked/` + Century Experiment package (`10.1002/ecy.2105`) + `russell_treatments.csv`, `russell_source_corrections.csv`, `russell_harvest_lookup.csv` |
| `russell_monitoring_tillage.R` | `monitoring_tillage_near_russell.csv`, tillage timing and intensity near Russell Ranch | monitoring tillage, harvest and planting v5.0 + crop table v4.1 |
| `russell_monitoring_irrigation.R` | `monitoring_irrigation_near_russell.csv`, corn, tomato and alfalfa season irrigation totals and timing near Russell Ranch | monitoring irrigation, harvest and planting v5.0 + crop table v4.1 |
| `salinas_build_events.R` | Salinas SOCS, one file per system (`runs/salinas_socs/events_socs_sys1.json` to `sys8`) and `fill_summary.csv` | the cal-val-data management calendar (`white_salinas_2020`, `calval-metadata` branch) + `monitoring_near_salinas.csv` |
| `salinas_monitoring.R` | `monitoring_near_salinas.csv`, planting and harvest days, planting leaf C, irrigation rates, tillage timing and intensity and fertilization timing near SOCS | monitoring planting, harvest, tillage and irrigation v5.0, fertilization v2.0 + crop table v4.1 |
| `write_events_in.R` | `events.in` from `events.json` | `PEcAn.SIPNET::write.events.SIPNET` equivalent |
| `fill_order.R` | No output files; provides reusable functions for selecting fallback data, recording provenance, and checking harvest fractions | NA: does not read source datasets itself |

## Order for US-Twt

```
us_twt_build_events.R        # 2010-2016 from literature
us_twt_irrigation_schedule.R # replace the 150/0 flood pair with a weekly schedule
us_twt_merge_2010_2023.R     # fold in 2017-2023 and backfill tillage
write_events_in.R            # emit events.in for SIPNET
```

## Filling missing events

When a site's records lack an event that is known to have happened (a crop that was
harvested, a cover crop that was incorporated), or lack its date or amount, the generators
fill it in this order:

1. **The paper or its source data.** Use what they record, including dates relative to
   another recorded operation (a termination before the next planting) and medians over the
   site's own records of the same system.
2. **The monitoring product** (`s3://carb/management/`). For a field and season it covers,
   use that field's values. Before 2016, when it starts, use average calendar or relative
   dates and amounts for comparable crops and operations in the same area.
3. **Guidance documents**, as a last resort; ideally their information is already in the
   monitoring product, as it is for fertilization.

The order goes from the most direct evidence to the most general: the paper and its data
record what happened on these plots, the monitoring product estimates it field by field, and
guidance gives typical practice for a crop and region.

This applies to amounts as well as dates. Every filled or imputed event says where it came
from (`source`, `provenance_class`, `provenance_note`).

The helpers for this are in `fill_order.R`, base R only. `russell_split_phases.R` and
`salinas_build_events.R` source it from their own directory; a new generator should do the same and use them rather than set these
fields by hand:

- `first_available(candidates, min_n)` takes the first of a named list of candidates, in order
  of preference, that has at least `min_n` records (non-missing values, list elements or data
  frame rows), and returns it with `from`, the name of the one taken, and `n`, its count. Name
  the candidates by source (the paper, the monitoring product, guidance) or by pool (this phase,
  the site); `min_n = c(5, 1)` takes the first only when it has at least five records and
  otherwise falls back to the second. It returns NULL when no candidate has enough, so the caller
  must handle that. Russell uses it for the medians that date imputed events,
  filled planting amounts, the cover crop end date, the 2014 fertilization template and the
  compost %C and %N.
- `set_provenance(e, class, note, source)` tags an event. `class` must be one of
  `PROVENANCE_CLASSES`: `published` (a source records the value), `derived` (computed from
  recorded values), `assumed` (rests on a stated reading of a source) or `imputed` (no record
  gives it). Every class but `published` needs a note, and every event a `source`. Fields the
  event already has keep their place in it.
- `harvest_fractions(above_removed, below_removed, above_to_litter, below_to_litter)` returns all
  four `frac_*_0to1` fields and has no defaults. `PEcAn.SIPNET::write.events.SIPNET` fills a
  missing transfer to litter as 1 - removed, so an alfalfa cutting given only 0.85 removed sends
  the rest of the shoots and all the roots to litter and ends the stand; written as
  `harvest_fractions(0.85, 0, 0, 0)` it leaves them alive. This and `check_harvest_fractions` are
  SIPNET specific; another model would need its own harvest mapping (ccmmf/organization#306).
- `check_harvest_fractions(events)` stops if a harvest lacks one of the four fractions or has one
  outside 0 to 1, or if removed and to litter add up to more than 1. Run it on the events before
  writing them.

`tests/testthat/test_fill_order.R` covers them, including a cutting written through
`write.events.SIPNET`.

How the generators here follow it:

| generator | step 1 | step 2 | step 3 |
|---|---|---|---|
| `russell_split_phases.R` | the Century package: `plot_system.csv` for missing plantings and harvests (the 1993 sudangrass uniformity crop included), its corn and tomato machine harvested yields over the hand harvested aboveground biomass for those crops' harvest fractions (the tomato's green fruit left in the field), the cutting and cover crop samples, the package's per-system medians for dates it does not give, its records for fertilization gaps (rainfed wheat N included: the paper's rainfed rate matches none of the logged seasons), single applications missing from a season that has others (copied within the treatments that share synthetic N management) and 2014 fertilization, its logged herbicide incorporation passes, and its metadata for the irrigation method (furrow flood) and the 1993 and 2012 hay cuts; Tautges et al. 2019 for the corn and irrigated wheat N rates where the log has none, the wheat irrigation of every irrigated system, every corn and tomato season's irrigation amount (its "mm" read as inches), the organic 2008 sudangrass compost year the package lacks (annual compost; the nearest recorded year is copied), the tillage operations, the month of the wheat straw disking and the four fallow diskings of the wheat-fallow systems. Its fixes to package records are rows in `russell_source_corrections.csv`, with the evidence (see `runs/russell_ranch/events_treatments/README.md`) | the monitoring product within 25 km of Russell Ranch: tillage timing and intensity (`russell_monitoring_tillage.R`; it shows one pass in most gaps after a wheat harvest, two in 9 of 722, so the fallow diskings take only its intensity, and their even spacing through the fallow is an assumption); the irrigated corn and tomato seasons as a lower bound that rules out reading the paper's irrigation as centimetres, and their median last irrigation before harvest, which ends the corn and tomato schedule (it starts at planting); the sudangrass (F16) and alfalfa (P1) irrigation, which the paper does not give (`russell_monitoring_irrigation.R`); the shared harvest lookup the monitoring harvest product carries, for wheat, alfalfa and hay (`russell_harvest_lookup.csv`) | planting amounts: the generator's priors (ccmmf/scenarios `data/management_priors.yaml`, a processing tomato baseline from the UC Davis Cost Study 2023), a filled planting taking their median in its phase, as agreed on calibration#10; the monitoring planting medians near the site are close (0.0038 to 0.0053 kg C/m2 leaf C against 0.0034) |
| `salinas_build_events.R` | the calendar's rows only, with their dates where the papers print one (Brennan and Boyd 2012 Table 2, Brennan and Smith 2017), the published N rates, compost tonnage and cover crop irrigation (Fig. 2: total, days and last day), White et al. 2020b's harvest indices (lettuce 0.26, broccoli 0.24) and its C of the compost (317 g C/kg) and of the two pelleted fertilizers (their C:N, averaged as the product used each year is not reported); each winter cover crop ends at its spring flail mowing and spading, wholly to litter, as do the unharvested 2004 spinach and 2005 broccoli | the monitoring product within 25 km of SOCS (`salinas_monitoring.R`), by class and planting month as it has no lettuce, spinach or broccoli class (lettuce T30 planted in May, spinach T30 in July, broccoli T4 in July or August, cover crops G6 in October or November): the median day of a planting, harvest or tillage when it falls inside the row's window (otherwise the window's midpoint, assumed), planting leaf C (times 2.7 for a cover crop sown at the calendar's 3x seeding rate, as about 2.7 times as many plants emerged), tillage intensity, and the vegetables' irrigation as the median rate of irrigated seasons times the season (broccoli takes T30's July and August rate, T4 being irrigated in only 11 % of its July and August seasons) | the drip interval, every 3 days (ccmmf/scenarios `irrigation_drip`); the liquid fertilizer's C has no source and goes in as mineral N without C. Details and counts in `runs/salinas_socs/README.md` |
| `us_twt_build_events.R`, `us_twt_merge_2010_2023.R` | Knox et al. 2016 for 2010-2016, and its tillage offsets from planting, carried forward | 2017-2023 events for parcel 590073 | |
| `us_twt_irrigation_schedule.R` | | the 2017-2023 monitoring rate and interval, applied to 2010-2016 | |
| `step3_assemble_events.R`, `step3_delta_assemble.R` | | the parcel's monitoring events | |

## Notes

- `us_twt_merge_2010_2023.R` **asserts** the Knox tillage offsets (planting minus 21 d for
  disking, minus 7 d for ring rolling) are constant across all seven literature years before
  extending them forward. If they were not, it stops rather than fitting something.
- The monitoring product does not cover parcel 590073 before 2017; its 2016 export is
  truncated at `site_id` 99999. That is why 2010-2016 is built from the literature instead.
- `validate_events_json` needs `jsonvalidate` installed or it silently returns `NA` rather
  than validating, and it needs `events_schema_v0.1.1`, which not every PEcAn install ships.

## Inputs and environment

No path is hardcoded. The scripts chain from the environment exactly as the CCMMF setup
script does, so setting `CCMMF_BASE` alone is enough:

```
CCMMF_BASE          default ~
CCMMF_ROOT          default $CCMMF_BASE/ccmmf
PRODUCTS_ROOT       default $CCMMF_ROOT/products
PRODUCTS_INVENTORY  default $PRODUCTS_ROOT/inventory
EVENT_OUTPUT_DIR    default $PRODUCTS_INVENTORY/event_files
CCMMF_WORK          default $CCMMF_ROOT/work
```

Any of them can be overridden individually. Background on the names and on account setup:

- <https://github.com/ccmmf/magic-training/blob/main/CARB-PEcAn-setup.md>
- <https://github.com/PecanProject/pecan/blob/develop/modules/data.remote/inst/ccmmf/documentation/setup_env.sh>
- <https://github.com/PecanProject/pecan/blob/develop/modules/data.remote/inst/ccmmf/documentation/sessions/02-phenology.md>

## Getting the input data from S3

The monitoring product lives in the Garage S3 bucket `carb` under `management/`. You need
an `aws` client and the `ccmmf-garage` profile in `~/.aws/credentials`; on SCC,
`module load awscli/2.13.5` provides the client.

### Two version schemes in the same bucket -- don't mix them up

`carb` carries two independently versioned prefixes, and they sit on opposite sides of these
scripts:

| prefix | what | latest | relation to event_prep |
|---|---|---|---|
| `management/<product>/vN.M` | upstream monitoring product | per product: planting, harvest, tillage and irrigation `v5.0`, fertilization `v2.0` | **input** -- what `pull_inputs.sh` reads |
| `calval_sa_inputs/vN.M` | staged IC / met / events for the SA runs | **`v0.3`** (2026-08-20) | **output** -- where the results get published |

So `v0.3` is the latest *staged run inputs*, not a monitoring product version, and it is
downstream of everything here: `management/` -> these scripts -> `runs/*/events.json` ->
`calval_sa_inputs/v0.3/<site>/`. Bumping `calval_sa_inputs` does not change what to pull, and
the product versions below are unrelated to it. The v0.3 README on S3 records the same chain
under "Event provenance".

See what exists before pulling anything:

```bash
./pull_inputs.sh --list
```

Then pull. With no arguments it fetches the three Delta parcels; otherwise pass parcel ids:

```bash
./pull_inputs.sh                 # 565118, 328163, 590073
./pull_inputs.sh 565118          # US-Bi2 only
```

### Which version to take

**Not the latest.** `pull_inputs.sh` pins the versions that reproduce the committed
`runs/*/events.json`:

| product | pinned | also on S3 |
|---|---|---|
| planting | `v1.0` | `v2.0`, `v5.0` |
| harvest | `v1.0` | `v2.0`, `v5.0`, `beta` |
| irrigation | `v1.1` | `v1.0`, `v2.0`, `v5.0` |
| tillage | `v1.0` | `v5.0` |
| fertilization | `v1.0` | `v2.0` |

These match the `source` strings recorded in each event, so an events.json says which
version produced it. A newer version is not a drop-in replacement: for parcel 565118,
fertilization `v2.0` moves every event date and puts all N in NH4 with NO3 at zero, where
`v1.0` splits N evenly. Moving a pin is a deliberate change — override
`FERTILIZATION_VERSION` and friends, re-run, and diff `runs/*/events.json` before keeping it.

`russell_monitoring_tillage.R` and `russell_monitoring_irrigation.R` read outside these pins:
tillage, irrigation, harvest and planting `v5.0` and the crop table `crops/v4.1` (paths in
their headers), which give `monitoring_tillage_near_russell.csv` and
`monitoring_irrigation_near_russell.csv` in `runs/russell_ranch/events_treatments/`.
`salinas_monitoring.R` reads the same v5.0 products and crop table plus fertilization `v2.0`,
which give `runs/salinas_socs/monitoring_near_salinas.csv`.

`management/irrigation/CHANGELOG.txt` is the only changelog in the bucket; the other
products carry no version notes.

### Where it lands

`pull_inputs.sh` writes into exactly the paths the R scripts read, so no further mapping is
needed:

| S3 | local | read by |
|---|---|---|
| `management/planting/v1.0/` | `$PRODUCTS_INVENTORY/management/planting/v1.0/` | `extract_parcel_csvs.R` |
| `management/harvest/v1.0/` | `$PRODUCTS_INVENTORY/management/harvest/v1.0/` | `extract_parcel_csvs.R` |
| `management/irrigation/v1.1/` | `$PRODUCTS_INVENTORY/management/irrigation/v1.1/` | `extract_parcel_csvs.R` |
| `management/tillage/v1.0/` | `$PRODUCTS_INVENTORY/management/tillage/v1.0/` | `us_twt_merge_2010_2023.R` |
| `management/fertilization/v1.0/` | `$EVENT_OUTPUT_DIR/fertilization.parquet/` | `step3_*.R` |

Fertilization is Hive-partitioned by `event_member_id`; it is opened as an Arrow dataset, so
the local name `fertilization.parquet` is a directory, not a file.

Irrigation is 121 shards totalling roughly 4 GB, so only the shards that can hold the
requested parcels are fetched.

### Full run, from nothing

```bash
export CCMMF_BASE=/path/to/scratch
./pull_inputs.sh 565118
Rscript extract_parcel_csvs.R us_bi2 565118
Rscript step3_assemble_events.R
# -> $CCMMF_WORK/us_bi2_events/us_bi2_events.json
```

The Delta sites take their parcel and crop as arguments:

```bash
Rscript extract_parcel_csvs.R us_bi1 328163
Rscript step3_delta_assemble.R us_bi1 328163 P1 2017 2017-01-01 2023-12-31
```

This chain was run from an empty `CCMMF_BASE` on a laptop and on SCC. Both produce a
`us_bi2_events.json` that is byte-identical to the committed `runs/us_bi2/events.json`
(md5 `b9fe0791...`), and `us_bi1` reproduces its committed 32 events with no differences.

### Gotchas

- **Irrigation shard names are nominal ranges and they overlap.** Twelve shards have a name
  bracketing parcel 328163. A parcel inside a shard's named range is not necessarily in that
  shard: `241361_602889.parquet` covers 565118 by name but holds none of its rows. Pull every
  matching shard and filter on `parcel_id`, which is what these scripts do.
- **Column types are not stable across the per-year files.** `site_id` is `int32` in planting
  and `string` in harvest, and `date` is `character` in `planting_statewide_2016` but `Date`
  from 2018 on. Stacking those with `rbind` silently yields `NA` dates rather than an error,
  so `extract_parcel_csvs.R` normalises both to character per file first.
- **The planting and harvest products have no 2017.** That is why the step3 scripts synthesize
  a 2017 cycle from the median day-of-year of the other years.
- Fertilization is legitimately absent for some parcels — US-Bi1 has none, and its committed
  events.json has no fertilization events either.
