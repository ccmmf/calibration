#!/usr/bin/env Rscript
# Build the US-Bi1 (Bouldin alfalfa, parcel 328163) events.json, 2017-2023: one alfalfa stand
# for the whole run, cut about six times a year, irrigated on the monitoring product's days.
#
# usage: us_bi1_build_events.R <managements.csv> <out.json> [member]
#   managements.csv: cal-val-data data/managements.csv (develop), the site record
#   member: the monitoring product's irrigation member, irr_ens_NNN (1 by default)
# Reads $CCMMF_WORK/us_bi1_events/own_irrigation.csv (extract_parcel_csvs.R us_bi1 328163),
# us_bi1_cuttings.csv next to this script and the shared harvest lookup (HARVEST_LOOKUP, README).
#
# The monitoring product plants P1 every spring and harvests it once a year with only
# frac_above_removed (0.75), which write.events.SIPNET completes as 0.75 0 0.25 1: the stand
# is killed and replanted every year. The field was one stand that had been in alfalfa about
# three years when the tower went in on 2016-08-12 (Paw U et al. 2018), cut about six times a
# year (delta-harvest-0010). So: no planting, since the stand is already there at the start in
# the initial condition (us_bi1_stand_ic.R), and cuttings that leave the stubble and roots alive.

script_file <- gsub("~+~", " ", sub("^--file=", "", grep("^--file=", commandArgs(trailingOnly = FALSE), value = TRUE)),
                    fixed = TRUE)
here <- if (length(script_file)) dirname(script_file) else "tools/event_prep"
source(file.path(here, "fill_order.R"))
source(file.path(here, "delta_inputs.R"))

args <- builder_args("us_bi1_build_events.R <managements.csv> <out.json> [member]")
LABEL <- "us_bi1"; SITE <- "US-Bi1"; PARCEL <- 328163L; CROP <- "P1"
RUN_START <- "2017-01-01"; RUN_END <- "2023-12-31"

# The site record gives no removal fraction for the cuttings, so they take the shared harvest
# lookup's routine P1 row: its share of the shoots removed, nothing to litter, the stubble and roots
# left alive so the stand regrows. The stubble in the initial condition (us_bi1_stand_ic.R) is the
# same row's share left standing after a cut.
CUT <- lookup_harvest(CROP)
CUT_NOTE <- sprintf(paste("Alfalfa cutting: the site record gives no removal fraction, so the fractions",
                          "are the routine %s row of the shared harvest lookup %s (%s). The stubble and roots stay alive",
                          "so the stand regrows."), CROP, HARVEST_LOOKUP_VERSION, fractions_text(CUT))
WANG <- "Wang 2024, UC Berkeley PhD dissertation, Fig. 3.1 (US-Bi1 tower NDVI)"
HEMES <- "10.1016/j.agrformet.2019.01.017 (Hemes et al. 2019), Fig. S2 (daily NEE)"
BADM <- "10.17190/AMF/1480317 (AmeriFlux US-Bi1 BADM); cal-val-data delta-harvest-0012"

## ------------------------------------------------------------- site record
rec <- site_record(args$managements, c("delta-harvest-0010", "delta-harvest-0012", "delta-grazing-0002",
                                       "delta-irrigation-0008", "delta-irrigation-0009"))
stopifnot(rec["delta-harvest-0012", "sites.name"] == SITE,
          substr(rec["delta-harvest-0012", "min_date"], 1, 10) == "2020-06-04",
          rec["delta-harvest-0012", "reported_material"] == "mowing",
          grepl("six cuttings per year", rec["delta-harvest-0010", "notes"]),
          rec["delta-grazing-0002", "reported_material"] == "sheep grazing")

## ------------------------------------------------------------- the stand
# No planting. The stand went in about 2013 (Paw U et al. 2018, Field Campaign Report, Appendix B,
# p. B-SI-8), so the run starts with a three year old stand, crowns and roots included, and the
# initial condition carries it (us_bi1_stand_ic.R; decided 2026-12-03 on calibration#19). A
# planting cannot: write.events.SIPNET builds every pool of a planting from its leaf C, which gives
# seedling roots, and a planting here would add that seedling on top of the stand.
events <- list()

## ------------------------------------------------------------- cuttings
cuts <- read.csv(file.path(here, "us_bi1_cuttings.csv"), colClasses = "character")
stopifnot(identical(names(cuts), c("date", "basis", "note")), all(nzchar(cuts$note)),
          !anyDuplicated(cuts$date), all(cuts$date >= RUN_START & cuts$date <= RUN_END),
          all(cuts$basis %in% c("wang2024_ndvi", "hemes2019_nee", "badm_mowing")),
          identical(cuts$date[cuts$basis == "badm_mowing"], substr(rec["delta-harvest-0012", "min_date"], 1, 10)))
for (i in seq_len(nrow(cuts))) {
  d <- cuts$date[i]
  e <- c(list(event_type = "harvest", date = d, crop_display = "Alfalfa"), CUT,
         list(harvest_fraction_note = CUT_NOTE))
  events[[length(events) + 1L]] <- switch(cuts$basis[i],
    badm_mowing = set_provenance(e, "assumed", source = BADM, note = paste(
      "The date is recorded: mowing the site record fixes from 'Mowed five days ago, baling today' on",
      "2020-06-09. The fractions are the shared lookup's P1 row (harvest_fraction_note), so the event",
      "is assumed.", cuts$note[i])),
    hemes2019_nee = set_provenance(e, "imputed", source = HEMES, note = paste(
      "No record dates this cutting; dated from the jump in daily NEE in Hemes et al. 2019 Fig. S2,",
      "so the event is imputed. The site record gives about six cuttings a year (delta-harvest-0010).",
      cuts$note[i])),
    wang2024_ndvi = set_provenance(e, "imputed", source = WANG, note = paste(
      "No record dates this cutting; dated from the fall in the tower NDVI cycle in Wang 2024",
      "Fig. 3.1, to within about 3 to 5 days, so the event is imputed. The site record gives about six",
      "cuttings a year (delta-harvest-0010).", cuts$note[i])))
}

## ------------------------------------------------------------- irrigation
# The site record (delta-irrigation-0008, 0009) has the field irrigated mainly below the surface
# from the adjacent ditches, with sporadic flash floods, but gives no dates or amounts, so the
# product's events fill them. Its method, canopy, is not used: water that comes up from below or
# floods the field goes on as soil irrigation (method 1), as every flood does at the Delta sites.
irr <- irrigation_member_rows(parcel_csv(LABEL, "irrigation"), args$irrigation_member, RUN_START, RUN_END)
for (i in seq_len(nrow(irr))) {
  r <- irr[i, ]
  events[[length(events) + 1L]] <- set_provenance(list(
    event_type = "irrigation", date = r$date, amount_mm = round(as.numeric(r$amount_mm), 4), method = "soil"),
    "imputed", source = irrigation_source(irr, args$irrigation_member),
    note = paste(
      sprintf("Date and amount from the monitoring product for this parcel, which gives the method as %s.", r$method),
      "The site record (delta-irrigation-0008, 0009) has the field irrigated mainly below the surface",
      "from the adjacent ditches, with sporadic flash floods, and gives no dates or amounts, so the",
      "water goes on as soil irrigation (method 1), not canopy."))
}

## ------------------------------------------------------------- write
write_events(SITE, list(
  parcel_id = PARCEL, crop = CROP, irrigation_member = args$irrigation_member,
  generator = "tools/event_prep/us_bi1_build_events.R",
  note = paste(
    "One alfalfa stand for the whole run. It is already there at the start, carried by the initial",
    "condition (tools/event_prep/us_bi1_stand_ic.R), so there is no planting, and the",
    sprintf("%d cuttings each remove %s of the shoots (the shared harvest lookup's %s row) and leave",
            nrow(cuts), CUT$frac_above_removed_0to1, CUT$harvest_lookup_row),
    "the stubble and roots alive.",
    "Cutting dates are read from the tower NDVI (Wang 2024 Fig. 3.1) and daily NEE (Hemes et al.",
    "2019 Fig. S2), except the recorded 2020-06-04 mowing. No tillage and no fertilization: the",
    "stand is not tilled and the site record gives no fertilizer. Winter sheep grazing",
    "(delta-grazing-0002) is left out: the record has no dates or stocking and SIPNET has no",
    "grazing event. Irrigation is on the monitoring product's days and amounts, as soil irrigation,",
    "since the site record has the water coming from the ditches. See tools/event_prep/README.md.")),
  events, args$out)
