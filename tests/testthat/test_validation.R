# The validation helpers live in validation/, outside the package, so they are
# sourced from the source tree; R CMD check runs the tests elsewhere and skips
# this file.
helpers <- testthat::test_path("..", "..", "validation", "validation_helpers.R")
skip_if_not(file.exists(helpers), "validation/validation_helpers.R is not in this tree")
source(helpers, local = TRUE)
map_file <- testthat::test_path("..", "..", "validation", "variable_map.csv")

# a 3 hourly series over two years whose value is its step number
steps <- function(start = "2005-01-01", end = "2006-12-31") {
  posix <- seq(as.POSIXct(paste(start, "00:00"), tz = "UTC"),
               as.POSIXct(paste(end, "21:00"), tz = "UTC"), by = "3 hours")
  list(posix = posix, value = seq_along(posix))
}
step_of <- function(s, when) which(s$posix == as.POSIXct(when, tz = "UTC"))

test_that("an observation window is read on the calibration's model day", {
  # 31 day windows land 16 days in (half day rounded to even), 30 day ones 15
  expect_equal(model_date(as.Date("2005-10-01"), as.Date("2005-11-01")), as.Date("2005-10-17"))
  expect_equal(model_date(as.Date("2011-08-01"), as.Date("2011-09-01")), as.Date("2011-08-17"))
  expect_equal(model_date(as.Date("2006-09-01"), as.Date("2006-10-01")), as.Date("2006-09-16"))
  expect_equal(model_date(as.Date("2009-10-30"), as.Date("2009-10-30")), as.Date("2009-10-30"))
})

test_that("point reads the 00:00 step of the model day, as read_output_to_G does", {
  s <- steps()
  a <- as.Date("2005-10-01"); b <- as.Date("2005-11-01")
  got <- value_at(s$posix, s$value, a, b, "point")
  expect_equal(got, step_of(s, "2005-10-17 00:00"))
  # the calibration's own expression over the same series
  dates <- as.Date(s$posix)
  expect_equal(got, s$value[which.min(abs(dates - (a + (b - a) / 2)))])
})

test_that("day_mean and season_max cover the right steps", {
  s <- steps()
  d <- as.Date("2006-05-06")
  first <- step_of(s, "2006-05-06 00:00")
  expect_equal(value_at(s$posix, s$value, d, d, "day_mean"), mean(first:(first + 7)))
  # the value rises through the run, so the season maximum is the day's last step,
  # and nothing after the observation day counts
  expect_equal(value_at(s$posix, s$value, d, d, "season_max"), first + 7)
  peak <- s$value
  peak[step_of(s, "2006-02-01 12:00")] <- 1e6
  peak[step_of(s, "2005-12-31 12:00")] <- 2e6
  expect_equal(value_at(s$posix, peak, d, d, "season_max"), 1e6)
})

test_that("a window outside the run fails rather than borrowing a neighbour", {
  s <- steps()
  expect_error(value_at(s$posix, s$value, as.Date("2004-10-01"), as.Date("2004-11-01"), "point"),
               "outside the run")
})

test_that("soil is soil carbon, or TotSoilCarb minus litter when the output lacks it", {
  with_soil <- data.frame(TotSoilCarb = 4, litter_carbon_content = 0.6,
                          soil_organic_carbon_content = 3.4)
  without <- data.frame(TotSoilCarb = 4, litter_carbon_content = 0.6)
  expect_equal(soil_pools(with_soil)$soil, 3.4)
  expect_equal(soil_pools(without)$soil, 3.4)
  expect_equal(soil_pools(without)$soil_plus_litter, 4)
})

test_that("the map's conversion factors are the unit conversions they claim", {
  map <- read_variable_map(map_file)
  f <- function(mapping) unique(map$factor[map$mapping == mapping])
  # kg C m-2 to Mg C ha-1, kg N m-2 s-1 to g N ha-1 day-1, kg C m-2 to kg ha-1
  expect_equal(f("soil"), 10)
  expect_equal(f("n2o_0000"), 1e3 * 1e4 * 86400)
  expect_equal(f("agb_season_max"), 1e4)
  # 0.3 kg C m-2 of crop at 0.45 g C per g is 6667 kg dry matter ha-1
  agb <- map[map$mapping == "agb_season_max", ]
  expect_equal(convert_model(0.3, agb$factor, agb$carbon_fraction), 0.3 * 1e4 / 0.45)
})

test_that("a concentration becomes a fixed depth stock", {
  # 1% C in 30 cm of soil at 1.5 g cm-3: 4500 Mg soil ha-1, 45 Mg C ha-1
  expect_equal(stock_from_concentration(1, 1.5, 30), 45)
})

test_that("alignment joins each cell to its own window, treatment and unit", {
  map <- read_variable_map(map_file)
  map <- map[map$sitename == "salinas_socs", ]
  runs <- tibble::tibble(sitename = "salinas_socs", treatment_id = c("socs_sys1", "socs_sys2"),
                         phase = NA_character_, run_label = "test", start_year = 2005L,
                         end_year = 2006L, calibrated = TRUE)
  obs <- tibble::tibble(
    min_date = as.Date(c(rep("2005-10-01", 4), "2006-10-01", "2006-10-01", "2004-10-01")),
    max_date = as.Date(c(rep("2005-11-01", 4), "2006-11-01", "2006-11-01", "2004-11-01")),
    sitename = "salinas_socs", variable = "SOC_stock_Mg_ha",
    value = c(30, 32, 40, 42, 29, 31, 35),
    treatment_id = c("socs_sys1", "socs_sys1", "socs_sys2", "socs_sys2", "socs_sys1",
                     "socs_sys1", "socs_sys1"),
    replicate_id = "1", min_depth = 0, max_depth = 30, reported_units = "Mg C ha-1",
    observation_level = "replicate", notes = NA_character_
  )
  cells <- observation_cells(obs, map, runs)
  expect_equal(nrow(cells), 4L)
  expect_equal(cells$obs_mean[cells$treatment_id == "socs_sys2"], 41)
  expect_equal(cells$obs_se[cells$treatment_id == "socs_sys2"], 1)

  # two members; sys2 sits 1 kg C m-2 above sys1, and 2006 is 0.1 below 2005
  model_at_obs <- tidyr::expand_grid(
    treatment_id = c("socs_sys1", "socs_sys2"), member = 1:2,
    window = c("2005", "2006"), mapping = c("soil", "soil_plus_litter")
  ) |>
    dplyr::mutate(
      sitename = "salinas_socs", obs_variable = "SOC_stock_Mg_ha", phase = NA_character_,
      min_date = as.Date(paste0(window, "-10-01")), max_date = as.Date(paste0(window, "-11-01")),
      model_date = model_date(min_date, max_date),
      value_native = 3 + (treatment_id == "socs_sys2") - 0.1 * (window == "2006") +
        0.01 * member + 0.5 * (mapping == "soil_plus_litter")
    )
  model_tr <- treatment_values(model_at_obs, map)
  aligned <- align_cells(cells, model_tr, map, runs)
  soil <- aligned[aligned$mapping == "soil", ]
  hit <- soil[soil$treatment_id == "socs_sys2" & soil$min_date == as.Date("2005-10-01"), ]
  expect_equal(hit$model_date, as.Date("2005-10-17"))
  expect_equal(hit$model_mean, 40.15)  # (4.01 + 4.02) / 2 kg C m-2 is 40.15 Mg C ha-1
  expect_equal(soil$model_mean[soil$treatment_id == "socs_sys1" &
                                 soil$min_date == as.Date("2006-10-01")], 29.15)
  # the 2004 cell is kept, without a model value, and says why
  early <- soil[soil$min_date == as.Date("2004-10-01"), ]
  expect_true(is.na(early$model_mean))
  expect_match(early$note, "outside run window")

  pairs <- tibble::tibble(pair_id = "1", treatment_id_1 = "socs_sys1",
                          treatment_id_2 = "socs_sys2", comparison_factor = "compost")
  eff <- treatment_effects(aligned, model_tr, pairs)
  e05 <- eff[eff$mapping == "soil" & eff$period == "2005-10-01", ]
  expect_equal(e05$obs_effect, 41 - 31)
  expect_equal(e05$model_effect_mean, 10)
})

test_that("rotation phases average member by member, or follow the crop", {
  map <- read_variable_map(map_file)
  map <- map[map$sitename == "russell_ranch_davis", ]
  base <- tibble::tibble(sitename = "russell_ranch_davis", treatment_id = "conv_corn_tomato",
                         member = 1L)
  soc <- dplyr::mutate(base[c(1, 1), ], phase = c("corn-tomato", "tomato-corn"),
                       obs_variable = "SOC_stock_Mg_ha", mapping = "soil",
                       min_date = as.Date("2012-10-08"), max_date = as.Date("2012-10-08"),
                       model_date = as.Date("2012-10-08"), value_native = c(4, 5))
  corn <- dplyr::mutate(base[c(1, 1), ], phase = c("corn-tomato", "tomato-corn"),
                        obs_variable = "corn_total_biomass_kg_ha", mapping = "agb_season_max",
                        min_date = as.Date("2013-10-01"), max_date = as.Date("2013-10-01"),
                        model_date = as.Date("2013-10-01"), value_native = c(0.1, 0.3))
  calendar <- tibble::tibble(treatment = "conv_corn_tomato",
                             rotation_phase = c("corn-tomato", "tomato-corn"),
                             year = "2013", cash_harvest = c("Tomato", "Corn"))
  tr <- treatment_values(dplyr::bind_rows(soc, corn), map, calendar)
  expect_equal(tr$value[tr$mapping == "soil"], 45)
  expect_equal(tr$value[tr$mapping == "agb_season_max"], 0.3 * 1e4 / 0.45)
})
