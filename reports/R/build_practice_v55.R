# Practice contrasts from the paired V5.5 ensemble against the synthesis targets (organization#288).
# Run from the repository root:
#   Rscript reports/R/build_practice_v55.R <analysis_dir>
#   Rscript reports/R/build_practice_v55.R <analysis_dir> --freeze=<source_dir>
# <analysis_dir> is the analysis/ folder of a paired contrast run (fullrun_* on SCC, or a local copy).
# Without --freeze the files are checked against reports/data/statewide_v55/manifest.json and the build
# stops on any difference. --freeze records a new run's checksums, with <source_dir> as their origin,
# then builds. Before freezing a new run, update the excluded-run counts checked after the site sets and
# the excluded-runs bullet in statewide_effects.qmd to that run, or the build stops. No model is run.
args <- commandArgs(trailingOnly = TRUE)
freeze <- sub("^--freeze=", "", grep("^--freeze=", args, value = TRUE))
inputs <- grep("^--", args, value = TRUE, invert = TRUE)
if (length(inputs) != 1 || !dir.exists(inputs) || length(freeze) > 1) {
  stop("usage: Rscript reports/R/build_practice_v55.R <analysis_dir> [--freeze=<source_dir>]")
}
data_dir <- "reports/data/statewide_v55"
archive_dir <- "reports/data/statewide"
out <- "reports/generated/v55"
dir.create(out, recursive = TRUE, showWarnings = FALSE)
run_files <- c("contrast_summary.md", "contrast_by_site_member_v2.csv", "contrast_overall_v2.csv",
               "cover_per_site_year_v2.csv", "arm_totals_full.csv", "arm_totals_batch2.csv",
               "n2o_ef_by_site_member.csv", "n2o_ef_summary.csv", "events_identical.csv",
               "excluded_runs_main.csv")
repo_files <- c("site_year_class_v55.csv", "eligible_pairs_v55.csv")
sha <- function(f) digest::digest(file = f, algo = "sha256")
manifest_file <- file.path(data_dir, "manifest.json")
if (length(freeze)) {
  missing <- run_files[!file.exists(file.path(inputs, run_files))]
  if (length(missing)) stop("not in ", inputs, ": ", paste(missing, collapse = ", "))
  old <- if (file.exists(manifest_file)) jsonlite::fromJSON(manifest_file) else list()
  # Files kept in the repository keep their recorded checksums, so a change to one still stops the build.
  kept <- if (is.null(old$files)) NULL else old$files[old$files$location == "repo", ]
  new_repo <- setdiff(repo_files, kept$file)
  writeLines(jsonlite::toJSON(list(
    run_id = basename(dirname(sub("/$", "", freeze))),
    frozen_utc = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
    scope = paste("Paired V5.5 practice contrasts: the analysis/ folder of a contrasts_v55 run, whose",
                  "contrast_summary.md records its configuration. site_year_class_v55.csv and",
                  "eligible_pairs_v55.csv are the V5.5 eligibility recount for organization#288.",
                  "Synthesis targets are the archived report's frozen summarized_targets.csv."),
    files = rbind(
      data.frame(file = run_files, location = "run", source = paste0(sub("/$", "", freeze), "/", run_files),
                 sha256 = vapply(file.path(inputs, run_files), sha, character(1), USE.NAMES = FALSE)),
      kept,
      if (length(new_repo)) data.frame(file = new_repo, location = "repo",
        source = paste0("/projectnb/dietzelab/ccmmf/usr/adey2/tmp/contrasts_v55/out/", new_repo),
        sha256 = vapply(file.path(data_dir, new_repo), sha, character(1), USE.NAMES = FALSE)))),
    pretty = TRUE, auto_unbox = TRUE), manifest_file)
}
manifest <- jsonlite::fromJSON(manifest_file)
stopifnot(setequal(manifest$files$file, c(run_files, repo_files)))
for (i in seq_len(nrow(manifest$files))) {
  r <- manifest$files[i, ]
  f <- file.path(if (r$location == "run") inputs else data_dir, r$file)
  if (!identical(sha(f), r$sha256)) {
    stop(f, " does not match the manifest", if (r$location == "run") "; for a new run use --freeze=<source_dir>")
  }
}
# The synthesis targets and the archived scorecard are the files frozen with the archived report.
archive <- jsonlite::fromJSON(file.path(archive_dir, "manifest.json"))$files
for (f in c("summarized_targets.csv", "original_scorecard.csv")) {
  stopifnot(identical(sha(file.path(archive_dir, f)), archive$sha256[archive$file == f]))
}

# Numeric columns: R writes a missing value as NA, Python as nan or an empty field. Any other token that
# is not a number stops the build instead of turning into NA.
text_cols <- c("contrast", "subset", "variable", "group", "quantity", "arm", "member", "site_id", "treatment",
               "control", "year", "start", "harvest", "label", "first_nonfinite_soc")
read_run <- function(f) {
  x <- utils::read.csv(file.path(inputs, f), check.names = FALSE, stringsAsFactors = FALSE,
                       colClasses = "character")
  num <- setdiff(names(x), c(text_cols, grep("_methods$", names(x), value = TRUE)))
  x[num] <- lapply(num, function(n) {
    v <- x[[n]]
    y <- suppressWarnings(as.numeric(v))
    y[v == "nan"] <- NaN
    bad <- is.na(y) & !is.na(v) & !v %in% c("", "nan", "NaN")  # read.csv already reads NA as missing
    if (any(bad)) stop(f, ", column ", n, ": not a number: ", v[bad][1])
    y
  })
  x
}
sm <- read_run("contrast_by_site_member_v2.csv")
overall <- read_run("contrast_overall_v2.csv")
cover_year <- read_run("cover_per_site_year_v2.csv")
batch1 <- read_run("arm_totals_full.csv")
batch2 <- read_run("arm_totals_batch2.csv")
batch1[setdiff(names(batch2), names(batch1))] <- NA_real_
tot <- rbind(batch1, batch2[names(batch1)])
# A run that ends with NaN soil and litter C is left out of the soil C numbers, and so is its pair in
# that contrast; its N2O and CH4 are finite and kept. A run without output (SIPNET main stops on a stock
# below -1e-8 or on one day's harvests above the whole pool, or the run was never set up) drops its pairs
# from every number. Both are listed in excluded_runs.csv (see the run summary).
aborted <- tot$years_ok < 8
nan_soil <- !aborted & !is.na(tot$nonfinite) & tot$nonfinite > 0
excluded <- tot[aborted | nan_soil, c("arm", "member", "site_id")]
excluded$reason <- ifelse(aborted[aborted | nan_soil], "aborted, no output", "NaN soil C, N2O and CH4 kept")
detail <- utils::read.csv(file.path(inputs, "excluded_runs_main.csv"), colClasses = "character")
key <- function(x) paste(x$arm, x$member, x$site_id)
stopifnot(setequal(key(detail), key(excluded)))
excluded <- cbind(excluded, detail[match(key(excluded), key(detail)), c("cause", "stock", "value", "date")])
sm_bad <- !is.finite(sm$dsoc_MgC_ha)
stopifnot(all(paste(sm$member[sm_bad], sm$site_id[sm_bad]) %in% paste(excluded$member, excluded$site_id)))
sm <- sm[!sm_bad, ]
ef <- read_run("n2o_ef_by_site_member.csv")
ef_summary <- read_run("n2o_ef_summary.csv")
ident <- read_run("events_identical.csv")
site_years <- utils::read.csv(file.path(data_dir, "site_year_class_v55.csv"), stringsAsFactors = FALSE)
eligible <- utils::read.csv(file.path(data_dir, "eligible_pairs_v55.csv"), stringsAsFactors = FALSE)
targets <- utils::read.csv(file.path(archive_dir, "summarized_targets.csv"), stringsAsFactors = FALSE,
                           check.names = FALSE)
score <- utils::read.csv(file.path(archive_dir, "original_scorecard.csv"), stringsAsFactors = FALSE)
match_info <- utils::read.csv(file.path(data_dir, "evidence_match.csv"), stringsAsFactors = FALSE)
status <- utils::read.csv("reports/data/comparison_status_v55.csv", stringsAsFactors = FALSE)
ids <- match_info$pair_id
# Same status vocabulary and checks as the archived comparison (comparison_status.csv).
stopifnot(!anyDuplicated(ids), setequal(status$pair_id, ids), !anyDuplicated(status$pair_id),
          all(status$status %in% c("comparable", "qualified", "blocked")),
          all(nzchar(status$reason)), all(nzchar(status$follow_up)),
          !anyDuplicated(sm[c("contrast", "member", "site_id")]),
          !anyDuplicated(tot[c("arm", "member", "site_id")]),
          all(is.na(tot$soc_end_MgC_ha) == (aborted | nan_soil)),
          all(is.finite(tot$n2o_kgN_ha[!aborted])))
status <- status[match(ids, status$pair_id), ]
members <- sort(unique(sm$member))
n_members <- length(members)
stopifnot(n_members == length(unique(tot$member)))

# Site sets from the V5.5 recount. Cover and tillage are eligible where a crop year is annual or
# rice; organic substitution also needs V5.5 mineral N in such a year, which three of those sites
# never have in any member (printed by recount_v55.R); rice drying needs a rice crop year.
annual_sites <- as.character(unique(site_years$parcel_id[site_years$group %in% c("annual", "rice")]))
no_mineral_n <- c("589581", "285241", "597240")
organic_sites <- setdiff(annual_sites, no_mineral_n)
alfalfa_years <- tapply(site_years$pft %in% "alfalfa", site_years$parcel_id, sum)
n_fixing_sites <- names(alfalfa_years)[alfalfa_years >= 5]
rice_sites <- unique(tot$site_id[tot$arm == "rice_irrigated_reference"])
recount <- function(k, col = "sites") eligible[[col]][eligible$contrast == k]
# Sites with no complete run in any arm have no pairs left; they stay in the eligible counts.
gone_sites <- names(which(tapply(tot$years_ok == 8, tot$site_id, sum) == 0))
stopifnot(all(no_mineral_n %in% annual_sites),
          length(annual_sites) == recount("no_till"), length(annual_sites) == recount("cover"),
          length(organic_sites) == recount("organic_vs_mineral"),
          length(rice_sites) == recount("rice_one_dry"),
          all(setdiff(c(annual_sites, n_fixing_sites), gone_sites) %in% unique(sm$site_id)))
if (length(gone_sites)) message("sites with no complete run in any arm: ", paste(gone_sites, collapse = ", "))
# The excluded-runs bullet in statewide_effects.qmd quotes these counts. Before freezing a new run, update
# them here and in that bullet; otherwise the build stops here after --freeze has rewritten the manifest.
stopifnot(nrow(tot) == 24480, nrow(excluded) == 1837, !any(nan_soil),
          sum(grepl("^rounding size negative", excluded$cause)) == 808,
          sum(grepl("^negative stock at plant death", excluded$cause)) == 119,
          sum(grepl("^same day harvest", excluded$cause)) == 690,
          sum(grepl("^not configured", excluded$cause)) == 220,
          setequal(gone_sites, c("107465", "15499", "237955")),
          identical(intersect(gone_sites, c(annual_sites, n_fixing_sites, rice_sites)), "237955"))

# Each value is summarized once per member over the sites, then across the members.
over_members <- function(x, member, back = identity) {
  m <- tapply(x, member, mean)
  stopifnot(length(m) == n_members, all(is.finite(m)))
  back(c(mean = mean(m), p05 = stats::quantile(m, 0.05, names = FALSE),
         p95 = stats::quantile(m, 0.95, names = FALSE)))
}
pair <- function(treatment, control, sites = NULL) {
  trt <- tot[tot$arm == treatment, ]
  ctl <- tot[tot$arm == control, ]
  ctl <- ctl[match(paste(trt$member, trt$site_id), paste(ctl$member, ctl$site_id)), ]
  stopifnot(nrow(trt) > 0, !anyNA(ctl$site_id))
  keep <- if (is.null(sites)) rep(TRUE, nrow(trt)) else trt$site_id %in% sites
  keep <- keep & trt$years_ok == 8 & ctl$years_ok == 8  # an aborted run drops its pair
  list(t = trt[keep, ], c = ctl[keep, ])
}
contrast <- function(k, sites = NULL) {
  x <- sm[sm$contrast == k, ]
  if (is.null(sites)) x else x[x$site_id %in% sites, ]
}
completed <- function(treatment, control, sites = NULL) {
  x <- ident[ident$treatment == treatment & ident$control == control, ]
  if (!is.null(sites)) x <- x[x$site_id %in% sites, ]
  sum(x$identical == 0)
}

# The run's own summaries must be reproduced before anything is derived from its rows.
run_value <- function(k, v, subset = "all sites, zero where untreated") {
  overall$mean[overall$contrast == k & overall$subset == subset & overall$variable == v]
}
for (k in c("cover", "tillage_zero", "tillage_reduced", "organic_substitution", "rice_one_dry")) {
  stopifnot(abs(over_members(contrast(k)$dsoc_MgC_ha, contrast(k)$member)[["mean"]] -
                  run_value(k, "dsoc_MgC_ha")) < 1e-5)
}
# Completed pairs whose treatment or control run is excluded have no row left in the run's contrast table.
dropped <- function(treatment, control) {
  x <- ident[ident$treatment == treatment & ident$control == control & ident$identical == 0, ]
  bad <- paste(excluded$arm, excluded$member, excluded$site_id)
  sum(paste(treatment, x$member, x$site_id) %in% bad | paste(control, x$member, x$site_id) %in% bad)
}
stopifnot(completed("cover_annual", "cover_none") - dropped("cover_annual", "cover_none") ==
            sum(contrast("cover")$no_treatment == 0))

rows <- list()
add <- function(id, scale, value, median = NA_real_, eligible_n = NA, completed_n = NA, used_n = NA) {
  rows[[id]] <<- data.frame(pair_id = id, scale = scale, model_mean = value[["mean"]],
                            model_p05 = value[["p05"]], model_p95 = value[["p95"]],
                            model_median_site_member = median, eligible_pairs = eligible_n,
                            completed_pairs = completed_n, used_pairs = used_n)
}

# Cover: soil plus litter difference per eligible cover year (main years only), pooled per member.
cv <- contrast("cover")
cv <- cv[cv$no_treatment == 0 & cv$cover_main_years > 0 & cv$cover_sensitivity_years == 0, ]
per_member <- sapply(split(cv, cv$member), function(d) sum(d$dsoc_MgC_ha) / sum(d$cover_main_years))
cover_rate <- c(mean = mean(per_member), p05 = stats::quantile(per_member, 0.05, names = FALSE),
                p95 = stats::quantile(per_member, 0.95, names = FALSE))
ref_cover <- cover_year[cover_year$group == "main years only" & cover_year$variable == "dsoc_MgC_ha", ]
stopifnot(abs(cover_rate[["mean"]] - ref_cover$per_site_year_mean) < 1e-5,
          nrow(cv) == ref_cover$site_members)
add("cover_soc", "rate", cover_rate, stats::median(cv$dsoc_MgC_ha / cv$cover_main_years),
    recount("cover", "site_member_pairs"), completed("cover_annual", "cover_none"), nrow(cv))

# Tillage: end-of-2023 soil plus litter difference over the 8 simulation years, eligible sites.
for (k in c("tillage_zero", "tillage_reduced")) {
  x <- contrast(k, annual_sites)
  id <- c(tillage_zero = "till_zero_soc", tillage_reduced = "till_reduced_soc")[[k]]
  add(id, "rate", over_members(x$soc_end_MgC_ha / 8, x$member), stats::median(x$soc_end_MgC_ha / 8),
      recount(c(tillage_zero = "no_till", tillage_reduced = "reduced_till")[[k]], "site_member_pairs"),
      completed(k, "tillage_reference", annual_sites), nrow(x))
}

# Organic substitution: soil C alone. TotSoilCarb is soil plus litter, so litter is subtracted.
og <- pair("organic_substitution", "fertilizer_reference", organic_sites)
og_ok <- is.finite(og$t$soc_end_MgC_ha) & is.finite(og$c$soc_end_MgC_ha)  # NaN soil C runs drop their pair
og <- list(t = og$t[og_ok, ], c = og$c[og_ok, ])
stopifnot(!anyNA(og$t$litter_end_MgC_ha), !anyNA(og$c$litter_end_MgC_ha))
soil_ratio <- (og$t$soc_end_MgC_ha - og$t$litter_end_MgC_ha) / (og$c$soc_end_MgC_ha - og$c$litter_end_MgC_ha)
add("org_sub", "ratio", over_members(log(soil_ratio), og$t$member, exp), stats::median(soil_ratio),
    recount("organic_vs_mineral", "site_member_pairs"),
    completed("organic_substitution", "fertilizer_reference", organic_sites), length(soil_ratio))
org_c_added <- stats::median(og$t$fert_orgC_kgC_ha) / 1000
org_n_multiple <- stats::median((og$t$fert_orgN_kgN_ha + og$t$fert_minN_kgN_ha) /
                                  (og$c$fert_orgN_kgN_ha + og$c$fert_minN_kgN_ha))

# Rice methane: a ratio needs methane in the flooded reference.
rice_ref <- tot[tot$arm == "rice_irrigated_reference" & tot$years_ok == 8, ]
for (k in c("rice_one_dry", "rice_two_dry")) {
  id <- c(rice_one_dry = "rice_one_ch4", rice_two_dry = "rice_two_ch4")[[k]]
  add(id, "ratio", c(mean = NA_real_, p05 = NA_real_, p95 = NA_real_), NA_real_,
      recount(k, "site_member_pairs"), completed(k, "rice_irrigated_reference"), 0)
}

# N2O-N ratios of the 2016-2023 totals.
n2o_ratio <- function(treatment, control, sites) {
  p <- pair(treatment, control, sites)
  stopifnot(all(p$t$n2o_kgN_ha > 0), all(p$c$n2o_kgN_ha > 0))
  list(lrr = log(p$t$n2o_kgN_ha / p$c$n2o_kgN_ha), member = p$t$member)
}
nt <- n2o_ratio("tillage_zero", "tillage_reference", annual_sites)
add("till_zero_n2o", "ratio", over_members(nt$lrr, nt$member, exp), stats::median(exp(nt$lrr)),
    recount("no_till", "site_member_pairs"), completed("tillage_zero", "tillage_reference", annual_sites),
    length(nt$lrr))
rice_n2o <- list()
for (k in c("rice_one_dry", "rice_two_dry")) {
  id <- c(rice_one_dry = "rice_one_n2o", rice_two_dry = "rice_two_n2o")[[k]]
  rice_n2o[[id]] <- n2o_ratio(k, "rice_irrigated_reference", rice_sites)
  add(id, "ratio", over_members(rice_n2o[[id]]$lrr, rice_n2o[[id]]$member, exp),
      stats::median(exp(rice_n2o[[id]]$lrr)), recount(k, "site_member_pairs"),
      completed(k, "rice_irrigated_reference"), length(rice_n2o[[id]]$lrr))
}

# Emission factors from the four mineral N arms (0, 0.5, 1, 1.5 times the reference).
levels_n <- c(mineral_N_zero = 0, mineral_N_half = 0.5, fertilizer_reference = 1, mineral_N_one_half = 1.5)
ladder <- lapply(names(levels_n), function(a) {
  x <- tot[tot$arm == a, ]
  x[match(paste(ef$member, ef$site_id), paste(x$member, x$site_id)), ]
})
names(ladder) <- names(levels_n)
stopifnot(all(ladder$mineral_N_zero$fert_minN_kgN_ha == 0),
          all(ladder$fertilizer_reference$fert_minN_kgN_ha > 0),
          isTRUE(all.equal(ladder$fertilizer_reference$fert_minN_kgN_ha, ef$ref_minN_kgN_ha_8y)))
# Fertilizer-induced EF in percent at each nonzero level, and its least-squares slope on the annual
# N rate (kg N/ha per year): the Shcherbak et al. (2014) dEF/dN.
ef_pct <- sapply(names(levels_n)[-1], function(a) {
  100 * (ladder[[a]]$n2o_kgN_ha - ladder$mineral_N_zero$n2o_kgN_ha) / ladder[[a]]$fert_minN_kgN_ha
})
rate <- sapply(names(levels_n)[-1], function(a) ladder[[a]]$fert_minN_kgN_ha / 8)
slope <- vapply(seq_len(nrow(ef)), function(i) {
  x <- rate[i, ] - mean(rate[i, ])
  sum(x * (ef_pct[i, ] - mean(ef_pct[i, ]))) / sum(x^2)
}, numeric(1))
stopifnot(max(abs(ef_pct[, "fertilizer_reference"] / 100 - ef$`ef_above_zeroN_1.0x`)) < 1e-5,
          abs(stats::median(ef$ef_slope_mineral) -
                ef_summary$site_member_median[ef_summary$quantity == "ef_slope_mineral"]) < 1e-6)
fix <- ef$site_id %in% n_fixing_sites
ladder_sites <- unique(tot$site_id[tot$arm == "fertilizer_reference"])
# Completed: site-members where all three changed N rates differ from the reference events.
ladder_completed <- function(sites) {
  x <- ident[ident$control == "fertilizer_reference" & ident$site_id %in% sites &
               ident$treatment %in% c("mineral_N_zero", "mineral_N_half", "mineral_N_one_half"), ]
  sum(tapply(x$identical == 0, paste(x$member, x$site_id), all))
}
add("minN_dEFdN_N_fixing_crops", "slope", over_members(slope[fix], ef$member[fix]),
    stats::median(slope[fix]), NA, ladder_completed(n_fixing_sites), sum(fix))
add("minN_dEFdN_non_N_fixing_crops", "slope", over_members(slope[!fix], ef$member[!fix]),
    stats::median(slope[!fix]), NA, ladder_completed(setdiff(ladder_sites, n_fixing_sites)), sum(!fix))
# EF level as the target's operator: N weighted over the panel, per member.
induced <- ladder$fertilizer_reference$n2o_kgN_ha - ladder$mineral_N_zero$n2o_kgN_ha
level <- tapply(induced, ef$member, sum) / tapply(ladder$fertilizer_reference$fert_minN_kgN_ha, ef$member, sum)
add("minN_EF_level", "percent",
    c(mean = 100 * mean(level), p05 = 100 * stats::quantile(level, 0.05, names = FALSE),
      p95 = 100 * stats::quantile(level, 0.95, names = FALSE)),
    stats::median(ef_pct[, "fertilizer_reference"]), NA, ladder_completed(ladder_sites), nrow(ef))

model <- do.call(rbind, rows)[ids, ]

# Synthesis: one row per comparison, joined on source_id and subclass.
target_of <- function(i) {
  m <- match_info[i, ]
  hit <- targets[targets$source_id == m$source_id & targets$subclass == m$subclass, ]
  stopifnot(nrow(hit) == 1)
  hit
}
syn <- do.call(rbind, lapply(seq_along(ids), function(i) {
  t <- target_of(i)
  data.frame(target_center = as.numeric(t$center), target_spread = as.numeric(t$spread),
             target_spread_type = t$spread_type, target_units = t[["scale/units"]],
             target_spread_applies_to = t[["what does spread apply to?"]], target_use = t$use)
}))
is_lrr <- syn$target_units == "LRR (dimensionless)"
stopifnot(all(is_lrr == (model$scale == "ratio")))
syn$display_center <- ifelse(is_lrr, exp(syn$target_center), syn$target_center)
half <- ifelse(syn$target_spread_type == "se", 1.96 * syn$target_spread,
               ifelse(syn$target_spread_type == "sd", syn$target_spread, NA_real_))
syn$display_lower <- ifelse(is_lrr, exp(syn$target_center - half), syn$target_center - half)
syn$display_upper <- ifelse(is_lrr, exp(syn$target_center + half), syn$target_center + half)

# The archived September value (one member, one parameterization), on the same display scale.
arch <- score[match(ids, score$pair_id), ]
stopifnot(!anyNA(arch$pair_id))
model$archive_value <- ifelse(grepl("lrr", arch$metric), exp(arch$model_effect), arch$model_effect)
model$archive_locations <- arch$model_n_sites

# Formatting: significant digits by scale; the rendered tables are checked against these strings.
fmt1 <- function(x, scale) {
  if (is.na(x)) return("—")
  switch(scale, rate = sprintf("%.3f", x), ratio = sprintf("%.3f", x), percent = sprintf("%.1f", x),
         slope = formatC(signif(x, 2), format = "g", digits = 2))
}
fmt_v <- function(x, scale) vapply(seq_along(x), function(i) fmt1(x[i], scale[i]), character(1))
model$model_text <- ifelse(is.na(model$model_mean), "not computable",
  sprintf("%s [%s, %s]", fmt_v(model$model_mean, model$scale), fmt_v(model$model_p05, model$scale),
          fmt_v(model$model_p95, model$scale)))
model$median_text <- fmt_v(model$model_median_site_member, model$scale)
model$archive_text <- sprintf("%s (%d)", fmt_v(model$archive_value, model$scale), model$archive_locations)
spread_word <- c(sd = "SD", se = "SE")
syn$center_text <- fmt_v(syn$display_center, model$scale)
syn$spread_text <- ifelse(syn$target_spread_type %in% c("sd", "se"),
  sprintf("%s %s (%s)", spread_word[syn$target_spread_type],
          formatC(syn$target_spread, format = "fg", digits = 2), syn$target_spread_applies_to),
  sprintf("assumed %s, sign check only", formatC(syn$target_spread, format = "fg", digits = 3)))
syn$interval_text <- ifelse(is.na(syn$display_lower), "—",
  sprintf("%s to %s", fmt_v(syn$display_lower, model$scale), fmt_v(syn$display_upper, model$scale)))
count <- function(x) ifelse(is.na(x), "—", formatC(x, format = "d", big.mark = ","))
model$pairs_text <- sprintf("%s / %s / %s", count(model$eligible_pairs), count(model$completed_pairs),
                            count(model$used_pairs))

# Status reasons quote these values; the checks stop the build when a rerun no longer supports them.
pct <- function(x) sprintf("%+.1f%%", 100 * (x - 1))
rice_ch4 <- rice_ref$ch4_kgC_ha
v <- list(
  cover_vs_target = formatC(model["cover_soc", "model_mean"] / syn$target_center[ids == "cover_soc"],
                            format = "f", digits = 1),
  cover_median = fmt1(model["cover_soc", "model_median_site_member"], "rate"),
  till_zero_share = sprintf("%.0f%%", 100 * model["till_zero_soc", "model_mean"] /
                              syn$target_center[ids == "till_zero_soc"]),
  org_ratio = fmt1(model["org_sub", "model_mean"], "ratio"),
  org_target = fmt1(syn$display_center[ids == "org_sub"], "ratio"),
  org_c = formatC(org_c_added, format = "f", digits = 0),
  org_n = formatC(org_n_multiple, format = "f", digits = 1),
  rice_ch4_median = formatC(stats::median(rice_ch4), format = "fg", digits = 2),
  rice_ch4_mean = formatC(mean(rice_ch4), format = "fg", digits = 2),
  nt_n2o_change = pct(model["till_zero_n2o", "model_mean"]),
  nt_n2o_lower = sprintf("%.0f%%", 100 * mean(nt$lrr < 0)),
  rice_one_n2o = pct(model["rice_one_n2o", "model_mean"]),
  rice_two_n2o = pct(model["rice_two_n2o", "model_mean"]),
  fix_median = fmt1(model["minN_dEFdN_N_fixing_crops", "model_median_site_member"], "slope"),
  fix_sites = as.character(length(n_fixing_sites)),
  fix_below = formatC(round(syn$target_center[ids == "minN_dEFdN_N_fixing_crops"] /
                              model["minN_dEFdN_N_fixing_crops", "model_median_site_member"]),
                      format = "d", big.mark = ","),
  nonfix_median = fmt1(model["minN_dEFdN_non_N_fixing_crops", "model_median_site_member"], "slope"),
  nonfix_below = formatC(round(syn$target_center[ids == "minN_dEFdN_non_N_fixing_crops"] /
                                 model["minN_dEFdN_non_N_fixing_crops", "model_median_site_member"]),
                         format = "d", big.mark = ","),
  ef_level = sprintf("%s%%", fmt1(model["minN_EF_level", "model_mean"], "percent")),
  ef_median = sprintf("%s%%", fmt1(model["minN_EF_level", "model_median_site_member"], "percent")))
stopifnot(
  # carbon: right direction at every member, and cover up from the archive
  all(model[c("cover_soc", "till_zero_soc", "till_reduced_soc"), "model_p05"] > 0),
  model["cover_soc", "model_mean"] > model["cover_soc", "archive_value"],
  model["org_sub", "model_p05"] > 1,
  # rice: the flooded reference makes almost no methane, so no ratio is formed
  stats::median(rice_ch4) < 1, mean(rice_ch4 == 0) > 0.5,
  # no tillage N2O-N falls, against a positive short-duration target
  model["till_zero_n2o", "model_p95"] < 1, mean(nt$lrr < 0) > 0.9,
  # emission factor: slope far below and level far above the targets; other crops' mean above their median
  model["minN_dEFdN_non_N_fixing_crops", "model_median_site_member"] <
    syn$target_center[ids == "minN_dEFdN_non_N_fixing_crops"] / 10,
  model["minN_dEFdN_non_N_fixing_crops", "model_mean"] >
    model["minN_dEFdN_non_N_fixing_crops", "model_median_site_member"],
  model["minN_dEFdN_N_fixing_crops", "model_median_site_member"] <
    syn$target_center[ids == "minN_dEFdN_N_fixing_crops"] / 5,
  model["minN_EF_level", "model_median_site_member"] > 5 * syn$target_center[ids == "minN_EF_level"])
fill <- function(text) {
  for (k in names(v)) text <- gsub(paste0("{", k, "}"), v[[k]], text, fixed = TRUE)
  stopifnot(!grepl("{", text, fixed = TRUE))
  text
}
status$reason <- vapply(status$reason, fill, character(1), USE.NAMES = FALSE)
status$follow_up <- vapply(status$follow_up, fill, character(1), USE.NAMES = FALSE)

# Headline paragraph for the report, filled from the same values as the tables.
n_status <- table(factor(status$status, levels = c("comparable", "qualified", "blocked")))
v$till_zero <- fmt1(model["till_zero_soc", "model_mean"], "rate")
v$till_reduced <- fmt1(model["till_reduced_soc", "model_mean"], "rate")
v$cover_model <- fmt1(model["cover_soc", "model_mean"], "rate")
v$cover_archive <- fmt1(model["cover_soc", "archive_value"], "rate")
writeLines(fill(paste0(
  sprintf("**%s of the %d comparisons %s comparable yet: %d are qualified and %d blocked.** ",
          if (n_status[["comparable"]] == 0) "None" else n_status[["comparable"]], length(ids),
          if (n_status[["comparable"]] == 1) "is" else "are", n_status[["qualified"]], n_status[["blocked"]]),
  "Cover crops add {cover_model} Mg C/ha per eligible cover year, {cover_vs_target} times the ",
  "synthesis and up from {cover_archive} in the archive, with a site-member median of {cover_median}. ",
  "No and reduced tillage add {till_zero} and {till_reduced} Mg C/ha per year, against 0.216 for no ",
  "tillage. Organic substitution raises soil C alone by a ratio of {org_ratio}, against {org_target}, ",
  "while the arm adds {org_c} Mg C/ha of organic C. The flooded rice reference makes almost no ",
  "methane, so the drying ratios cannot be formed. N2O-N changes {nt_n2o_change} under no tillage, ",
  "against about 38% more in the short-duration class, and the fertilizer-induced emission factor ",
  "is {ef_level} of applied N (site median {ef_median}), against 0.5%.")),
  file.path(out, "headline.md"))

comparison <- cbind(match_info[c("pair_id", "comparison", "source_id", "subclass", "source_label")],
                    status = status$status, model[setdiff(names(model), "pair_id")], syn,
                    reason = status$reason, follow_up = status$follow_up)
utils::write.csv(comparison, file.path(out, "comparison.csv"), row.names = FALSE)
utils::write.csv(excluded, file.path(out, "excluded_runs.csv"), row.names = FALSE)

write_table <- function(x, name) {
  writeLines(as.character(knitr::kable(x, format = "pipe", row.names = FALSE)), file.path(out, name))
}
units <- c(rate = "Mg C/ha per year", ratio = "ratio", percent = "% of N applied",
           slope = "% points per kg N/ha")
quantity <- units[model$scale]
quantity[ids == "cover_soc"] <- "Mg C/ha per cover year"
write_table(data.frame(Comparison = comparison$comparison, Quantity = unname(quantity),
  `Model, mean [5–95%]` = model$model_text, `Model, site median` = model$median_text,
  `Archive, Sept (locations)` = model$archive_text, Synthesis = syn$center_text,
  `Synthesis spread` = syn$spread_text, `Pairs eligible / completed / used` = model$pairs_text,
  Status = status$status, check.names = FALSE), "comparison_table.md")
write_table(data.frame(Comparison = comparison$comparison, Status = status$status,
  Why = status$reason, `Next step` = status$follow_up, check.names = FALSE), "status_table.md")
write_table(data.frame(Comparison = comparison$comparison, Source = match_info$source_label,
  Scope = match_info$scope, `Synthesis statistic and weights` = match_info$synthesis_weights,
  `Measured quantity` = match_info$synthesis_support, `Model quantity` = match_info$model_quantity,
  `Model weights` = match_info$model_weights, check.names = FALSE), "sources_table.md")

# Model quantities, kept in separate columns: end stocks, end-stock ratios and yearly flux totals.
controls <- c(cover = "cover_none", tillage_zero = "tillage_reference", tillage_reduced = "tillage_reference",
              organic_substitution = "fertilizer_reference", mineral_N_zero = "fertilizer_reference",
              mineral_N_half = "fertilizer_reference", mineral_N_one_half = "fertilizer_reference",
              rice_one_dry = "rice_irrigated_reference", rice_two_dry = "rice_irrigated_reference")
quantity_rows <- do.call(rbind, lapply(names(controls), function(k) {
  x <- contrast(k)
  if (k == "cover") x <- x[x$no_treatment == 0, ]  # untreated cover site-members would add zeros
  p <- pair(if (k == "cover") "cover_annual" else k, controls[[k]])
  at <- match(paste(x$member, x$site_id), paste(p$t$member, p$t$site_id))
  trt <- p$t[at, ]
  ctl <- p$c[at, ]
  soil_only <- if (anyNA(c(trt$litter_end_MgC_ha, ctl$litter_end_MgC_ha))) NULL else
    log((trt$soc_end_MgC_ha - trt$litter_end_MgC_ha) / (ctl$soc_end_MgC_ha - ctl$litter_end_MgC_ha))
  s <- function(value, back = identity) {
    if (is.null(value)) rep(NA_real_, 3) else unname(over_members(value, x$member, back))
  }
  values <- c(s(x$soc_end_MgC_ha), s(log(x$soc_end_ratio_trt_over_ctrl), exp), s(soil_only, exp),
              s(x$n2o_kgN_ha_per_y), s(x$ch4_kgC_ha_per_y))
  names(values) <- paste0(rep(c("end_c_difference", "end_ratio_soil_litter", "end_ratio_soil",
                                "n2o_per_year", "ch4_per_year"), each = 3), c("_mean", "_p05", "_p95"))
  data.frame(contrast = k, site_members = nrow(x), t(values))
}))
quantity_rows <- quantity_rows[c("contrast", "site_members",
                                 setdiff(names(quantity_rows), c("contrast", "site_members")))]
utils::write.csv(quantity_rows, file.path(out, "model_quantities.csv"), row.names = FALSE)
span <- function(prefix, digits) {
  m <- quantity_rows[[paste0(prefix, "_mean")]]
  f <- function(x) formatC(x, format = "f", digits = digits)
  ifelse(is.na(m), "not extracted", sprintf("%s [%s, %s]", f(m), f(quantity_rows[[paste0(prefix, "_p05")]]),
                                            f(quantity_rows[[paste0(prefix, "_p95")]])))
}
write_table(data.frame(Contrast = gsub("_", " ", quantity_rows$contrast),
  `Site-members` = count(quantity_rows$site_members),
  `End soil + litter C difference, Mg C/ha` = span("end_c_difference", 2),
  `End-stock ratio, soil + litter` = span("end_ratio_soil_litter", 3),
  `End-stock ratio, soil only` = span("end_ratio_soil", 3),
  `N2O-N, kg N/ha per year` = span("n2o_per_year", 2),
  `CH4-C, kg C/ha per year` = span("ch4_per_year", 4),
  `Flooded-season CH4` = ifelse(grepl("^rice", quantity_rows$contrast), "not extracted", "—"),
  check.names = FALSE), "model_quantities_table.md")

# Figure: model mean and 5-95% across members (blue), synthesis centre and spread (orange),
# archived September value (grey). One panel per quantity, so no axis mixes units.
panels <- c(rate = "Carbon difference, Mg C/ha per year", ratio_c = "Soil C end-stock ratio",
            ratio_ch4 = "Flooded-season CH4 ratio", ratio_n2o = "N2O-N ratio",
            percent = "Fertilizer-induced N2O-N, % of N applied", slope = "dEF/dN, % points per kg N/ha")
panel_of <- c(cover_soc = "rate", till_zero_soc = "rate", till_reduced_soc = "rate",
              org_sub = "ratio_c", rice_one_ch4 = "ratio_ch4", rice_two_ch4 = "ratio_ch4",
              till_zero_n2o = "ratio_n2o", rice_one_n2o = "ratio_n2o", rice_two_n2o = "ratio_n2o",
              minN_EF_level = "percent", minN_dEFdN_N_fixing_crops = "slope",
              minN_dEFdN_non_N_fixing_crops = "slope")[ids]
short <- c(cover_soc = "Cover crop, per cover year", till_zero_soc = "No tillage",
           till_reduced_soc = "Reduced tillage", org_sub = "Organic amendments, soil only",
           rice_one_ch4 = "One drying", rice_two_ch4 = "Two dryings", till_zero_n2o = "No tillage",
           rice_one_n2o = "One drying, 8 y total", rice_two_n2o = "Two dryings, 8 y total",
           minN_EF_level = "EF level, N weighted", minN_dEFdN_N_fixing_crops = "N-fixing crops",
           minN_dEFdN_non_N_fixing_crops = "Other crops")[ids]
fig <- data.frame(pair_id = ids, panel = factor(panels[panel_of], levels = panels),
                  label = paste0(short, "\n(", status$status, ")"), model = model$model_mean,
                  lower = model$model_p05, upper = model$model_p95,
                  median = model$model_median_site_member, archive = model$archive_value,
                  target = syn$display_center, t_lower = syn$display_lower, t_upper = syn$display_upper)
fig$label <- factor(fig$label, levels = rev(unique(fig$label)))
nulls <- data.frame(panel = factor(panels, levels = panels), x = c(0, 1, 1, 1, 0, 0))
not_computable <- fig[is.na(fig$model), ]
p <- ggplot2::ggplot(fig, ggplot2::aes(y = label)) +
  ggplot2::geom_vline(data = nulls, ggplot2::aes(xintercept = x), colour = "grey60", linetype = 2) +
  ggplot2::geom_errorbar(ggplot2::aes(xmin = t_lower, xmax = t_upper), orientation = "y", width = 0.15,
                         colour = "#D55E00", position = ggplot2::position_nudge(y = -0.18), na.rm = TRUE) +
  ggplot2::geom_point(ggplot2::aes(x = target, colour = "Synthesis", shape = "Synthesis"), size = 3,
                      position = ggplot2::position_nudge(y = -0.18)) +
  ggplot2::geom_point(ggplot2::aes(x = archive, colour = "Archive, Sept", shape = "Archive, Sept"),
                      size = 2.6, na.rm = TRUE) +
  ggplot2::geom_errorbar(ggplot2::aes(xmin = lower, xmax = upper), orientation = "y", width = 0.15,
                         colour = "#0072B2", position = ggplot2::position_nudge(y = 0.18), na.rm = TRUE) +
  ggplot2::geom_point(ggplot2::aes(x = model, colour = "Model, V5.5", shape = "Model, V5.5"), size = 3,
                      position = ggplot2::position_nudge(y = 0.18), na.rm = TRUE) +
  ggplot2::geom_point(ggplot2::aes(x = median, colour = "Model, site-member median",
                                   shape = "Model, site-member median"), size = 2.6,
                      position = ggplot2::position_nudge(y = 0.18), na.rm = TRUE) +
  ggplot2::geom_text(data = not_computable, ggplot2::aes(x = target, label = "model: no ratio, reference CH4 about 0"),
                     position = ggplot2::position_nudge(y = 0.22), size = 3.2, colour = "#0072B2",
                     hjust = 0) +
  ggplot2::coord_cartesian(clip = "off") +
  ggplot2::facet_wrap(~ panel, ncol = 2, scales = "free") +
  ggplot2::scale_colour_manual(values = c(`Model, V5.5` = "#0072B2", `Model, site-member median` = "#0072B2",
                                          Synthesis = "#D55E00", `Archive, Sept` = "grey45")) +
  ggplot2::scale_shape_manual(values = c(`Model, V5.5` = 16, `Model, site-member median` = 2, Synthesis = 18,
                                         `Archive, Sept` = 1)) +
  ggplot2::scale_x_continuous(expand = ggplot2::expansion(mult = c(0.08, 0.12))) +
  ggplot2::labs(x = NULL, y = NULL, colour = NULL, shape = NULL,
                caption = paste0("Model: mean of 20 member means, bar 5th to 95th percentile of members; ",
                                 "triangle, median over site-members.\n",
                                 "Synthesis bars: SD for carbon rates, mean ± 1.96 SE otherwise; ",
                                 "no bar where the spread is assumed.\n",
                                 "Carbon: model soil plus litter (organic: soil only); measured SOC ",
                                 "0 to 30 cm (tillage) or mean 22 cm (cover).")) +
  ggplot2::theme_minimal(base_size = 13) +
  ggplot2::theme(panel.grid.minor = ggplot2::element_blank(),
                 panel.grid.major.y = ggplot2::element_blank(),
                 strip.text = ggplot2::element_text(face = "bold", hjust = 0),
                 legend.position = "top", plot.caption = ggplot2::element_text(hjust = 0),
                 plot.margin = ggplot2::margin(10, 16, 10, 8))
ggplot2::ggsave(file.path(out, "effects.png"), p, width = 12, height = 9, dpi = 160, bg = "white")

writeLines(c(sprintf("Run %s, %d members; all %d manifest checksums verified.", manifest$run_id,
                     n_members, nrow(manifest$files)),
             "Reproduced from the run's rows: overall soil C change for five contrasts, cover per eligible year, EF slope median.",
             "Synthesis targets and archived scorecard checked against the archived manifest."),
           file.path(out, "verification.txt"))
