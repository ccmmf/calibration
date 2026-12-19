# Shared functions for the validation pass: sourced by extract_scc.R on SCC, by
# align_plot.R locally and by tests/testthat/test_validation.R.
#
# Model values are read onto observations with the calibration's operator
# (read_output_to_G in R/observation_operator.R) so a validation number and a
# calibration score on the same slot are the same quantity. Model values are
# converted to the observation's published unit; the one exception is Modesto
# soil carbon, published as a concentration, which is converted to a stock here.
#
# Variable names are cal-val-data's after organization#302 (cal-val-data#29); an
# older checkout stops in observation_cells() with the mapped variables it lacks.

# Columns of cal-val-data data/observations.csv that this pass reads. Everything
# is read as character first: readr guesses types from leading rows, and a column
# empty for the first few thousand rows would silently become logical.
OBS_COLS <- c("min_date", "max_date", "crop", "sitename", "variable", "value",
              "treatment_id", "replicate_id", "min_depth", "max_depth",
              "reported_units", "observation_level", "notes")

# Depth of the Modesto total carbon cores (Nichols et al. 2024, 0 to 30 cm).
MODESTO_CORE_DEPTH_CM <- 30

# The validation's own name for the Modesto stock derived from total C; not a
# cal-val-data variable.
MODESTO_DERIVED_STOCK <- "soil_carbon_content_from_total_carbon"

read_observations <- function(path) {
  obs <- readr::read_csv(path, col_types = readr::cols(.default = readr::col_character()),
                         progress = FALSE)
  missing <- setdiff(OBS_COLS, names(obs))
  if (length(missing) > 0L) {
    stop("observations.csv lacks column(s): ", paste(missing, collapse = ", "))
  }
  obs <- obs[, OBS_COLS]
  obs$min_date <- as.Date(obs$min_date)
  obs$max_date <- as.Date(obs$max_date)
  obs$value <- as.numeric(obs$value)
  obs$min_depth <- as.numeric(obs$min_depth)
  obs$max_depth <- as.numeric(obs$max_depth)
  obs
}

read_variable_map <- function(path) {
  readr::read_csv(path, col_types = readr::cols(
    factor = readr::col_double(), carbon_fraction = readr::col_double(),
    primary = readr::col_logical(), .default = readr::col_character()
  ), progress = FALSE)
}

read_runs <- function(path) {
  readr::read_csv(path, col_types = readr::cols(
    start_year = readr::col_integer(), end_year = readr::col_integer(),
    calibrated = readr::col_logical(), .default = readr::col_character()
  ), progress = FALSE)
}

##' Day whose 00:00 model step the calibration reads for an observation window.
##'
##' The same expression as read_output_to_G: the window midpoint. Adding a
##' difftime to a Date rounds it to whole days, half to even, so a 31 day window
##' starting 1 October lands on 17 October (min_date + 16) and a 29 day window on
##' min_date + 14.
model_date <- function(min_date, max_date) {
  min_date + (max_date - min_date) / 2
}

##' Read one observation window from a model step series.
##'
##' `point` is the calibration operator: the step nearest the window midpoint
##' with dates at day resolution, which is the first (00:00) step of
##' model_date(). `day_mean` averages every step of that day. `season_max` is the
##' largest value from 1 January of the observation year to the end of that day,
##' the pre harvest peak of a standing crop.
##'
##' @param posix POSIXct step times (UTC), as from PEcAn.utils::read.output.
##' @param values numeric values at those steps.
##' @param min_date,max_date the observation window (Date, length 1).
##' @param operator one of "point", "day_mean", "season_max".
value_at <- function(posix, values, min_date, max_date, operator) {
  dates <- as.Date(posix, tz = "UTC")
  if (min_date < min(dates) || max_date > max(dates)) {
    stop("observation window ", min_date, " to ", max_date,
         " is outside the run ", min(dates), " to ", max(dates))
  }
  day <- model_date(min_date, max_date)
  switch(operator,
    point = values[which.min(abs(dates - day))],
    day_mean = mean(values[dates == day]),
    season_max = {
      jan1 <- as.Date(paste0(format(day, "%Y"), "-01-01"))
      max(values[dates >= jan1 & dates <= day])
    },
    stop("unknown operator '", operator, "'")
  )
}

##' Soil and litter pools from a read.output data frame.
##'
##' SIPNET's TotSoilCarb is soil plus litter (checked to 4e-16 kg C m-2 on
##' pass11a output). Older outputs lack soil_organic_carbon_content; there soil
##' is TotSoilCarb minus litter.
soil_pools <- function(df) {
  if (!all(c("TotSoilCarb", "litter_carbon_content") %in% names(df))) {
    return(df)
  }
  df$litter <- df$litter_carbon_content
  df$soil_plus_litter <- df$TotSoilCarb
  df$soil <- if ("soil_organic_carbon_content" %in% names(df)) {
    df$soil_organic_carbon_content
  } else {
    df$TotSoilCarb - df$litter_carbon_content
  }
  df
}

##' Carbon stock (Mg C ha-1) from a concentration, bulk density and depth.
##'
##' percent / 100 x g cm-3 x cm gives g C cm-2, and 1 g cm-2 is 100 Mg ha-1, so
##' the stock is percent x bulk density x depth. A fixed depth stock, not an
##' equivalent soil mass one.
stock_from_concentration <- function(c_pct, bd_g_cm3, depth_cm) {
  c_pct * bd_g_cm3 * depth_cm
}

##' Modesto replicate soil carbon stocks from total C and bulk density.
##'
##' Each replicate's total C (0 to 30 cm) times its treatment's mean bulk
##' density over the three emitter distances, times 30 cm. The rings were about
##' 5 cm tall at an unreported depth, so the bulk density is a surface value
##' applied to the whole core. A published stock is preferred to this
##' derivation, so the function stops if cal-val-data starts publishing one for
##' Modesto: the variable map should then compare those rows instead.
modesto_stock_rows <- function(obs) {
  site <- obs[obs$sitename == "modesto_almond_usda", ]
  if (any(site$variable == "soil_organic_carbon_content")) {
    stop("cal-val-data publishes soil_organic_carbon_content for Modesto; compare those ",
         "rows instead of deriving stocks from total C and bulk density")
  }
  bd <- site[site$variable == "soil_bulk_density" & site$observation_level == "zone_mean", ]
  tc <- site[site$variable == "soil_total_carbon_concentration" &
               site$observation_level == "replicate", ]
  if (nrow(tc) == 0L) return(tc[0, ])
  # the renamed variables carry several units across sites; the arithmetic in
  # stock_from_concentration() holds only for percent and g cm-3
  if (!all(tc$reported_units %in% c("%", "% dry weight")) ||
      !all(bd$reported_units == "g cm-3")) {
    stop("Modesto total C must be in percent and bulk density in g cm-3")
  }
  bd <- dplyr::summarize(bd, bd = mean(value), n_zones = dplyr::n(), .by = treatment_id)
  if (!all(tc$treatment_id %in% bd$treatment_id)) {
    stop("Modesto total C rows without a bulk density for their treatment")
  }
  tc$value <- stock_from_concentration(tc$value, bd$bd[match(tc$treatment_id, bd$treatment_id)],
                                       MODESTO_CORE_DEPTH_CM)
  tc$variable <- MODESTO_DERIVED_STOCK
  tc$reported_units <- "Mg C ha-1"
  tc
}

##' The plot a replicate row was measured on.
##'
##' Russell Ranch rows carry the Century Experiment plot label, then E or W
##' where the row is the east or west half of the plot (`1-4E`, `1-4W`), and
##' raffeld_2024 writes the same plots with an underscore (`1_3`). Both become
##' the plot (`1-4`, `1-3`), so the two halves of one plot count as one
##' replicate. Any other label (Salinas blocks, Modesto replicates) is its own
##' replicate; a row without a label is a replicate of its own.
plot_label <- function(replicate_id) {
  century <- !is.na(replicate_id) & grepl("^[0-9]+[-_][0-9]+[EW]?$", replicate_id)
  plot <- replicate_id
  plot[century] <- sub("[EW]$", "", sub("_", "-", replicate_id[century], fixed = TRUE))
  missing <- is.na(plot)
  plot[missing] <- paste0("row ", which(missing))
  plot
}

##' One row per observation cell: site, treatment, variable, date window and
##' depth, with the mean over plots, sd, n and standard error.
##'
##' Only replicate level rows of the mapped variables at the simulated
##' treatments are used, and where the map names an `obs_crop`, only rows of
##' that crop (Russell Ranch aboveground_dry_biomass also holds cover crop and
##' sudangrass rows). Rows with no value are counted and dropped. Rows of one
##' plot are averaged first (plot_label()), so `obs_n` counts plots and
##' `obs_rows` the rows behind them. Every mapped site and variable must find
##' at least one cell.
observation_cells <- function(obs, map, runs) {
  obs <- dplyr::bind_rows(obs, modesto_stock_rows(obs))
  keys <- dplyr::distinct(map, sitename, obs_variable, obs_crop)
  if (anyDuplicated(keys[, c("sitename", "obs_variable")])) {
    stop("a site and variable carry more than one obs_crop in the variable map")
  }
  trts <- dplyr::distinct(runs, sitename, treatment_id)
  rows <- obs |>
    dplyr::inner_join(keys, by = c("sitename", variable = "obs_variable")) |>
    dplyr::filter(is.na(obs_crop) | (!is.na(crop) & crop == obs_crop)) |>
    dplyr::select(-obs_crop) |>
    dplyr::semi_join(trts, by = c("sitename", "treatment_id")) |>
    dplyr::filter(observation_level == "replicate")
  no_value <- sum(is.na(rows$value))
  if (no_value > 0L) message(no_value, " replicate row(s) without a value dropped")
  rows <- rows[!is.na(rows$value), ]
  absent <- dplyr::anti_join(keys, rows, by = c("sitename", obs_variable = "variable"))
  if (nrow(absent) > 0L) {
    stop("no replicate rows for ", paste(absent$sitename, absent$obs_variable, collapse = ", "),
         "; variable names are cal-val-data's after organization#302 (cal-val-data#29)")
  }
  units <- dplyr::distinct(rows, sitename, variable, reported_units)
  if (anyDuplicated(units[, c("sitename", "variable")])) {
    stop("a variable carries more than one unit at one site")
  }
  cell <- c("sitename", "treatment_id", "obs_variable", "min_date", "max_date", "min_depth",
            "max_depth")
  rows |>
    dplyr::rename(obs_variable = variable) |>
    dplyr::mutate(plot = plot_label(replicate_id)) |>
    dplyr::summarize(value = mean(value), n_rows = dplyr::n(),
                     reported_units = dplyr::first(reported_units),
                     .by = dplyr::all_of(c(cell, "plot"))) |>
    dplyr::summarize(
      obs_mean = mean(value), obs_sd = stats::sd(value), obs_n = dplyr::n(),
      obs_rows = sum(n_rows), obs_unit = dplyr::first(reported_units),
      .by = dplyr::all_of(cell)
    ) |>
    dplyr::mutate(obs_se = obs_sd / sqrt(obs_n), .after = obs_n) |>
    dplyr::arrange(sitename, obs_variable, treatment_id, min_date)
}

##' Native model value to the comparison unit: times `factor`, then divided by
##' the carbon fraction when the observation is dry matter rather than carbon.
convert_model <- function(value, factor, carbon_fraction = NA_real_) {
  cf <- ifelse(is.na(carbon_fraction), 1, carbon_fraction)
  value * factor / cf
}

##' Treatment level model values per member, in the comparison unit.
##'
##' Rotation phases are separate runs. A `mean` rule averages a treatment's
##' phases member by member (each phase is half the plots); `crop:<Crop>` keeps
##' the phase harvesting that crop in the observation year, from the phase
##' calendar. Members of different phase runs are separate draws, so the pairing
##' by member number is arbitrary.
treatment_values <- function(model_at_obs, map, phase_calendar = NULL) {
  m <- dplyr::inner_join(
    model_at_obs,
    dplyr::select(map, sitename, obs_variable, mapping, factor, carbon_fraction, phase_rule),
    by = c("sitename", "obs_variable", "mapping")
  )
  m$value <- convert_model(m$value_native, m$factor, m$carbon_fraction)
  keys <- c("sitename", "treatment_id", "obs_variable", "mapping", "min_date",
            "max_date", "model_date", "member")
  single <- m[is.na(m$phase_rule), ]
  if (anyDuplicated(single[, keys])) {
    stop("several runs for one treatment without a phase rule")
  }
  averaged <- m[!is.na(m$phase_rule) & m$phase_rule == "mean", ] |>
    dplyr::summarize(value = mean(value), n_phases = dplyr::n(), .by = dplyr::all_of(keys))
  by_crop <- m[!is.na(m$phase_rule) & startsWith(m$phase_rule, "crop:"), ]
  if (nrow(by_crop) > 0L) {
    if (is.null(phase_calendar)) stop("a crop phase rule needs the phase calendar")
    by_crop$crop <- sub("^crop:", "", by_crop$phase_rule)
    by_crop$year <- format(by_crop$model_date, "%Y")
    cal <- dplyr::transmute(phase_calendar, treatment_id = treatment, phase = rotation_phase,
                            year = as.character(year), cash_harvest)
    by_crop <- dplyr::inner_join(by_crop, cal, by = c("treatment_id", "phase", "year"))
    by_crop <- by_crop[by_crop$cash_harvest == by_crop$crop, ]
    if (anyDuplicated(by_crop[, keys])) stop("more than one phase harvests the crop in a year")
  }
  dplyr::bind_rows(
    dplyr::select(single, dplyr::all_of(keys), value),
    dplyr::select(averaged, dplyr::all_of(keys), value),
    dplyr::select(by_crop, dplyr::all_of(keys), value)
  )
}

##' Observation cells joined to the model ensemble summary, one row per cell and
##' mapping. Cells the runs do not cover keep NA model columns and a note.
##'
##' The observed unit must be the map's comparison unit: after organization#302
##' a variable name no longer carries its unit (N2O_flux is g N2O-N ha-1 day-1 at
##' Modesto and mg N2O m-2 d-1 at Bouldin), so the map's conversion factor is
##' checked against the unit the rows publish.
align_cells <- function(cells, model_tr, map, runs) {
  ens <- model_tr |>
    dplyr::summarize(
      model_mean = mean(value), model_median = stats::median(value),
      model_q05 = unname(stats::quantile(value, 0.05)),
      model_q95 = unname(stats::quantile(value, 0.95)),
      n_members = dplyr::n(),
      .by = c(sitename, treatment_id, obs_variable, mapping, min_date, max_date, model_date)
    )
  cm <- dplyr::inner_join(cells, dplyr::select(map, sitename, obs_variable, mapping,
                                               model_variable, operator, comparison_unit,
                                               primary, calibration_role),
                          by = c("sitename", "obs_variable"), relationship = "many-to-many")
  off <- dplyr::distinct(cm[cm$obs_unit != cm$comparison_unit, ],
                         sitename, obs_variable, obs_unit, comparison_unit)
  if (nrow(off) > 0L) {
    stop("observed unit differs from the map's comparison unit: ",
         paste0(off$sitename, " ", off$obs_variable, " is ", off$obs_unit, ", map says ",
                off$comparison_unit, collapse = "; "))
  }
  out <- dplyr::left_join(cm, ens, by = c("sitename", "treatment_id", "obs_variable",
                                          "mapping", "min_date", "max_date"))
  window <- runs |>
    dplyr::summarize(start = as.Date(paste0(min(start_year), "-01-01")),
                     end = as.Date(paste0(max(end_year), "-12-31")),
                     run_label = paste(unique(run_label), collapse = " + "),
                     calibrated = all(calibrated), .by = c(sitename, treatment_id))
  out <- dplyr::left_join(out, window, by = c("sitename", "treatment_id"))
  out$note <- ifelse(!is.na(out$model_mean), NA_character_,
                     ifelse(out$min_date < out$start | out$max_date > out$end,
                            paste("outside run window", out$start, "to", out$end),
                            "no model value"))
  dplyr::select(out, -start, -end) |>
    dplyr::arrange(sitename, obs_variable, mapping, treatment_id, min_date)
}

##' Bias, MAE, RMSE of the ensemble mean and the share of observed means inside
##' the ensemble 5 to 95% range, per site and per treatment.
skill_metrics <- function(aligned) {
  a <- aligned[!is.na(aligned$model_mean), ]
  score <- function(d) {
    err <- d$model_mean - d$obs_mean
    tibble::tibble(
      n_cells = nrow(d), obs_mean = mean(d$obs_mean), model_mean = mean(d$model_mean),
      bias = mean(err), mae = mean(abs(err)), rmse = sqrt(mean(err^2)),
      coverage90 = mean(d$obs_mean >= d$model_q05 & d$obs_mean <= d$model_q95)
    )
  }
  grp <- c("sitename", "obs_variable", "mapping", "comparison_unit", "primary",
           "calibration_role")
  site <- a |> dplyr::reframe(score(dplyr::pick(dplyr::everything())), .by = dplyr::all_of(grp))
  site$treatment_id <- "all"
  trt <- a |> dplyr::reframe(score(dplyr::pick(dplyr::everything())),
                             .by = dplyr::all_of(c(grp, "treatment_id")))
  dplyr::bind_rows(site, trt) |>
    dplyr::relocate(treatment_id, .after = mapping) |>
    dplyr::arrange(sitename, obs_variable, dplyr::desc(primary), mapping,
                   treatment_id != "all", treatment_id)
}

##' Paired treatment effects, practice minus baseline, observed and modelled.
##'
##' `treatment_id_1` of a pair is the baseline and `treatment_id_2` the practice.
##' Per date, the observed effect is the difference of the cell means with the
##' two cell standard errors added in quadrature (independent plots); the
##' modelled effect is the member by member difference, members being one
##' parameter draw across treatments. Where a pair has three or more dates a
##' period row averages the per date effects; its observed standard error is the
##' spread of the per date effects over the square root of their number, as in
##' the calibration's period_mean_contrast.
treatment_effects <- function(aligned, model_tr, pairs) {
  rows <- lapply(seq_len(nrow(pairs)), function(i) {
    p <- pairs[i, ]
    o1 <- aligned[aligned$treatment_id == p$treatment_id_1 & !is.na(aligned$model_mean), ]
    o2 <- aligned[aligned$treatment_id == p$treatment_id_2 & !is.na(aligned$model_mean), ]
    k <- c("sitename", "obs_variable", "mapping", "min_date", "max_date", "model_date")
    o <- dplyr::inner_join(o1, o2, by = k, suffix = c("_1", "_2"))
    if (nrow(o) == 0L) return(NULL)
    o <- dplyr::transmute(o, dplyr::across(dplyr::all_of(k)),
                          comparison_unit = comparison_unit_1,
                          calibration_role = calibration_role_1, primary = primary_1,
                          obs_effect = obs_mean_2 - obs_mean_1,
                          obs_effect_se = sqrt(obs_se_1^2 + obs_se_2^2))
    m <- dplyr::inner_join(
      model_tr[model_tr$treatment_id == p$treatment_id_1, ],
      model_tr[model_tr$treatment_id == p$treatment_id_2, ],
      by = c(k, "member"), suffix = c("_1", "_2")
    )
    m$effect <- m$value_2 - m$value_1
    m <- dplyr::semi_join(m, o, by = k)
    per_date <- dplyr::left_join(
      o,
      dplyr::summarize(m, model_effect_mean = mean(effect),
                       model_effect_q05 = unname(stats::quantile(effect, 0.05)),
                       model_effect_q95 = unname(stats::quantile(effect, 0.95)),
                       .by = dplyr::all_of(k)),
      by = k
    )
    per_date$period <- as.character(per_date$min_date)
    groups <- c("sitename", "obs_variable", "mapping")
    n_dates <- dplyr::count(per_date, dplyr::across(dplyr::all_of(groups)), name = "k")
    n_dates <- n_dates[n_dates$k >= 3L, ]
    if (nrow(n_dates) == 0L) {
      return(dplyr::mutate(per_date, pair_id = p$pair_id, baseline = p$treatment_id_1,
                           practice = p$treatment_id_2,
                           comparison_factor = p$comparison_factor, .before = 1))
    }
    period_obs <- per_date |>
      dplyr::semi_join(n_dates, by = groups) |>
      dplyr::summarize(
        period = paste("mean", format(min(min_date), "%Y"), "to", format(max(max_date), "%Y")),
        comparison_unit = dplyr::first(comparison_unit),
        calibration_role = dplyr::first(calibration_role), primary = dplyr::first(primary),
        obs_effect_se = stats::sd(obs_effect) / sqrt(dplyr::n()),
        obs_effect = mean(obs_effect), .by = dplyr::all_of(groups)
      )
    period_model <- m |>
      dplyr::semi_join(period_obs, by = groups) |>
      dplyr::summarize(effect = mean(effect), .by = dplyr::all_of(c(groups, "member"))) |>
      dplyr::summarize(model_effect_mean = mean(effect),
                       model_effect_q05 = unname(stats::quantile(effect, 0.05)),
                       model_effect_q95 = unname(stats::quantile(effect, 0.95)),
                       .by = dplyr::all_of(groups))
    period <- dplyr::left_join(period_obs, period_model, by = groups)
    dplyr::bind_rows(per_date, period) |>
      dplyr::mutate(pair_id = p$pair_id, baseline = p$treatment_id_1,
                    practice = p$treatment_id_2, comparison_factor = p$comparison_factor,
                    .before = 1)
  })
  out <- dplyr::bind_rows(rows)
  if (nrow(out) == 0L) return(out)
  out |>
    dplyr::mutate(effect_error = model_effect_mean - obs_effect,
                  same_sign = sign(model_effect_mean) == sign(obs_effect),
                  obs_in_model90 = obs_effect >= model_effect_q05 & obs_effect <= model_effect_q95) |>
    dplyr::select(pair_id, baseline, practice, comparison_factor, sitename, obs_variable,
                  mapping, primary, calibration_role, period, model_date, comparison_unit,
                  obs_effect, obs_effect_se, model_effect_mean, model_effect_q05,
                  model_effect_q95, effect_error, same_sign, obs_in_model90)
}
