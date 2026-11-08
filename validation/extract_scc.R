#!/usr/bin/env Rscript
# Read the validation runs' SIPNET output into two compact tables, on the
# machine that holds the runs (SCC). Nothing here compares with observations;
# align_plot.R does that locally from these two files.
#
#   model_at_obs.csv  one row per run, member, mapping and observation window:
#                     the model value the operator reads, in the model's unit
#   model_band.csv    ensemble quantiles over time for the plots: stocks at the
#                     00:00 step every 7 days, N2O as the mean of each day
#
# run from the calibration repo root:
#   Rscript validation/extract_scc.R \
#     --observations /path/to/cal-val-data/data/observations.csv \
#     --root /projectnb/dietzelab/ccmmf/usr --outdir validation/data

args <- optparse::parse_args(optparse::OptionParser(option_list = list(
  optparse::make_option("--runs", default = "validation/runs.csv",
    help = "which run covers each site and treatment [default: %default]"),
  optparse::make_option("--map", default = "validation/variable_map.csv",
    help = "observation to model variable mapping [default: %default]"),
  optparse::make_option("--observations", default = NULL,
    help = "cal-val-data data/observations.csv"),
  optparse::make_option("--root", default = Sys.getenv("CCMMF_USR_ROOT"),
    help = "directory the out_dir paths in runs.csv are relative to [default: $CCMMF_USR_ROOT]"),
  optparse::make_option("--outdir", default = "validation/data",
    help = "where the two tables go [default: %default]")
)))
if (is.null(args$observations) || !nzchar(args$root)) {
  stop("--observations and --root (or CCMMF_USR_ROOT) are required")
}

source(file.path("validation", "validation_helpers.R"))
PEcAn.logger::logger.setLevel("WARN")

runs <- read_runs(args$runs)
map <- read_variable_map(args$map)
cells <- observation_cells(read_observations(args$observations), map, runs)

POOLS <- c("soil", "litter", "soil_plus_litter")
POOL_SOURCES <- c("TotSoilCarb", "litter_carbon_content", "soil_organic_carbon_content")

read_member <- function(dir, start_year, end_year, model_vars) {
  wanted <- unique(c(if (any(model_vars %in% POOLS)) POOL_SOURCES,
                     setdiff(model_vars, POOLS)))
  nc <- ncdf4::nc_open(file.path(dir, paste0(start_year, ".nc")))
  present <- names(nc$var)
  ncdf4::nc_close(nc)
  absent <- setdiff(setdiff(wanted, "soil_organic_carbon_content"), present)
  if (length(absent) > 0L) stop(dir, " has no ", paste(absent, collapse = ", "))
  o <- PEcAn.utils::read.output(
    runid = basename(dir), outdir = dir, start.year = start_year, end.year = end_year,
    variables = intersect(wanted, present), dataframe = TRUE, verbose = FALSE
  )
  if (nrow(o) == 0L) stop("no output read from ", dir)
  soil_pools(o)
}

# the band series: a stock at the 00:00 step every 7 days from the run start, a
# flux as the mean of each day
band_series <- function(o, var, band) {
  day <- as.Date(o$posix, tz = "UTC")
  if (band == "weekly") {
    at <- seq(min(day), max(day), by = 7)
    tibble::tibble(date = at, value = o[[var]][match(at, day)])
  } else if (band == "daily") {
    s <- stats::aggregate(o[[var]], list(date = day), mean)
    tibble::tibble(date = s$date, value = s$x)
  } else {
    stop("unknown band '", band, "'")
  }
}

at_obs <- list()
series <- list()
for (i in seq_len(nrow(runs))) {
  r <- runs[i, ]
  site_map <- map[map$sitename == r$sitename, ]
  start <- as.Date(paste0(r$start_year, "-01-01"))
  end <- as.Date(paste0(r$end_year, "-12-31"))
  win <- cells[cells$sitename == r$sitename & cells$treatment_id == r$treatment_id, ]
  inside <- win$min_date >= start & win$max_date <= end
  message(r$sitename, " ", r$treatment_id, " ", ifelse(is.na(r$phase), "", r$phase), ": ", sum(inside),
          " observation window(s) inside ", start, " to ", end, ", ", sum(!inside), " outside")
  win <- win[inside, ]
  run_root <- file.path(args$root, r$out_dir)
  members <- list.files(run_root, pattern = r$member_pattern)
  if (length(members) == 0L) stop("no member runs match ", r$member_pattern, " in ", run_root)
  for (m in members) {
    member <- as.integer(sub("^ENS-0*([0-9]+)-.*", "\\1", m))
    o <- read_member(file.path(run_root, m), r$start_year, r$end_year, site_map$model_variable)
    for (j in seq_len(nrow(site_map))) {
      mp <- site_map[j, ]
      w <- win[win$obs_variable == mp$obs_variable, ]
      if (nrow(w) > 0L) {
        vals <- vapply(seq_len(nrow(w)), function(k) {
          value_at(o$posix, o[[mp$model_variable]], w$min_date[k], w$max_date[k], mp$operator)
        }, numeric(1))
        at_obs[[length(at_obs) + 1L]] <- tibble::tibble(
          sitename = r$sitename, treatment_id = r$treatment_id, phase = r$phase,
          run_label = r$run_label, member = member, obs_variable = mp$obs_variable,
          mapping = mp$mapping, model_variable = mp$model_variable, operator = mp$operator,
          min_date = w$min_date, max_date = w$max_date,
          model_date = model_date(w$min_date, w$max_date),
          value_native = vals, model_unit = mp$model_unit
        )
      }
    }
    bands <- dplyr::distinct(site_map[!is.na(site_map$band), ], model_variable, band, phase_rule)
    for (j in seq_len(nrow(bands))) {
      s <- band_series(o, bands$model_variable[j], bands$band[j])
      series[[length(series) + 1L]] <- tibble::tibble(
        sitename = r$sitename, treatment_id = r$treatment_id, phase = r$phase,
        phase_rule = bands$phase_rule[j], member = member,
        model_variable = bands$model_variable[j], band = bands$band[j],
        date = s$date, value = s$value
      )
    }
  }
}
at_obs <- dplyr::bind_rows(at_obs)
series <- dplyr::bind_rows(series)

# a treatment run as rotation phases also gets a band of the member by member
# phase mean, the quantity its observations are compared with
phased <- series[!is.na(series$phase_rule) & series$phase_rule == "mean", ]
if (nrow(phased) > 0L) {
  phase_mean <- phased |>
    dplyr::summarize(value = mean(value), n_phases = dplyr::n(),
                     .by = c(sitename, treatment_id, phase_rule, member, model_variable,
                             band, date))
  if (any(phase_mean$n_phases != length(unique(phased$phase)))) {
    stop("a phase mean date is missing a phase")
  }
  series <- dplyr::bind_rows(series, dplyr::mutate(dplyr::select(phase_mean, -n_phases),
                                                   phase = "mean"))
}
band <- series |>
  dplyr::summarize(
    n_members = dplyr::n(), mean = mean(value),
    q05 = unname(stats::quantile(value, 0.05)), q50 = stats::median(value),
    q95 = unname(stats::quantile(value, 0.95)),
    .by = c(sitename, treatment_id, phase, model_variable, band, date)
  )

dir.create(args$outdir, showWarnings = FALSE, recursive = TRUE)
readr::write_csv(at_obs, file.path(args$outdir, "model_at_obs.csv"), na = "")
readr::write_csv(band, file.path(args$outdir, "model_band.csv"), na = "")
message("wrote ", nrow(at_obs), " model_at_obs rows and ", nrow(band), " model_band rows to ",
        args$outdir)
