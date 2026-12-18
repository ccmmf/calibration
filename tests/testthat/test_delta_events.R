# The Delta tower events.json files (runs/us_bi1, us_bi2, us_twt) and what SIPNET gets from them.
# The files and the tables their builders read live outside the package, so they are read from
# the source tree; R CMD check runs the tests elsewhere and skips this file.
root <- testthat::test_path("..", "..")
skip_if_not(file.exists(file.path(root, "runs", "us_twt", "events.json")), "runs/ is not in this tree")
source(file.path(root, "tools", "event_prep", "fill_order.R"), local = TRUE)

read_events <- function(site) jsonlite::fromJSON(file.path(root, "runs", site, "events.json"), simplifyDataFrame = FALSE)
of_type <- function(ev, t) Filter(function(e) identical(e$event_type, t), ev)
dates <- function(ev) vapply(ev, `[[`, "", "date")
field <- function(ev, f) vapply(ev, function(e) if (is.null(e[[f]])) NA_character_ else as.character(e[[f]]), "")

# events.in as PEcAn.SIPNET::write.events.SIPNET writes it, split into fields
sipnet_lines <- function(site) {
  skip_if_not_installed("PEcAn.SIPNET")
  old <- PEcAn.logger::logger.setLevel("OFF")
  withr::defer(PEcAn.logger::logger.setLevel(old), envir = parent.frame())
  dir <- withr::local_tempdir(.local_envir = parent.frame())
  PEcAn.SIPNET::write.events.SIPNET(file.path(root, "runs", site, "events.json"), dir)
  f <- list.files(dir, pattern = "^events-.*\\.in$", full.names = TRUE)
  lapply(strsplit(trimws(readLines(f)), "[[:space:]]+"), function(x)
    list(year = as.integer(x[1]), doy = as.integer(x[2]), type = x[3], values = as.numeric(x[-(1:3)])))
}
lines_of <- function(ln, type) Filter(function(l) l$type == type, ln)

test_that("every Delta event says where it came from and stays in its run window", {
  for (site in c("us_bi1", "us_bi2", "us_twt")) {
    doc <- read_events(site)
    cfg <- readLines(file.path(root, "runs", site, paste0(site, "_user_config.yaml")))
    window <- sub('.*"(.*)".*', "\\1", grep("^(start|end)_date:", cfg, value = TRUE))
    expect_equal(doc$pecan_events_version, "0.1.1")
    expect_true(all(dates(doc$events) >= window[1] & dates(doc$events) <= window[2]), info = site)
    expect_true(all(field(doc$events, "provenance_class") %in% PROVENANCE_CLASSES), info = site)
    expect_true(all(nzchar(field(doc$events, "source"))), info = site)
    notes <- field(doc$events, "provenance_note")
    expect_false(anyNA(notes) || !all(nzchar(notes)), info = site)
    expect_no_error(check_harvest_fractions(doc$events))
  }
})

test_that("US-Bi1 is one alfalfa stand: no planting and 39 cuttings that leave it alive", {
  ev <- read_events("us_bi1")$events
  # the stand is in the initial condition (us_bi1_stand_ic.R); a planting would add a seedling to it
  expect_length(of_type(ev, "planting"), 0L)
  cuts <- read.csv(file.path(root, "tools", "event_prep", "us_bi1_cuttings.csv"), colClasses = "character")
  # every date says what it is read from
  expect_equal(names(cuts), c("date", "basis", "note"))
  expect_true(all(nchar(cuts$note) > 40))
  expect_equal(dates(of_type(ev, "harvest")), cuts$date)
  expect_equal(nrow(cuts), 39L)
  expect_equal(as.vector(table(substr(cuts$date, 1, 4))), c(6L, 6L, 6L, 6L, 6L, 3L, 6L))
  # the recorded mowing has a published date but the lookup's fractions, so it is assumed
  cls <- setNames(field(of_type(ev, "harvest"), "provenance_class"), dates(of_type(ev, "harvest")))
  expect_equal(unname(cls[names(cls) == "2020-06-04"]), "assumed")
  expect_true(all(cls[names(cls) != "2020-06-04"] == "imputed"))
  expect_length(c(of_type(ev, "tillage"), of_type(ev, "fertilization")), 0L)
  # the water comes up from the ditches, so the product's irrigation goes on as soil, not canopy
  irr <- of_type(ev, "irrigation")
  # irrigation v5.5, irr_ens_001: 8 to 11 applications a year, about 93 to 129 cm
  expect_length(irr, 66L)
  expect_true(all(table(substr(dates(irr), 1, 4)) %in% 8:11))
  expect_true(all(field(irr, "method") == "soil"))

  ln <- sipnet_lines("us_bi1")
  expect_true(all(vapply(lines_of(ln, "irrig"), function(l) l$values[2], 0) == 1))
  expect_length(lines_of(ln, "plant"), 0L)
  harv <- lines_of(ln, "harv")
  expect_length(harv, 39L)
  # the shared harvest lookup v2's routine P1 row: 0.744 of the shoots removed
  for (h in harv) expect_equal(h$values, c(0.744, 0, 0, 0))
  expect_true(all(field(of_type(ev, "harvest"), "harvest_lookup_row") == "P1 (harvest lookup v2)"))
  # nothing goes to litter: a non-zero third or fourth field would end the stand
  expect_false(any(vapply(harv, function(h) any(h$values[3:4] != 0), TRUE)))
})

test_that("us_bi1_stand_ic.R puts the stand in every member and SIPNET starts it with the right pools", {
  skip_if_not_installed("ncdf4")
  ic <- withr::local_tempdir()
  out <- withr::local_tempdir()
  # bare members with no plant, as calval_sa_inputs v0.4 US-Bi1/IC had them as of its 2026-11-30
  # update, each with its own soil
  for (m in 1:100) {
    time <- ncdf4::ncdim_def("time", "days since 2017-01-01", 0)
    vars <- lapply(c("LAI", "AbvGrndWood", "leaf_carbon_content", "wood_carbon_content",
                     "soil_organic_carbon_content"), ncdf4::ncvar_def, units = "", dim = list(time))
    nc <- ncdf4::nc_create(file.path(ic, sprintf("IC_site_US-Bi1_%d.nc", m)), vars)
    for (v in vars) ncdf4::ncvar_put(nc, v, if (v$name == "soil_organic_carbon_content") m else 0)
    ncdf4::nc_close(nc)
  }
  status <- system2(file.path(R.home("bin"), "Rscript"),
                    c(file.path(root, "tools", "event_prep", "us_bi1_stand_ic.R"), ic, out),
                    stdout = FALSE, stderr = FALSE)
  expect_equal(status, 0L)
  read_nc <- function(f) {
    nc <- ncdf4::nc_open(f)
    on.exit(ncdf4::nc_close(nc))
    vapply(names(nc$var), function(v) as.numeric(ncdf4::ncvar_get(nc, v)), 0)
  }
  got <- lapply(file.path(out, sprintf("IC_site_US-Bi1_%d.nc", 1:100)), read_nc)
  for (m in 1:100) {
    expect_equal(got[[m]][c("leaf_carbon_content", "wood_carbon_content", "AbvGrndWood",
                            "coarse_root_carbon_content", "fine_root_carbon_content")],
                 c(leaf_carbon_content = 0.006, wood_carbon_content = 0.054, AbvGrndWood = 0.06,
                   coarse_root_carbon_content = 0.3, fine_root_carbon_content = 0.1),
                 tolerance = 1e-6)  # the variables are single precision
    expect_equal(got[[m]][["soil_organic_carbon_content"]], m)
  }
  # the input is left as it was
  expect_equal(read_nc(file.path(ic, "IC_site_US-Bi1_1.nc"))[["wood_carbon_content"]], 0)
  # out_dir written as another path to ic_dir is refused and ic_dir stays as it was
  bare <- tools::md5sum(list.files(ic, full.names = TRUE))
  status <- suppressWarnings(system2(file.path(R.home("bin"), "Rscript"),
                    c(file.path(root, "tools", "event_prep", "us_bi1_stand_ic.R"), ic, file.path(ic, ".")),
                    stdout = FALSE, stderr = FALSE))
  expect_false(identical(status, 0L))
  expect_identical(tools::md5sum(names(bare)), bare)
  # a member that already has a plant is not this input, so the script stops
  nc <- ncdf4::nc_open(file.path(ic, "IC_site_US-Bi1_7.nc"), write = TRUE)
  ncdf4::ncvar_put(nc, "wood_carbon_content", 0.2)
  ncdf4::nc_close(nc)
  status <- suppressWarnings(system2(file.path(R.home("bin"), "Rscript"),
                    c(file.path(root, "tools", "event_prep", "us_bi1_stand_ic.R"), ic, withr::local_tempdir()),
                    stdout = FALSE, stderr = FALSE))
  expect_false(identical(status, 0L))
  # write.config.SIPNET takes the pools from prepare_pools and sets plantWoodInit = wood /
  # (1 - fineRootFrac - coarseRootFrac); SIPNET splits it at the start by the same fractions
  skip_if_not_installed("PEcAn.data.land")
  pools <- PEcAn.data.land::prepare_pools(file.path(out, "IC_site_US-Bi1_1.nc"), constants = list(sla = 21.2))
  expect_equal(vapply(pools[c("wood", "fine.roots", "leaf")], as.vector, 0),
               c(wood = 0.054, fine.roots = 0.1, leaf = 0.006), tolerance = 1e-6)
  p <- read.csv(file.path(out, "stand_params.csv"))
  frac <- setNames(p$value, p$parameter)
  plant_wood <- 1000 * as.vector(pools$wood) / (1 - frac[["fineRootFrac"]] - frac[["coarseRootFrac"]])
  expect_equal(plant_wood * c(frac[["coarseRootFrac"]], frac[["fineRootFrac"]]), c(300, 100), tolerance = 1e-4)
})

test_that("US-Bi2 has one corn cycle a year with 118 kg N/ha of UAN at planting", {
  ev <- read_events("us_bi2")$events
  years <- as.character(2016:2023)
  for (t in c("planting", "harvest", "fertilization"))
    expect_equal(substr(dates(of_type(ev, t)), 1, 4), years, info = t)
  expect_true(all(field(of_type(ev, "planting"), "crop_code") == "F16"))
  expect_equal(dates(of_type(ev, "fertilization")), dates(of_type(ev, "planting")))
  expect_true(all(dates(of_type(ev, "planting")) < dates(of_type(ev, "harvest"))))
  expect_length(of_type(ev, "tillage"), 0L)
  # the site record's days in 2019 and Anthony and Silver 2021 Fig. 2's in 2019 and 2020
  expect_true(all(c("2019-05-01", "2020-05-04") %in% dates(of_type(ev, "planting"))))
  expect_true("2019-09-11" %in% dates(of_type(ev, "harvest")))
  # the monitoring product's G6 cycle of 2019 is gone
  expect_false(any(c("2019-02-05", "2019-05-22") %in% dates(ev)))

  ln <- sipnet_lines("us_bi2")
  codes <- vapply(lines_of(ln, "irrig"), function(l) l$values[2], 0)
  expect_equal(sum(codes == 1), sum(field(of_type(ev, "irrigation"), "method") == "soil"))
  fert <- lines_of(ln, "fert")
  n_kg_ha <- tapply(vapply(fert, function(l) l$values[3], 0) * 10, vapply(fert, `[[`, 0L, "year"), sum)
  expect_equal(as.vector(n_kg_ha), rep(118, 8))
  expect_true(all(vapply(fert, function(l) all(l$values[1:2] == 0), TRUE)))
  # whole plant silage (harvest_lookup_additions.csv): 0.9 of the shoots removed, the rest and the roots to litter
  for (h in lines_of(ln, "harv")) expect_equal(h$values, c(0.9, 0, 0.1, 1))
  expect_equal(as.vector(table(vapply(lines_of(ln, "plant"), `[[`, 0L, "year"))), rep(1L, 8))
})

test_that("US-Bi2 gets its water: the product's summer irrigation and the record's winter floods", {
  ev <- read_events("us_bi2")$events
  irr <- of_type(ev, "irrigation")
  product <- Filter(function(e) startsWith(e$source, "monitoring_product:irrigation/v5.5"), irr)
  # irrigation v5.5 waters the corn three or four times every year; the spud ditches wet the soil,
  # so its days and amounts go on as soil irrigation, never canopy
  per_year <- table(substr(dates(product), 1, 4))
  expect_equal(names(per_year), as.character(2016:2023))
  expect_true(all(per_year %in% 3:4))
  expect_true(all(field(irr, "method") == "soil"))
  floods <- Filter(function(e) startsWith(e$source, "calval:managements/delta-flooding-"), irr)
  expect_equal(length(product) + length(floods), length(irr))
  expect_true(all(field(irr, "provenance_class") == "imputed"))
  expect_true(all(field(floods, "method") == "soil"))
  expect_true(all(grepl("^Flood irrigation", field(floods, "provenance_note"))))
  # each dated window of the site record, held weekly from its first day to its last
  windows <- list("delta-flooding-0012" = c("2017-12-01", "2018-02-28"),
                  "delta-flooding-0013" = c("2018-11-01", "2019-03-31"),
                  # 0009 dates only the December 2019 onset; it is held to the other winters' 31 March drain
                  "delta-flooding-0009" = c("2019-12-01", "2020-03-31"),
                  "delta-flooding-0014" = c("2020-11-01", "2021-03-31"))
  expect_setequal(unique(sub("^calval:managements/", "", field(floods, "source"))), names(windows))
  for (id in names(windows)) {
    got <- dates(Filter(function(e) e$source == paste0("calval:managements/", id), floods))
    expect_equal(got, format(seq(as.Date(windows[[id]][1]), as.Date(windows[[id]][2]), by = 7)), info = id)
  }
  # the floods fall in the fallow and the product's water in the season: the last crop event before
  # each flood is a harvest, and before each product application a planting. The one exception is
  # 2019-09-20, after the record's 2019-09-11 harvest but inside the product's own season, which
  # runs to its 2019-10-03 harvest; the water is kept as given.
  crop <- Filter(function(e) e$event_type %in% c("planting", "harvest"), ev)
  last_crop_event <- function(d) { before <- Filter(function(e) e$date < d, crop); before[[length(before)]]$event_type }
  for (d in dates(floods)) expect_equal(last_crop_event(d), "harvest", info = d)
  after_harvest <- Filter(function(d) last_crop_event(d) == "harvest", dates(product))
  expect_equal(after_harvest, "2019-09-20")
  # held by the same rule as US-Twt's floods
  twt_rule <- Filter(function(e) e$provenance_class == "imputed" && grepl("^Flood irrigation", e$provenance_note),
                     of_type(read_events("us_twt")$events, "irrigation"))
  expect_equal(unique(vapply(floods, `[[`, 0, "amount_mm")), unique(vapply(twt_rule, `[[`, 0, "amount_mm")))
})

test_that("US-Twt flood water reaches SIPNET as soil irrigation, never canopy", {
  ev <- read_events("us_twt")$events
  irr <- of_type(ev, "irrigation")
  method <- field(irr, "method")
  flood <- grepl("^Flood irrigation", field(irr, "provenance_note"))
  expect_false("flood" %in% method)
  expect_true(all(method[flood] == "soil"))
  # the only canopy events are the monitoring product's own, outside a rice season: its six 2022
  # applications, when the field was in G2. Irrigation v5.5 calls every rice season application
  # flood, so none is read as flood from canopy.
  expect_true(all(!flood[method == "canopy"]))
  expect_true(all(startsWith(field(irr, "source")[method == "canopy"], "monitoring_product:irrigation/v5.5")))
  expect_equal(sum(method == "canopy"), 6L)
  expect_true(all(substr(dates(irr)[method == "canopy"], 1, 4) == "2022"))
  expect_false(any(grepl("inside the rice season", field(irr, "provenance_note"))))

  ln <- sipnet_lines("us_twt")
  codes <- vapply(lines_of(ln, "irrig"), function(l) l$values[2], 0)
  expect_length(codes, length(irr))
  expect_equal(sum(codes == 1), sum(flood))
  expect_equal(sum(codes == 0), sum(method == "canopy"))
})

test_that("US-Twt floods follow the WTD onsets and are held to their drains", {
  ev <- read_events("us_twt")$events
  irr <- of_type(ev, "irrigation")
  wtd <- read.csv(file.path(root, "tools", "event_prep", "us_twt_wtd_water_dates.csv"), colClasses = "character")
  onsets <- Filter(function(e) startsWith(e$source, "ameriflux:US-Twt BASE-BADM 7-5 WTD"), irr)
  expect_equal(dates(onsets), wtd$flood_onset[nzchar(wtd$flood_onset)])
  expect_length(onsets, 14L)
  # a WTD date carrying the rule's 69 mm: imputed, and its source names both
  expect_true(all(field(onsets, "provenance_class") == "imputed"))
  expect_true(all(grepl("; monitoring_product:irrigation/v5.5", field(onsets, "source"), fixed = TRUE)))
  expect_false("derived" %in% field(irr, "provenance_class"))
  rule <- Filter(function(e) e$provenance_class == "imputed" && startsWith(e$source, "monitoring_product:irrigation/v5.5"), irr)
  # each flood: weekly from its onset (or the first day of the run) to the last week before its drain
  d <- as.Date(dates(c(onsets, rule)))
  for (i in seq_len(nrow(wtd))) {
    start <- as.Date(if (nzchar(wtd$flood_onset[i])) wtd$flood_onset[i] else "2010-01-01")
    span <- sort(d[d >= start & d < as.Date(wtd$drain[i])])
    expect_equal(span, seq(start, as.Date(wtd$drain[i]) - 1, by = 7), info = wtd$drain[i])
  }
  # the 2016 winter flood is no longer cut at the end of 2016
  expect_equal(max(d), as.Date("2017-03-09"))
  # the median of the monitoring product's 2017-2023 flood amounts (68.8 mm in irrigation v5.5), rounded
  expect_equal(unique(vapply(c(onsets, rule), `[[`, 0, "amount_mm")), 69)
})

test_that("US-Twt Knox events cite their row and take the weakest class among their parts", {
  ev <- Filter(function(e) e$event_type != "tillage" && startsWith(e$source, "calval:managements/"),
               read_events("us_twt")$events)
  expect_true(all(startsWith(field(ev, "provenance_note"), "Knox et al. 2016 Table 1")))
  # leaf C from the monitoring product, fractions from the shared harvest lookup, N from the reported rate and grade
  cls <- lapply(split(field(ev, "provenance_class"), field(ev, "event_type")), unique)
  expect_equal(cls, list(fertilization = "derived", harvest = "assumed", planting = "imputed"))
})

test_that("US-Twt tillage cites the record for each implement in every year", {
  till <- of_type(read_events("us_twt")$events, "tillage")
  expect_length(till, 28L)
  expect_equal(as.vector(table(substr(dates(till), 1, 4))), rep(2L, 14))
  src <- setNames(field(till, "source"), field(till, "implement"))
  expect_true(all(src[names(src) == "disking"] == "calval:managements/delta-tillage-0001"))
  expect_true(all(src[names(src) == "ring rolling"] == "calval:managements/delta-tillage-0002"))
  # Knox's years rest on assumed offsets; later years carry the practice where no site record covers them
  yr <- as.integer(substr(dates(till), 1, 4))
  expect_equal(field(till, "provenance_class"), ifelse(yr <= 2015L, "assumed", "imputed"))
})

test_that("US-Twt's 2017 fill is dated from the product's other years", {
  ev <- read_events("us_twt")$events
  fill <- Filter(function(e) substr(e$date, 1, 4) == "2017" && !is.null(e$prior_filled) &&
                   grepl("2017_excluded_year", e$prior_filled), ev)
  expect_setequal(vapply(fill, `[[`, "", "event_type"), c("planting", "harvest"))
  expect_true(all(grepl("median day of year", field(fill, "provenance_note"))))
})

test_that("US-Twt carries Knox's rice harvest practice (straw left) and fertilizer regime into 2017-2023", {
  ev <- read_events("us_twt")$events
  late <- Filter(function(e) e$date >= "2017-01-01", ev)
  harv <- of_type(late, "harvest")
  rice <- vapply(harv, function(e) e$crop_display == "R1", TRUE)
  fr <- function(e) unlist(e[c("frac_above_removed_0to1", "frac_below_removed_0to1",
                               "frac_above_to_litter_0to1", "frac_below_to_litter_0to1")])
  # every rice harvest keeps the straw as in the Knox years (the lookup's routine R1 row); 2022, a G2
  # grain crop, takes the lookup's routine G2 row
  for (e in harv[rice]) expect_equal(unname(fr(e)), c(0.451, 0, 0.549, 1), info = e$date)
  # a carried practice is imputed, the weakest class, as the carried fertilization and tillage are
  expect_true(all(field(harv[rice], "provenance_class") == "imputed"))
  expect_true(all(grepl("harvest_lookup:R1", field(harv[rice], "prior_filled"))))
  expect_equal(dates(harv[!rice]), "2022-10-25")
  expect_equal(unname(fr(harv[!rice][[1]])), c(0.41, 0, 0.59, 1))
  expect_equal(harv[!rice][[1]]$harvest_lookup_row, "G2 (harvest lookup v2)")
  # one application of the 2013-2015 regime in every rice year: 100 lb/ac of 15-15-15 on 30 or 31 May
  fert <- of_type(late, "fertilization")
  yrs <- substr(dates(fert), 1, 4)
  knox <- fert[yrs != "2022"]
  expect_equal(sort(unique(substr(dates(knox), 1, 4))), c("2017", "2018", "2019", "2020", "2021", "2023"))
  expect_length(knox, 6L)
  expect_true(all(substr(dates(knox), 6, 10) %in% c("05-30", "05-31")))
  expect_true(all(field(knox, "reported_rate_lb_ac") == "100"))
  expect_true(all(field(knox, "reported_grade") == "15-15-15"))
  # 1 lb/ac = 1.12085 kg/ha and 15-15-15 is 15 % N: 16.8 kg N/ha, 0.00168 kg N/m2
  expect_equal(as.numeric(field(knox, "nh4_n_kg_m2")), rep(100 * 1.12085 * 0.15 * 1e-4, 6L), tolerance = 1e-5)
  expect_true(all(field(knox, "org_n_kg_m2") == 0))
  expect_true(all(field(knox, "source") == "10.1002/2015JG003247"))
  # no organic application from the product survives, and 2022 keeps the product's one row
  expect_false(any(vapply(fert, function(e) isTRUE(e$org_c_kg_m2 > 0), TRUE)))
  expect_true(startsWith(fert[yrs == "2022"][[1]]$source, "monitoring_product:fertilization/v1.0"))
})

test_that("lookup_harvest() takes the routine row, the additions row, and refuses an unpinned lookup", {
  skip_if_not_installed("arrow")
  env <- new.env()
  env$here <- file.path(root, "tools", "event_prep")
  sys.source(file.path(env$here, "fill_order.R"), envir = env)
  sys.source(file.path(env$here, "delta_inputs.R"), envir = env)
  params <- c("AGB_REMOVED", "BGB_REMOVED", "AGB_LITTER", "BGB_LITTER")
  lk <- withr::local_tempfile(fileext = ".csv")
  write.csv(data.frame(level = "subclass", source = "s", PFT = "hay", destructive = rep(c("False", "True"), each = 4),
                       class = "P", subclass = "1", crop_desc = "alfalfa", param = rep(params, 2),
                       mean_obs = c(0.744, 0, 0, 0, 0.9, 0, 0.1, 1), sd_obs = "", n_obs = "", value_level = "",
                       citation = "a source"), lk, row.names = FALSE)
  env$HARVEST_LOOKUP <- lk
  # a lookup other than the pinned one stops the build instead of changing the fractions
  expect_error(env$lookup_harvest("P1"), "not the pinned")
  env$HARVEST_LOOKUP_MD5 <- unname(tools::md5sum(lk))
  h <- env$lookup_harvest("P1")
  # the routine row, not the destructive one
  expect_equal(unname(unlist(h[HARVEST_FRACTIONS])), c(0.744, 0, 0, 0))
  expect_equal(h$harvest_lookup_row, "P1 (harvest lookup v2)")
  expect_equal(h$harvest_fraction_source, "a source")
  expect_error(env$lookup_harvest("R1"), "no single routine subclass row for R1")
  # corn silage comes from harvest_lookup_additions.csv, with its source, even with no lookup at all
  env$HARVEST_LOOKUP <- file.path(withr::local_tempdir(), "absent.csv")
  s <- env$lookup_harvest("corn_silage")
  expect_equal(unname(unlist(s[HARVEST_FRACTIONS])), c(0.9, 0, 0.1, 1))
  expect_match(s$harvest_fraction_source, "Sawyer and Mallarino 2012")
  expect_error(env$lookup_harvest("P1"), "not found")
})
