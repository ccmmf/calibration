#!/usr/bin/env Rscript
# Align the extracted model values with the cal-val-data observations, score
# them, compute the paired treatment effects and draw the sim vs obs figures.
#
# run from the calibration repo root after extract_scc.R:
#   Rscript validation/align_plot.R --cal-val-data /path/to/cal-val-data

args <- optparse::parse_args(optparse::OptionParser(option_list = list(
  optparse::make_option("--cal-val-data", dest = "cal_val_data", default = NULL,
    help = "cal-val-data checkout root (reads data/observations.csv, data/treatment_pairs.csv)"),
  optparse::make_option("--data", default = "validation/data",
    help = "directory holding model_at_obs.csv and model_band.csv [default: %default]"),
  optparse::make_option("--phase-calendar", dest = "phase_calendar",
    default = "runs/russell_ranch/events_treatments/phase_year_summary.csv",
    help = "crop per rotation phase and year [default: %default]"),
  optparse::make_option("--outdir", default = "validation/output",
    help = "tables [default: %default]"),
  optparse::make_option("--figdir", default = "validation/figures",
    help = "figures [default: %default]")
)))
if (is.null(args$cal_val_data)) stop("--cal-val-data is required")

source(file.path("validation", "validation_helpers.R"))

runs <- read_runs("validation/runs.csv")
map <- read_variable_map("validation/variable_map.csv")
obs <- read_observations(file.path(args$cal_val_data, "data", "observations.csv"))
pairs <- readr::read_csv(file.path(args$cal_val_data, "data", "treatment_pairs.csv"),
                         col_types = readr::cols(.default = readr::col_character()),
                         progress = FALSE)
phase_calendar <- readr::read_csv(args$phase_calendar,
                                  col_types = readr::cols(.default = readr::col_character()),
                                  progress = FALSE)
model_at_obs <- readr::read_csv(file.path(args$data, "model_at_obs.csv"), col_types = readr::cols(
  member = readr::col_integer(), min_date = readr::col_date(), max_date = readr::col_date(),
  model_date = readr::col_date(), value_native = readr::col_double(),
  .default = readr::col_character()
), progress = FALSE)
band <- readr::read_csv(file.path(args$data, "model_band.csv"), col_types = readr::cols(
  date = readr::col_date(), n_members = readr::col_integer(), mean = readr::col_double(),
  q05 = readr::col_double(), q50 = readr::col_double(), q95 = readr::col_double(),
  .default = readr::col_character()
), progress = FALSE)

cells <- observation_cells(obs, map, runs)
model_tr <- treatment_values(model_at_obs, map, phase_calendar)
aligned <- align_cells(cells, model_tr, map, runs)
metrics <- skill_metrics(aligned)

simulated <- unique(runs$treatment_id)
valid_pairs <- pairs[pairs$use_for_validation %in% "TRUE" &
                       pairs$treatment_id_1 %in% simulated & pairs$treatment_id_2 %in% simulated, ]
effects <- treatment_effects(aligned, model_tr, valid_pairs)

dir.create(args$outdir, showWarnings = FALSE, recursive = TRUE)
dir.create(args$figdir, showWarnings = FALSE, recursive = TRUE)
num <- function(d) {
  dplyr::mutate(d, dplyr::across(dplyr::where(~ is.double(.x) && !inherits(.x, "Date")), ~ signif(.x, 5)))
}
readr::write_csv(num(aligned), file.path(args$outdir, "aligned.csv"), na = "")
readr::write_csv(num(metrics), file.path(args$outdir, "metrics.csv"), na = "")
readr::write_csv(num(effects), file.path(args$outdir, "treatment_effects.csv"), na = "")
message(sum(!is.na(aligned$model_mean)), " of ", nrow(aligned), " aligned rows have a model value; ",
        nrow(effects), " treatment effect rows")

# ---- figures ---------------------------------------------------------------
MODEL_COL <- "#2a78d6"
OBS_COL <- "#eb6834"

# band rows in the comparison unit of the site's mapping that uses them
band_in_units <- function(site, model_variable, phase = NULL) {
  mp <- map[map$sitename == site & map$model_variable == model_variable & !is.na(map$band), ][1, ]
  b <- band[band$sitename == site & band$model_variable == model_variable, ]
  if (!is.null(phase)) b <- b[b$phase %in% phase, ]
  dplyr::mutate(b, dplyr::across(c(mean, q05, q50, q95),
                                 ~ convert_model(.x, mp$factor, mp$carbon_fraction)))
}

obs_points <- function(site, variable) {
  a <- aligned[aligned$sitename == site & aligned$obs_variable == variable & aligned$primary, ]
  a$date <- model_date(a$min_date, a$max_date)
  a$compared <- ifelse(is.na(a$model_mean), "outside the run", "compared")
  a
}

soc_plot <- function(site, phase = NULL, ncol = 4) {
  soil <- band_in_units(site, "soil", phase)
  total <- band_in_units(site, "soil_plus_litter", phase)
  variable <- unique(map$obs_variable[map$sitename == site & map$model_variable == "soil"])
  pts <- obs_points(site, variable)
  ggplot2::ggplot() +
    ggplot2::geom_ribbon(data = soil, ggplot2::aes(date, ymin = q05, ymax = q95),
                         fill = MODEL_COL, alpha = 0.25) +
    ggplot2::geom_line(data = soil, ggplot2::aes(date, q50, linetype = "soil"),
                       colour = MODEL_COL, linewidth = 0.5) +
    ggplot2::geom_line(data = total, ggplot2::aes(date, q50, linetype = "soil + litter"),
                       colour = MODEL_COL, linewidth = 0.4) +
    ggplot2::geom_pointrange(data = pts,
      ggplot2::aes(date, obs_mean, ymin = obs_mean - obs_se, ymax = obs_mean + obs_se,
                   shape = compared),
      colour = OBS_COL, fill = "white", size = 0.3, linewidth = 0.4) +
    ggplot2::scale_linetype_manual(name = "model median",
                                   values = c("soil" = "solid", "soil + litter" = "22")) +
    ggplot2::scale_shape_manual(name = "observed mean ± 1 SE",
                                values = c("compared" = 16, "outside the run" = 21)) +
    ggplot2::facet_wrap(~treatment_id, ncol = ncol) +
    ggplot2::labs(x = NULL, y = "soil organic carbon, 0 to 30 cm (Mg C ha-1)") +
    ggplot2::theme_minimal(base_size = 10) +
    ggplot2::theme(legend.position = "bottom", panel.grid.minor = ggplot2::element_blank())
}

save <- function(p, name, width, height) {
  ggplot2::ggsave(file.path(args$figdir, name), p, width = width, height = height, dpi = 150,
                  bg = "white")
}

save(soc_plot("salinas_socs") +
       ggplot2::labs(subtitle = "Salinas SOCS: calibrated model, fitted to these 2005 to 2011 stocks; band: 5 to 95% of 50 members"),
     "salinas_soc.png", 10, 5.5)
save(soc_plot("modesto_almond_usda", ncol = 2) +
       ggplot2::labs(subtitle = "Modesto: calibrated model, not fitted here; observed stock = total C x ring bulk density x 30 cm"),
     "modesto_soc.png", 8, 3.8)
save(soc_plot("russell_ranch_davis", phase = "mean", ncol = 1) +
       ggplot2::labs(subtitle = "Russell Ranch conv_corn_tomato: uncalibrated model; mean of the two rotation phase runs, 20 members"),
     "russell_soc.png", 8, 4)

n2o_band <- band_in_units("modesto_almond_usda", "N2O_flux")
n2o_obs <- obs_points("modesto_almond_usda", "N2O_flux")
n2o_model <- n2o_obs[!is.na(n2o_obs$model_mean), ]
save(ggplot2::ggplot() +
       ggplot2::geom_ribbon(data = n2o_band, ggplot2::aes(date, ymin = q05, ymax = q95),
                            fill = MODEL_COL, alpha = 0.25) +
       ggplot2::geom_line(data = n2o_band, ggplot2::aes(date, q50), colour = MODEL_COL,
                          linewidth = 0.4) +
       ggplot2::geom_linerange(data = n2o_model,
         ggplot2::aes(date, ymin = model_q05, ymax = model_q95, colour = "model, 00:00 step 5 to 95%"),
         linewidth = 0.8, position = ggplot2::position_nudge(x = -2)) +
       ggplot2::geom_pointrange(data = n2o_obs,
         ggplot2::aes(date, obs_mean, ymin = obs_mean - obs_se, ymax = obs_mean + obs_se,
                      colour = "observed mean ± 1 SE"),
         size = 0.3, linewidth = 0.4, position = ggplot2::position_nudge(x = 2)) +
       ggplot2::scale_colour_manual(name = NULL, values = c("model, 00:00 step 5 to 95%" = MODEL_COL,
                                                            "observed mean ± 1 SE" = OBS_COL)) +
       ggplot2::facet_wrap(~treatment_id, ncol = 2) +
       ggplot2::coord_cartesian(xlim = as.Date(c("2018-11-01", "2019-09-01"))) +
       ggplot2::labs(x = NULL, y = "N2O flux (g N2O-N ha-1 day-1)",
                     subtitle = "Modesto N2O, emitter-level chamber flux, held out of the calibration; band: daily mean, 5 to 95% of 50 members") +
       ggplot2::theme_minimal(base_size = 10) +
       ggplot2::theme(legend.position = "bottom", panel.grid.minor = ggplot2::element_blank()),
     "modesto_n2o.png", 9, 4)

corn <- aligned[aligned$sitename == "russell_ranch_davis" &
                  aligned$obs_variable == "aboveground_dry_biomass", ]
corn$year <- as.integer(format(corn$min_date, "%Y"))
save(ggplot2::ggplot(corn, ggplot2::aes(year)) +
       ggplot2::geom_linerange(ggplot2::aes(ymin = model_q05, ymax = model_q95,
                                            colour = "model peak AGB, 5 to 95%"),
                               linewidth = 0.8, position = ggplot2::position_nudge(x = -0.15)) +
       ggplot2::geom_pointrange(ggplot2::aes(y = obs_mean, ymin = obs_mean - obs_se,
                                             ymax = obs_mean + obs_se,
                                             colour = "observed mean ± 1 SE"),
                                size = 0.3, linewidth = 0.4,
                                position = ggplot2::position_nudge(x = 0.15)) +
       ggplot2::scale_colour_manual(name = NULL, values = c("model peak AGB, 5 to 95%" = MODEL_COL,
                                                            "observed mean ± 1 SE" = OBS_COL)) +
       ggplot2::labs(x = NULL, y = "corn aboveground dry biomass (kg ha-1)",
                     subtitle = "Russell Ranch corn: uncalibrated model; peak AGB / 0.45 g C per g dry matter, phase growing corn that year") +
       ggplot2::theme_minimal(base_size = 10) +
       ggplot2::theme(legend.position = "bottom", panel.grid.minor = ggplot2::element_blank()),
     "russell_corn_biomass.png", 8, 4)

eff <- effects[grepl("^mean", effects$period) | effects$obs_variable == MODESTO_DERIVED_STOCK, ]
eff$label <- paste0(eff$practice, " - ", eff$baseline)
eff$panel <- paste0(eff$sitename, ": ", eff$obs_variable, " (", eff$comparison_unit, ")")
save(ggplot2::ggplot(eff, ggplot2::aes(y = label)) +
       ggplot2::geom_vline(xintercept = 0, colour = "grey60", linewidth = 0.3) +
       ggplot2::geom_linerange(ggplot2::aes(xmin = model_effect_q05, xmax = model_effect_q95,
                                            colour = "model, 5 to 95% of members"),
                               linewidth = 0.8, position = ggplot2::position_nudge(y = 0.12)) +
       ggplot2::geom_point(ggplot2::aes(x = model_effect_mean, colour = "model, 5 to 95% of members"),
                           size = 1.6, position = ggplot2::position_nudge(y = 0.12)) +
       ggplot2::geom_pointrange(ggplot2::aes(x = obs_effect, xmin = obs_effect - obs_effect_se,
                                             xmax = obs_effect + obs_effect_se,
                                             colour = "observed ± 1 SE"),
                                size = 0.3, linewidth = 0.4,
                                position = ggplot2::position_nudge(y = -0.12)) +
       ggplot2::scale_colour_manual(name = NULL, values = c("model, 5 to 95% of members" = MODEL_COL,
                                                            "observed ± 1 SE" = OBS_COL)) +
       ggplot2::facet_wrap(~ panel + mapping, scales = "free", ncol = 2) +
       ggplot2::labs(x = "effect, practice minus baseline", y = NULL,
                     subtitle = "Practice minus baseline: Salinas 2005 to 2011 mean, Modesto N2O mean of 9 dates, Modesto soil carbon August 2019") +
       ggplot2::theme_minimal(base_size = 9) +
       ggplot2::theme(legend.position = "bottom", panel.grid.minor = ggplot2::element_blank()),
     "treatment_effects.png", 10, 7)
