# Copy of extract_jan1.R for the SIPNET main rerun (2026-12-24, fullrun_main_20261224), with GPP and max LAI added; run on
# both the main pass and the jan1 pass so the two can be compared arm by arm. All 15 arms by default. Fertilizer N and C from each arm's events
# (events.in fert = orgN orgC minN, g m-2).
# usage: Rscript extract_jan1.R <fullrun_dir> <cores> [arm ...]   (EXTRACT_OUT sets the output file)
# Pools (model2netcdf.SIPNET in env 1.18 and in PEcAn develop both write TotSoilCarb = soil + litter, and litter_carbon_content):
#   soil_only_* = TotSoilCarb - litter_carbon_content; litter_* = litter_carbon_content; soil_litter_* = TotSoilCarb.
#   soc_start/soc_end/dsoc are TotSoilCarb (soil + litter) under their old names, kept because
#   calibration reports/R/build_practice_v55.R (organization#288) reads them.
# Units: stocks Mg C/ha; N2O kg N/ha and CH4 kg C/ha (cumulative); NPP Mg C/ha (cumulative);
# harvested C Mg C/ha = sum over harv events of the removal fraction x AGB on the step before the harvest day;
# agb0 = AGB at the first output step (standing biomass from the initial conditions).
args <- commandArgs(trailingOnly = TRUE)
R <- args[[1]]; cores <- as.integer(args[[2]])
arms <- if (length(args) > 2) args[-(1:2)] else c("baseline", "cover_none", "cover_none_split", "cover_annual",
          "tillage_reference", "tillage_zero", "tillage_reduced", "fertilizer_reference", "organic_substitution",
          "mineral_N_zero", "mineral_N_half", "mineral_N_one_half", "rice_irrigated_reference", "rice_one_dry", "rice_two_dry")
step_s <- 3 * 3600
ferts <- function(ev) {
  l <- trimws(readLines(ev)); p <- strsplit(l[nzchar(l)], "[[:space:]]+")
  f <- Filter(function(x) length(x) >= 6 && x[3] == "fert", p)
  if (!length(f)) return(c(orgN = 0, orgC = 0, minN = 0))
  m <- matrix(as.numeric(unlist(lapply(f, `[`, 4:6))), ncol = 3, byrow = TRUE)
  c(orgN = sum(m[, 1]), orgC = sum(m[, 2]), minN = sum(m[, 3]))
}
harvests <- function(ev) {
  l <- trimws(readLines(ev)); l <- l[nzchar(l)]
  p <- strsplit(l, "[[:space:]]+")
  h <- Filter(function(x) length(x) >= 4 && x[3] == "harv", p)
  if (!length(h)) return(data.frame(date = as.Date(character()), frac = numeric()))
  data.frame(date = as.Date(sprintf("%s-01-01", sapply(h, `[`, 1))) + as.integer(sapply(h, `[`, 2)) - 1,
             frac = as.numeric(sapply(h, `[`, 4)))
}
one <- function(a, dirname) {
  k <- as.integer(sub("^ENS-([0-9]+)-.*$", "\\1", dirname)); s <- sub("^ENS-[0-9]+-", "", dirname)
  m <- sprintf("%03d", k)
  files <- file.path(R, "runs", a, "output", "out", dirname, paste0(2016:2023, ".nc"))
  base <- data.frame(arm = a, member = m, site_id = s, years_ok = sum(file.exists(files)))
  if (base$years_ok < 8) return(base)
  d <- do.call(rbind, lapply(files, function(f) {
    nc <- ncdf4::nc_open(f); on.exit(ncdf4::nc_close(nc))
    yr <- as.integer(sub(".nc", "", basename(f), fixed = TRUE)); t <- ncdf4::ncvar_get(nc, "time")
    data.frame(date = as.Date(sprintf("%d-01-01", yr)) + floor(t),
               soc = as.vector(ncdf4::ncvar_get(nc, "TotSoilCarb")), n2o = as.vector(ncdf4::ncvar_get(nc, "N2O_flux")),
               ch4 = as.vector(ncdf4::ncvar_get(nc, "CH4_flux")), npp = as.vector(ncdf4::ncvar_get(nc, "NPP")),
               agb = as.vector(ncdf4::ncvar_get(nc, "AGB")), gpp = as.vector(ncdf4::ncvar_get(nc, "GPP")),
               lai = as.vector(ncdf4::ncvar_get(nc, "LAI")),
               litter = as.vector(ncdf4::ncvar_get(nc, "litter_carbon_content")))
  }))
  evf <- file.path(R, "runs", a, "events", paste0("events-", m, "-", s, ".in"))
  h <- harvests(evf); fz <- ferts(evf)
  hc <- 0
  for (i in seq_len(nrow(h))) { j <- which(d$date < h$date[i]); if (length(j)) hc <- hc + h$frac[i] * d$agb[max(j)] }
  cbind(base, data.frame(
    nonfinite = sum(!is.finite(as.matrix(d[, c("soc", "n2o", "ch4", "npp", "agb", "litter")]))),
    first_nonfinite_soc = if (all(is.finite(d$soc))) NA_character_ else as.character(min(d$date[!is.finite(d$soc)])),
    gpp_MgC_ha = sum(d$gpp, na.rm = TRUE) * step_s * 10, max_lai = suppressWarnings(max(d$lai, na.rm = TRUE)),
    agb0_MgC_ha = d$agb[1] * 10, soc_start_MgC_ha = d$soc[1] * 10, soc_end_MgC_ha = d$soc[nrow(d)] * 10,
    dsoc_MgC_ha = (d$soc[nrow(d)] - d$soc[1]) * 10, n2o_kgN_ha = sum(d$n2o, na.rm = TRUE) * step_s * 1e4,
    ch4_kgC_ha = sum(d$ch4, na.rm = TRUE) * step_s * 1e4, npp_MgC_ha = sum(d$npp, na.rm = TRUE) * step_s * 10,
    harvC_MgC_ha = hc * 10, n_harv = nrow(h),
    npp_2016_MgC_ha = sum(d$npp[format(d$date, "%Y") == "2016"], na.rm = TRUE) * step_s * 10,
    agb_end2016_MgC_ha = d$agb[max(which(format(d$date, "%Y") == "2016"))] * 10,
    litter_start_MgC_ha = d$litter[1] * 10, litter_end_MgC_ha = d$litter[nrow(d)] * 10,
    d_litter_MgC_ha = (d$litter[nrow(d)] - d$litter[1]) * 10,
    soil_only_start_MgC_ha = (d$soc[1] - d$litter[1]) * 10, soil_only_end_MgC_ha = (d$soc[nrow(d)] - d$litter[nrow(d)]) * 10,
    d_soil_only_MgC_ha = ((d$soc[nrow(d)] - d$litter[nrow(d)]) - (d$soc[1] - d$litter[1])) * 10,
    soil_litter_start_MgC_ha = d$soc[1] * 10, soil_litter_end_MgC_ha = d$soc[nrow(d)] * 10,
    d_soil_litter_MgC_ha = (d$soc[nrow(d)] - d$soc[1]) * 10,
    fert_minN_kgN_ha = fz[["minN"]] * 10, fert_orgN_kgN_ha = fz[["orgN"]] * 10, fert_orgC_kgC_ha = fz[["orgC"]] * 10))
}
jobs <- do.call(rbind, lapply(arms, function(a) {
  dirs <- list.files(file.path(R, "runs", a, "output", "out"), pattern = "^ENS-")
  if (length(dirs)) data.frame(a = a, d = dirs) else NULL
}))
res <- parallel::mclapply(seq_len(nrow(jobs)), function(i) one(jobs$a[i], jobs$d[i]), mc.cores = cores)
bad <- vapply(res, inherits, logical(1), "try-error"); if (any(bad)) stop(sum(bad), " extraction errors: ", res[bad][[1]])
cols <- names(res[[which.max(vapply(res, ncol, 1L))]])
res <- do.call(rbind, lapply(res, function(x) { for (n in setdiff(cols, names(x))) x[[n]] <- NA; x[cols] }))
out <- Sys.getenv("EXTRACT_OUT", file.path(R, "analysis", "arm_totals_all.csv"))
write.csv(res, out, row.names = FALSE)
cat("rows", nrow(res), "\n"); print(table(res$arm, res$years_ok)); cat("nonfinite total", sum(res$nonfinite, na.rm = TRUE), "\n")
