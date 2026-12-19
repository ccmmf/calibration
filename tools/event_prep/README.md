# events.json generators

The scripts that produced the `events.json` files under `runs/`. They are here so the
derivation is reviewable and re-runnable; previously the files named a generator in their
`provenance.generator` field that existed only on SCC or in a scratch directory.

| script | produces | source of truth |
|---|---|---|
| `pull_inputs.sh` | local copy of the monitoring product | CCMMF S3 (`s3://carb/management/`) |
| `extract_parcel_csvs.R` | per-parcel `own_*.csv` | the pulled statewide products |
| `us_bi1_build_events.R` | `runs/us_bi1/events.json` | `cal-val-data` managements (the site record), `us_bi1_cuttings.csv`, monitoring irrigation v5.5, the shared harvest lookup v2 (P1) |
| `us_bi1_stand_ic.R` | the US-Bi1 initial condition with the alfalfa stand in it, and `stand_params.csv` | the bare US-Bi1 IC files, with no plant (calval_sa_inputs v0.4 `US-Bi1/IC` as of its 2026-11-30 update), Cela et al. 2013, cal-val-data Russell Ranch alfalfa yields |
| `us_bi2_build_events.R` | `runs/us_bi2/events.json` | `cal-val-data` managements (the site record), Anthony and Silver 2021, monitoring planting and harvest v5.0 and irrigation v5.5, `harvest_lookup_additions.csv` (corn silage) |
| `us_twt_build_events.R` | `runs/us_twt/events.json`, 2010-2023 | `cal-val-data` managements (Knox et al. 2016), `us_twt_wtd_water_dates.csv`, monitoring planting and harvest v1.0, irrigation v5.5, fertilization v1.0, the shared harvest lookup v2 (R1, G2) |
| `delta_inputs.R` | no file: the paths, product readers, harvest lookup reader (`lookup_harvest()`) and writer the three Delta builders share | |
| `step3_delta_ensemble.R` | 20-member event ensembles for one Delta site | its builder, run once per member of the monitoring product |
| `russell_split_phases.R` | Russell Ranch, one file per treatment and rotation phase | `generator_stacked/` + Century Experiment package (`10.1002/ecy.2105`) + `russell_treatments.csv`, `russell_source_corrections.csv`, `russell_harvest_lookup.csv` |
| `russell_monitoring_tillage.R` | `monitoring_tillage_near_russell.csv`, tillage timing and intensity near Russell Ranch | monitoring tillage, harvest and planting v5.0 + crop table v4.1 |
| `russell_monitoring_irrigation.R` | `monitoring_irrigation_near_russell.csv`, corn, tomato and alfalfa season irrigation totals and timing near Russell Ranch | monitoring irrigation, harvest and planting v5.0 + crop table v4.1 |
| `salinas_build_events.R` | Salinas SOCS, one file per system (`runs/salinas_socs/events_socs_sys1.json` to `sys8`) and `fill_summary.csv` | the cal-val-data management calendar (`white_salinas_2020`, `calval-metadata` branch) + `monitoring_near_salinas.csv` |
| `salinas_monitoring.R` | `monitoring_near_salinas.csv`, planting and harvest days, planting leaf C, irrigation rates, tillage timing and intensity and fertilization timing near SOCS | monitoring planting, harvest, tillage and irrigation v5.0, fertilization v2.0 + crop table v4.1 |
| `write_events_in.R` | `events.in` from `events.json` | `PEcAn.SIPNET::write.events.SIPNET` equivalent |
| `fill_order.R` | No output files; provides reusable functions for selecting fallback data, recording provenance, and checking harvest fractions | NA: does not read source datasets itself |

## Building the Delta towers

Each tower has one builder that writes its whole `events.json`; nothing is edited by hand
afterwards. After `pull_inputs.sh` (below), with the shared harvest lookup in place (Harvest
fractions, below), from the repository root:

```bash
MG=../cal-val-data/data/managements.csv   # cal-val-data develop; 8f88e95 built the committed files
Rscript tools/event_prep/extract_parcel_csvs.R us_bi1 328163
Rscript tools/event_prep/extract_parcel_csvs.R us_bi2 565118
Rscript tools/event_prep/extract_parcel_csvs.R us_twt 590073
Rscript tools/event_prep/us_bi1_build_events.R $MG runs/us_bi1/events.json
Rscript tools/event_prep/us_bi2_build_events.R $MG runs/us_bi2/events.json
Rscript tools/event_prep/us_twt_build_events.R $MG runs/us_twt/events.json
Rscript tools/event_prep/us_bi1_stand_ic.R <bare US-Bi1/IC> <outdir>           # the stand files a US-Bi1 run needs, below
Rscript tools/event_prep/write_events_in.R runs/us_twt/events.json <outdir>   # events.in for SIPNET
```

A builder takes an optional third argument, the member of the monitoring product's irrigation
(`irr_ens_NNN`) and fertilization (`ens_NNN`) ensembles, 1 by default.
`step3_delta_ensemble.R <site> $MG <out_dir> 20` runs the builder once per member, so every
member has the structure of the committed file, which is member 1. Only the product's events
vary: US-Bi1's irrigation, US-Bi2's summer irrigation, and US-Twt's 2017-2023
irrigation and 2022 fertilization and with them its 2010-2017 flood amount (each member's own median,
51 to 78 mm across the 20 in irrigation v5.5). US-Bi2's winter floods use member 1's 69 mm and do not vary.

These replace `step3_assemble_events.R` (US-Bi2) and `step3_delta_assemble.R` (US-Bi1, US-Twt
2017-2023), which wrote the monitoring product's events as they were, and the US-Twt chain of
`us_twt_build_events.R` for 2010-2016, a hand edit putting in the WTD flood and drain dates,
`us_twt_irrigation_schedule.R` and `us_twt_merge_2010_2023.R`, which did not reproduce the
committed file. What each tower's file now rests on is under "Delta towers" below.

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

The helpers for this are in `fill_order.R`, base R only. `russell_split_phases.R`,
`salinas_build_events.R` and the three Delta builders source it from their own directory; a new
generator should do the same and use them rather than set these fields by hand:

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
| `us_bi1_build_events.R` | the stand's age (Paw U et al. 2018), so one stand for the run, already there at the start (`us_bi1_stand_ic.R`); the recorded 2020-06-04 mowing; about six cuttings a year (`delta-harvest-0010`); cutting dates read from the tower NDVI (Wang 2024 Fig. 3.1) and daily NEE (Hemes et al. 2019 Fig. S2) | the irrigation days and amounts, written as soil irrigation because the site record has the water coming from the ditches; the shared harvest lookup's routine P1 row for the cuttings (0.744 removed, nothing sent to litter) | |
| `us_bi2_build_events.R` | the site record: corn every year, UAN 118 kg N/ha once at planting, the 2019-09-11 harvest, silage, the dated winter flood windows; the 2019 and 2020 planting and fertilization days from Anthony and Silver 2021 Fig. 2 | the parcel's v5.0 planting and harvest days and planting leaf C where the record gives none; its summer irrigation days and amounts (v5.5), written as soil irrigation for the record's spud ditches; the US-Twt flood rule (69 mm every 7 d) that holds each winter flood; the corn silage row of `harvest_lookup_additions.csv` | |
| `us_twt_build_events.R` | Knox et al. 2016 for 2010-2015 and their medians for 2016; its rice harvest practice (straw left) and 2013-2015 fertilizer regime, carried into the 2017-2023 rice years; its disking and ring rolling, placed before every planting; the AmeriFlux WTD flood onsets and drains, 2010 to March 2017 | 2017-2023 dates for parcel 590073, and the 2022 grain crop as the product has it; the flood rate and interval (69 mm every 7 d) that holds each WTD flood; leaf C at the Knox plantings; the shared harvest lookup's routine R1 and G2 rows for the harvest fractions | |

The Delta builders tag events by their own rule, which is narrower than `fill_order.R`'s
definition (there, the monitoring product for the field and season counts as `published`):

- A value from the monitoring product is `imputed` where the site record has the operation but
  not its date or amount (US-Bi2 planting and harvest days and its summer irrigation, leaf C
  at the US-Bi2 and Knox plantings, US-Bi1 irrigation), and `published` only where no site
  record covers the season (US-Twt 2017-2023).
- A date read from a figure is `derived` when it dates an operation the record has (the UAN
  application on the fertilization line of Anthony and Silver 2021 Fig. 2, the US-Twt flood
  onsets in the WTD record) and `imputed` when it infers one the record does not date (the US-Bi1
  cuttings read from NDVI and NEE).
- An amount from a rule is `imputed` (the 69 mm flood rule at US-Twt and US-Bi2).
- An event's class is the weakest of what it rests on, in the order published, derived, assumed,
  imputed. So a US-Twt flood onset, a WTD date carrying the rule's 69 mm, is `imputed`, and the
  US-Bi1 2020-06-04 cutting, a recorded date with the lookup's P1 fractions (0.744 removed, from
  Holos and IPCC, and nothing to litter so the stand regrows), is `assumed`. Russell
  (`russell_split_phases.R`) tags its alfalfa cuttings `published`, or leaves them untagged, with
  0.85 removed; making the two agree is a follow-up for calibration#15.

### Harvest fractions

A Delta harvest takes its fractions from the site record when the record reports them. None of
the three does, so every harvest takes `lookup_harvest()` (`delta_inputs.R`): the routine
(non destructive) subclass row of the shared harvest lookup the monitoring inventory uses,
`traits/harvest/harvest_lookup.csv` v2 (built 2026-12-01 for inventory v6). The builders do not
hard-code a fraction.

| site | crop | row | removed, to litter above; removed, to litter below |
|---|---|---|---|
| US-Bi1 | alfalfa cuttings | P1 | 0.744, 0; 0, 0 |
| US-Bi2 | corn silage | `harvest_lookup_additions.csv`, `corn_silage` | 0.9, 0.1; 0, 1 |
| US-Twt | rice, every year but 2022 | R1 | 0.451, 0.549; 0, 1 |
| US-Twt | 2022 grain (G2) | G2 | 0.41, 0.59; 0, 1 |

The lookup has no corn silage row: its F16 row (0.837 removed) blends 17% grain and 83% silage.
The silage value it blends in, 0.90 removed (Sawyer and Mallarino 2012, from the lookup's own
source table `harvest_ca_overrides.csv`), is the one row of `harvest_lookup_additions.csv`, with
its source, until the shared lookup has a silage row.

The lookup is not on S3. Copy it from the inventory on SCC
(`/projectnb/dietzelab/ccmmf/management/inventory_v6/traits/harvest/harvest_lookup.csv`) to
`$PRODUCTS_INVENTORY/management/plant_traits/v2/harvest_lookup.csv`, or point `HARVEST_LOOKUP`
at it. `delta_inputs.R` pins its md5 (`b061eb7365cb1db1304036688b286283`) and stops on any
other file, so a rebuilt lookup cannot change the fractions unnoticed; move the pin only after
re-running the builders and diffing `runs/*/events.json`. The US-Bi1 stand is not in
`events.json` and does not read the lookup: if the P1 row's share removed changes, also re-derive
`SHOOTS` in `us_bi1_stand_ic.R` (the stubble that share leaves), re-run it for the stand files and
`stand_params.csv`, and update the root fractions in `runs/us_bi1/us_bi1_user_config.yaml`.

Harvests carry `harvest_lookup_row`, `harvest_fraction_source` and, at US-Bi1 and US-Bi2,
`harvest_fraction_note` for the fractions. The monitoring product's own harvest fractions come
from an earlier lookup and are not used.

## Delta towers

What each file rests on, event by event. Counts are the committed files, built from
cal-val-data develop 8f88e95 and member 1 of the monitoring product.

### US-Bi1, Bouldin alfalfa, parcel 328163, 2017-2023 (105 events)

| events | what | class |
|---|---|---|
| 39 cuttings | `us_bi1_cuttings.csv`, 6 a year and 3 in 2022, each the lookup's P1 row, 0.744 of the shoots removed and nothing to litter. 36 dated from the tower NDVI cycles in Wang 2024 (UC Berkeley PhD dissertation) Fig. 3.1, p. 52, to within about 3 to 5 days; 2017-04-23 and 2017-05-22 from the daily NEE in Hemes et al. 2019 Fig. S2a (accepted manuscript p. 45), which the NDVI record (from 2017-06-05) does not cover; 2020-06-04 recorded ("Mowed five days ago, baling today" on 2020-06-09, AmeriFlux BADM, `delta-harvest-0012`). The table's `note` column gives, for each date, the figure, panel and feature it is read from and how it was checked | 38 imputed, 1 assumed (2020-06-04) |
| 66 irrigation | the monitoring product's days and amounts (irrigation v5.5, `irr_ens_001`), 8 to 11 a year from 2017-05-13 to 2023-09-21, 114.68 to 121.89 mm each (93 to 129 cm a year), written as soil irrigation (method 1). The site record has the field irrigated mainly below the surface from the adjacent ditches, with sporadic flash floods (`delta-irrigation-0008`, `0009`), and no dates or amounts, so the product's method, canopy, is not used | imputed |

Why 2022 has three cuttings: after the 2022-07-06 fall the 2022 panel of Fig. 3.1 never regrows to
the 0.6 to 0.7 NDVI canopy that precedes every other cutting. It stays at about 0.30 to 0.45
through September (with a gap in the record in early to mid August), rises slowly to about 0.50
by mid October, and falls to about 0.35 to 0.40 in late October and again in late December. Neither
fall is from a regrown canopy, so no cutting is written; the late October one could be a late
cutting or the start of grazing. 2022 is also the only year of the run in which the tower's annual
NEE is a net source (+307.6 g C m-2, FLUXNET-1F, cal-val-data). The Fig. 3.1 dates were digitized
from the figure image in the organization#298 research and checked by eye against the figure, not
re-digitized; the two Hemes dates were rechecked by digitizing Fig. S2a.

Removed: the old file's 7 P1 plantings and 7 harvests (the product's six, 2018-2023, and a 2017
fill), which kept only the removed share (0.75) and so reached SIPNET as `harv 0.75 0 0.25 1`,
killing the stand every year; and the 2017-01-01 planting that replaced them (leaf C 0.00896323
kg C/m2, the median of the parcel's 6 P1 plantings), whose roots started at seedling scale, since
`write.events.SIPNET` builds every pool of a planting from its leaf C. Not written:
tillage (none), fertilization (none in the site record; the fertilization product's organic
amendments on P1 in some members, such as `ens_002` on 2020-11-15, are not used) and the winter
sheep grazing (`delta-grazing-0002`: no dates or stocking, and SIPNET has no grazing event).

**The stand.** The field had been in alfalfa about three years when the tower went in on
2016-08-12 (Paw U et al. 2018, Field Campaign Report, Appendix B, p. B-SI-8), so the run starts on
2017-01-01 with that stand, crowns and roots included, carried by the initial condition rather than
a planting (decided 2026-12-03 on calibration#19). `us_bi1_stand_ic.R` reads the 100 bare members
of the US-Bi1 initial condition, with no plant (calval_sa_inputs v0.4 `US-Bi1/IC` as of its
2026-11-30 update). It writes copies, the stand files, with the same plant pools in each member and
their soil C, soil N and soil moisture as they were:

| pool | kg C/m2 | basis |
|---|---|---|
| coarse root | 0.300 | crowns and taproots: Cela et al. 2013 Table 1, taproot plus crown biomass at 0-30 cm (lateral roots left out) times its C content in the four three year old irrigated fields: 102, 245, 362 and 422 g C/m2, median 304 |
| fine root | 0.100 | the roots split 75% coarse and 25% fine, decided 2026-12-03 on calibration#19 |
| wood (stem) | 0.054 | standing stubble after a cut, 90% of it, decided 2026-12-03 on calibration#19: the median Russell Ranch alfalfa cut, 3699 kg dry matter/ha (cal-val-data, 78 `alfalfa_dry_yield_kg_ha` records), with 74.4% of the shoots removed, leaves 1.27 Mg/ha, about 60 g C/m2 |
| leaf | 0.006 | the other 10% of the stubble, decided 2026-12-03 on calibration#19; LAI 0.265 with the alfalfa prior's median SLA (21.2 m2/kg) and 48% C |

Crowns and taproots go in coarse root, not wood, because a SIPNET harvest takes its aboveground
fraction from leaf and wood together, so crowns in wood would lose 74.4% at every cutting. The
total below ground, 0.4 kg C/m2, is of the same order as in Rains et al. 1981 (Proc. 11th
California Alfalfa Symposium, pp. 44-48), whose three year old Davis stand had perennial
structures above 6000 kg/ha, about 0.28 kg C/m2. Nothing checks the leaf: MODIS LAI for the
parcel covers only July 2016, at full canopy.

`write.config.SIPNET` takes wood and leaf C from the initial condition (LAI is leaf C times the
member's SLA) but not the root pools. It sets `plantWoodInit` to wood / (1 - `fineRootFrac` -
`coarseRootFrac`), with both fractions from its parameter file, and SIPNET uses them only to split
`plantWoodInit` at the start. That file is PEcAn.SIPNET's stock parameter file for the run's SIPNET
revision (`template.param_v2` for SIPNET 2, `template.param` in older PEcAn.SIPNET) unless the
settings name another as `model$default.param`. **A US-Bi1 run must therefore set `coarseRootFrac`
0.660793 and `fineRootFrac` 0.220264** (written to `stand_params.csv` next to the files), which give
`plantWoodInit` 454 g C/m2: 54 wood, 300 coarse root and 100 fine root. With the stock file's 0.2
each, the stand starts with 18 g C/m2 in each root pool. The fractions have to be set where the
run's SIPNET parameters are set, which this repository does not control yet: `magic-ensemble`
replaces `<model>` from the workflow manifest, so a `<default.param>` in `runs/template.xml` would
be dropped (top-level README, Known gaps). The files also carry the root pools, as
`coarse_root_carbon_content` and `fine_root_carbon_content`, to record the stand.
`AbvGrndWood` is the whole stubble, 0.060, because the v0.4 files count it as wood plus leaf.

The leaf may not reach SIPNET either. `write.config.SIPNET` sets `laiInit` to 0 when `fracLeafFall`
is above 0.5 and the start day is outside `leafOnDay` to `leafOffDay`. With the stock file's 1,
144 and 285, a 1 January start begins with no leaf unless the run's parameters say otherwise. The
stem and roots are not affected.

**A US-Bi1 run needs both: the stand files as its initial condition and the two root fractions.**
`events.json` has no planting, so a run on the bare files has no plant at all and nothing errors.
A file without `coarse_root_carbon_content` is a bare one. Where the stand files are on S3 is in the
calval_sa_inputs v0.4 README.

The stubble assumes 74.4% of the shoots removed at a cut, the same share the cuttings remove (the
lookup's P1 row).

### US-Bi2, Bouldin corn, parcel 565118, 2016-2023 (125 events)

| events | what | class |
|---|---|---|
| 8 plantings | one corn (F16) a year. 2019-05-01 and 2020-05-04 are read from the fertilization line of Anthony and Silver 2021 Fig. 2 (to within 1 to 2 days; UAN goes on at planting); 2019 also lies in the record's May-June (`delta-planting-0014`). The product has 2019-05-17 and 2020-04-05, the second a month before the application. The other years take the v5.0 day; the record gives only the year (`delta-planting-0012` to `0018`). The product labels 2016 G2; it is written as corn, assumed, to keep the field's continuous corn. Leaf C is the season's v5.0 F16 planting, 0.0041 to 0.0051 kg C/m2 (2016: the median of the parcel's 7, 0.00497966). Leaf C makes every planting imputed, the 2019 and 2020 dates being derived | 8 imputed |
| 8 fertilization | UAN, 118 kg N/ha (0.0118 kg N/m2, written as `nh4_n_kg_m2`; SIPNET adds NH4 and NO3 into one pool) on the planting day. The rate is published for 2017-2020 (`delta-fertilization-0013`, `0014`, Anthony and Silver 2021) and carried to 2016 and 2021-2023 | 2 derived, 6 imputed |
| 8 harvests | 2019-09-11 recorded (`delta-harvest-0016`; the paper delayed the 2019 harvest, so the product's 2019-10-03 is not ruled out); the other years the v5.0 day. Silage (`delta-harvest-0014`): 0.9 of the shoots removed, the rest and the roots to litter, the corn silage row of `harvest_lookup_additions.csv` (the record gives no fraction) | 1 assumed, 7 imputed |
| 26 irrigation | the monitoring product's (irrigation v5.5, `irr_ens_001`), 3 or 4 a year in June to October 2016-2023, 160.82 mm each, the product's days and amounts written as soil irrigation (decided 2026-12-17; the product has them as canopy). All fall between the year's planting and harvest except 2019-09-20, nine days after the record's 2019-09-11 harvest but inside the product's own season (harvest 2019-10-03). The record has the field irrigated through spud ditches every season (`delta-irrigation-0003` to `0007`) but gives no dates or amounts, so these stand in for it | imputed |
| 75 flood events | every winter flood the record dates, held by the US-Twt rule, 69 mm every 7 d from the first day of the window to its last, `method: "soil"`, "Flood irrigation" in the note: `delta-flooding-0012`, 2017-12-01 to 2018-02-28, a reported duration (Hemes et al. 2019), 13 events, 897 mm; `0013`, 2018-11-01 to 2019-03-31, and `0014`, 2020-11-01 to 2021-03-31, the field's November-March regime (Anthony and Silver 2024 Table 1) after that year's corn, 22 events and 1518 mm each; `0009`, whose December 2019 window dates only the onset, held from 2019-12-01 to 2020-03-31, the 31 March drain of the other recorded winters that run to spring (`0013`, `0014`; decided 2026-11-08), 18 events, 1242 mm. The record gives no onset date, drain or depth for any of them | imputed |

Water follows the 2026-12-17 decision, which replaces that of 2026-07-16 (made on irrigation v1.1,
which had events only in 2021 and 2022): the field is irrigated every growing season, through the
spud ditches the record names without dates, so the product's v5.5 days and amounts go on every year
as soil irrigation. SIPNET does not draw water up from a water table, so the winter floods stay as
well. The winters the record does not date (2016-17,
2021-22 and 2022-23, and the undated autumn flooding of `delta-flooding-0008`) have no flood events.

Removed: the product's 2019 G6 cycle (planted 2019-02-05, harvested 2019-05-22 with the corn's
fractions five days after the corn went in, while the field was flooded and anoxic until mid
March 2019); the 9 fertilization events built from the fertilization product (8 rows and a 2017
fill, 172 to 343 kg N/ha a year in member 1, 343 in 2019). Not written: the product's tillage
(v5.0 has 7 detections, 2017-2023); the record's
2019 tillage and disking (`delta-tillage-0003`, May-June; `0004`, September-October) and
2020-06-09 furrowing (`delta-furrowing-0001`), whose dates and intensities are not resolved.

**Flooding in the runs.** Every run gets the same SIPNET flags, `FLOODING` and `ANAEROBIC`
included, whether or not the site floods. With `FLOODING` on, SIPNET drains each day only
`waterDrainFrac` of the soil water above holding capacity, so a high value drains freely and a low
one holds the water up. A field floods by lowering `waterDrainFrac` while it is flooded and
restoring it when it drains, with a stop and restart between the segments, so no field stays
flooded longer than the real one; the same applies to the ensembles. Each flooded segment starts
on the day its flood starts and ends on the day it drains, rice growing seasons and winter floods
alike, not at planting and harvest (decided 2026-12-03 on calibration#19): the floods do not
follow the crop calendar. At US-Twt the WTD record shows each 2010-2016 growing-season flood
starting 32 to 67 d after planting and draining 30 to 48 d before harvest, as Knox et al. (2016)
report (45 to 60 d after planting, 30 to 45 d before harvest); its winter floods and US-Bi2's
fall between harvest and the next planting. The flood dates are the ones the flood events here
are built from:

| site | flood dates | source |
|---|---|---|
| US-Twt, 2010 to early 2017 | each flood's onset and drain, 7 growing-season and 8 winter floods (the first in place on 2010-01-01, so 14 onsets) | `us_twt_wtd_water_dates.csv`, from the AmeriFlux WTD record |
| US-Twt, 2017-2023 | the monitoring product's flood applications (irrigation v5.5), from 2017-05-10; the product gives applications, not an onset or a drain | monitoring product |
| US-Bi2 | the record's four dated winter flood windows, `delta-flooding-0012`, `0013`, `0009`, `0014`, from each window's first day to its last (the record gives no onset or drain; `0009`'s 31 March end is the 2026-11-08 decision, above) | site record |
| US-Bi1 | none: the record's flash floods (`delta-irrigation-0008`, `0009`) have no dates | |

The events here stand in for the water only. That run setup is not in this repository yet: the
workflow manifest sets the model options that SIPNET receives, and `runs/template.xml` only
records them.

Open: for US-Twt 2017-2023 the segments need a start and an end, which the product's applications
do not give. In irrigation v5.5 each rice season's applications come 6 to 14 d apart (21 d once,
2023-11-04 to 2023-11-25), starting 10 d before to 7 d after planting and ending 1 to 33 d before
harvest, with none in winter and none in 2022, the G2 year. In 2017 the first application, 2017-05-10,
comes 3 d before the carried ring rolling (2017-05-13), so a segment that starts at the first
application floods the field through that tillage: it has to start after the tillage or accept
the overlap. In 2018-2023 the carried tillage comes before each season's first application.

### US-Twt, Twitchell rice, parcel 590073, 2010-2023 (401 events)

| events | what | class |
|---|---|---|
| 2010-2015 plantings, harvests, fertilization | Knox et al. 2016 Table 1 through the cal-val-data rows; a reported window takes its first day. Leaf C at planting is the median of the parcel's 5 R1 plantings in the monitoring product, 0.02455947 kg C/m2. Harvests take the lookup's R1 row, 0.451 removed and 0.549 to litter above ground, roots to litter: grain removed, straw chopped and left (the 2014 residue treatment is not reported); the fractions come from the lookup, not from Knox. Fertilization N is computed from the reported rate (lb/ac) and the product grade's %N. Every event notes its Knox row | plantings imputed (leaf C from the monitoring product), harvests assumed (fractions from the lookup), fertilization derived (N from rate and grade) |
| 2016 planting, harvest, fertilization | no record: the medians of the Knox years (2016-04-18, 2016-10-06; 100 lb/ac of 15-15-15 on 2016-05-30, the 2013-2015 regime). Tagged `imputed` (was `assumed`) | imputed |
| 2017-2023 plantings, harvests, fertilization | dates from the monitoring product (planting and harvest v1.0); 2017, which those products lack, takes the median day of its other R1 years, with leaf C 0.02455947 kg C/m2. Where Knox report a practice for the rice it carries into the years they do not cover, instead of the product's values: every rice harvest takes the lookup's R1 row as in the Knox years (the product has 0.8, 0, 0.2, 1), and every rice year gets one application of the 2013-2015 regime, 100 lb/ac of 15-15-15 (16.8 kg N/ha) on its median day, 30 or 31 May (the product has 125 to 153 kg N/ha). The product's R1 applications are not used, including member 1's organic one on 2018-02-02 (0.44 kg C/m2, 186 kg N/ha organic N). 2022, which the product has as G2, keeps its harvest date with the lookup's G2 row (0.41, 0, 0.59, 1; the product has 0.8, 0, 0.2, 1) and its one application (115 kg N/ha mineral N) | plantings 6 published, 1 imputed (2017); harvests 7 imputed (Knox's practice carried, 2017 also dated by the median; 2022 the lookup's G2 row); fertilization 6 imputed, 1 published (2022) |
| 14 flood onsets | dated from the AmeriFlux US-Twt BASE-BADM 7-5 water table record, `us_twt_wtd_water_dates.csv`: 7 growing season and 7 winter onsets, 2010-06-15 to 2016-11-17. The date is derived but the 69 mm is the rule's, so each onset is imputed and its `source` names both | imputed |
| 179 flood repeats | each WTD flood held from its onset (or, for the winter flood in place on 2010-01-01, from the first day) to its WTD drain by 69 mm every 7 d, the median amount (68.78 mm in irrigation v5.5, rounded) and modal interval of the product's 129 flood events for the parcel in 2017-2023 (70 mm, from the mean, before 2026-11-08). The 2016-11-17 winter flood now runs to its drain on 2017-03-11 (17 events) instead of stopping at 2016-12-31 (7) | imputed |
| 135 monitoring irrigation | the product's irrigation v5.5 (`irr_ens_001`), 2017-05-10 to 2023-11-25: 129 flood events of 64.84 to 76.30 mm, written as soil irrigation, and the 6 canopy events of 155.53 mm in 2022, when the product has G2, which stay canopy. v5.5 calls every rice season application flood, so none is read as flood from canopy (v1.1 had four such in 2017) | published |
| 28 tillage | Knox's disking (`delta-tillage-0001`, tillage_eff 0.5) and ring rolling (`delta-tillage-0002`, 0.2) at 21 and 7 d before every planting, the monitoring years included (decided 2026-08-29, literature first). Ring rolling in 2017-2023 cited `delta-tillage-0001` before. In 2010-2015 Knox reports the operations and only the offsets are assumed; in 2016-2023 the practice is carried from Knox 2010-2015 into years no site record covers and dated from that year's imputed or monitoring planting, carried because Knox describe it as the usual practice (decided 2026-12-03, below) | 12 assumed (2010-2015), 16 imputed (2016-2023) |

Leaf C backfilled from the monitoring product is a median, less swayed by one odd year than a
mean: the US-Twt 2017 fill is 0.02455947 kg C/m2, where the mean gave 0.02618692. The flood rule
moved to the median too: 69.46 mm (irrigation v1.1), which rounds to
69 mm where the mean (69.65 mm) gave 70, so every rule flood event at US-Twt and US-Bi2 is 69 mm.

**US-Twt from 2017, settled 2026-11-17.** For both the fertilization rate and the harvest
practice, a value the paper reports carries into the years it does not cover; the monitoring
product comes in only for what the paper never reports (here the dates, and the 2022 grain crop).
The harvest practice carried is the straw left; Knox give no removal fraction, so its fractions
are now the lookup's R1 row (Harvest fractions, above).
That settles the 0.8 removal, the 125 to 153 kg N/ha, the 2018-02-02 organic application and the
2017 fill. The 2017 canopy water of irrigation v1.1 is read as the rice flood; v5.5 has none.
The rule does not cover tillage (below).

All flood water is `method: "soil"` (SIPNET method 1), with "Flood irrigation" in the note:
SIPNET's flood method (2) is a placeholder the build in use rejects, and `write.events.SIPNET`
writes anything but `soil` as canopy irrigation (method 0), which evaporates part of each
application at once. Ponding comes from the run's flood setup ("Flooding in the runs", above).

`us_twt_wtd_water_dates.csv` holds the flood onsets and drains derived on 2026-08-20 from the
AmeriFlux US-Twt BASE-BADM 7-5 WTD series (commits f9202d5 and c543f9a): an onset is the first of
14 consecutive observed days with the water table at or above the surface, short breaks of up to
7 days merged; a drain is the first observed day back below it. Its notes are those commits'
per-event notes. The 2017-03-11 drain was not written then, as it fell after the 2010-2016 window;
it is the onset plus the 114 flooded days that note gives. The derivation itself, and the BADM
data, are not in this repository: **re-deriving the table from `AMF_US-Twt_BASE-BADM` is a
follow-up.**

The monitoring product does record tillage for this parcel (tillage v1.0 has 5 NDTI detections
in 2018-2022, v5.0 has 6 in 2017-2022), although the 2026-08-29 merge said it records none.
Knox's pattern is carried forward instead, as decided then, 2022 included, although the product
has a G2 grain crop that year and Knox describes only rice. 2016-2023 carry Knox's disking and
ring rolling before every planting, 2022 included (16 events), not the detections (decided
2026-12-03 on calibration#19): Knox describe them as the usual practice, so the missing years
take it. 2022 keeps them although the product has wheat (G2) that year: a wheat seedbed is also
disked and rolled, so the one rule holds every year.

## Notes

- The monitoring product's planting and harvest v1.0 do not cover parcel 590073 before 2017;
  their 2016 export is truncated at `site_id` 99999. That is why US-Twt 2010-2016 is built
  from the literature instead.
- `validate_events_json` needs `jsonvalidate` installed or it silently returns `NA` rather
  than validating, and it needs `events_schema_v0.1.1`, which not every PEcAn install ships:
  one with only v0.1.0 logs an ERROR for every file here, the old ones included, and
  `write.events.SIPNET` carries on. The three Delta files validate against v0.1.1 from the PEcAn
  source (`modules/data.land/inst/events_schema_v0.1.1.json`).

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
| `calval_sa_inputs/vN.M` | staged IC / met / events for the SA runs | **`v0.4`** (generated 2026-10-22, updated in place 2026-11-30) | **output** -- where the results get published |

So `v0.4` is the latest *staged run inputs*, not a monitoring product version, and it is
downstream of everything here: `management/` -> these scripts -> `runs/*/events.json` ->
`calval_sa_inputs/v0.4/<site>/`. Bumping `calval_sa_inputs` does not change what to pull, and
the product versions below are unrelated to it. Its `US-Bi1/IC` was bare at the 2026-11-30
update (see "The stand" above). The v0.4 README on S3 describes what it holds, including where the
US-Bi1 stand files are.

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
| planting | `v1.0`; `v5.0` for US-Bi2 | `v2.0` |
| harvest | `v1.0`; `v5.0` for US-Bi2 | `v2.0`, `beta` |
| irrigation | `v5.5` (the Geo release, not on S3) | `v1.0`, `v1.1`, `v2.0`, `v5.0` on S3 |
| tillage | `v1.0` | `v5.0` |
| fertilization | `v1.0` | `v2.0` |
| harvest lookup | `v2`, md5 pinned in `delta_inputs.R` (the inventory v6 traits on SCC, not on S3) | the August 2026 lookup at `management/plant_traits/harvest_lookup.csv` |

These match the `source` strings recorded in each event, so an events.json says which
version produced it. US-Bi2 reads planting and harvest `v5.0` (pinned in `pull_inputs.sh`; the builder reads v5.0's schema), which has the
2017 season `v1.0` lacks. A newer version is not a drop-in replacement: for parcel 565118,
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
| none: irrigation v5.5 is on Geo, `/projectnb/dietzelab/ccmmf/management/inventory_v5.5/irrigation_event_files_v5.5/irrigation_all/` | `$PRODUCTS_INVENTORY/management/irrigation/v5.5/`, or that Geo directory itself through `IRRIGATION_DIR` | `extract_parcel_csvs.R` |
| `management/planting/v5.0/`, `management/harvest/v5.0/` | `$PRODUCTS_INVENTORY/management/{planting,harvest}/v5.0/` | `us_bi2_build_events.R` |
| `management/tillage/v1.0/` | `$PRODUCTS_INVENTORY/management/tillage/v1.0/` | none of the builders; kept for checking the US-Twt tillage |
| `management/fertilization/v1.0/` | `$EVENT_OUTPUT_DIR/fertilization.parquet/` | `us_twt_build_events.R` |
| none: harvest lookup v2 is on SCC, `/projectnb/dietzelab/ccmmf/management/inventory_v6/traits/harvest/harvest_lookup.csv` | `$PRODUCTS_INVENTORY/management/plant_traits/v2/harvest_lookup.csv`, or that SCC file itself through `HARVEST_LOOKUP` | `lookup_harvest()` in `delta_inputs.R`, for the US-Bi1 and US-Twt builders (US-Bi2 reads `harvest_lookup_additions.csv`) |

Fertilization is Hive-partitioned by `event_member_id`; it is opened as an Arrow dataset, so
the local name `fertilization.parquet` is a directory, not a file.

An irrigation release on S3 is 121 shards totalling roughly 4 GB, so only the shards that can
hold the requested parcels are fetched. The pinned v5.5 is not on S3 and is not pulled.

### Full run, from nothing

```bash
export CCMMF_BASE=/path/to/scratch
tools/event_prep/pull_inputs.sh                 # the three Delta parcels, under 1.7 GB (no irrigation)
# irrigation v5.5 is on Geo only: there, point the extract at the release; elsewhere copy the
# three parcels' rows into $CCMMF_BASE/ccmmf/products/inventory/management/irrigation/v5.5/
export IRRIGATION_DIR=/projectnb/dietzelab/ccmmf/management/inventory_v5.5/irrigation_event_files_v5.5/irrigation_all
# the harvest lookup v2 is on SCC only: there, point HARVEST_LOOKUP at it; elsewhere copy it to
# $CCMMF_BASE/ccmmf/products/inventory/management/plant_traits/v2/harvest_lookup.csv and leave it unset
export HARVEST_LOOKUP=/projectnb/dietzelab/ccmmf/management/inventory_v6/traits/harvest/harvest_lookup.csv
Rscript tools/event_prep/extract_parcel_csvs.R us_bi1 328163
Rscript tools/event_prep/extract_parcel_csvs.R us_bi2 565118
Rscript tools/event_prep/extract_parcel_csvs.R us_twt 590073
Rscript tools/event_prep/us_bi1_build_events.R ../cal-val-data/data/managements.csv runs/us_bi1/events.json
Rscript tools/event_prep/us_bi2_build_events.R ../cal-val-data/data/managements.csv runs/us_bi2/events.json
Rscript tools/event_prep/us_twt_build_events.R ../cal-val-data/data/managements.csv runs/us_twt/events.json
```

Run from an empty `CCMMF_BASE` on a laptop (pulled 2026-11-07, with the three parcels' irrigation
v5.5 rows copied from Geo on 2026-12-15 and harvest lookup v2, md5
`b061eb7365cb1db1304036688b286283`, copied from SCC) with cal-val-data develop 8f88e95, this
reproduces the three committed files byte for byte. The old chain did not: its US-Twt
steps never met (the monitoring build is labelled `us_twt`, the literature build `US-Twt`) and
its WTD dates were a hand edit.

### Gotchas

- **Irrigation shard names are nominal ranges and they overlap.** Twelve shards have a name
  bracketing parcel 328163. A parcel inside a shard's named range is not necessarily in that
  shard: `241361_602889.parquet` covers 565118 by name but holds none of its rows. Pull every
  matching shard and filter on `parcel_id`, which is what these scripts do.
- **Column types are not stable across the per-year files.** `site_id` is `int32` in planting
  and `string` in harvest, and `date` is `character` in `planting_statewide_2016` but `Date`
  from 2018 on. Stacking those with `rbind` silently yields `NA` dates rather than an error,
  so `extract_parcel_csvs.R` normalises both to character per file first.
- **Planting and harvest v1.0 have no 2017.** That is why US-Twt fills a 2017 cycle from the
  median day of year of its other years. v5.0 has 2017 (2017-05-05 and 2017-11-08 for US-Twt);
  US-Bi2 takes it from there.
- **v5.0 keys rows on `parcel_id` and calls the crop `crop_code`**, where v1.0 has `site_id` and
  `code` or `CLASS_SUBCLASS`, so `extract_parcel_csvs.R` reads only v1.0; `us_bi2_build_events.R`
  reads v5.0 itself (`v5_parcel_rows()` in `delta_inputs.R`).
- **Irrigation v5.5 replaces v1.1** (2026-12-15) because v1.1 gives US-Bi1 only 14 to 71 cm a
  year in one to five pulses of 142.86 mm, against v5.5's 93 to 129 cm, which is close to the 77 to
  108 cm David's Bouldin runs used. v5.0 had no rows for parcel 565118; v5.5 has all three
  parcels, 20 members each. `extract_parcel_csvs.R` writes the release into an
  `irrigation_version` column of `own_irrigation.csv`, and the builders take each event's
  `source` from it, so a CSV extracted from another release cannot be written under the wrong name.
- The fertilization product has rows for US-Bi1 (an F16 application in 2016, and organic
  amendments on P1 in some members from 2020); the US-Bi1 and US-Bi2 builders use none of it.
