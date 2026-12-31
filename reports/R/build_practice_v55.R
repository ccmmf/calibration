# Practice contrasts from the paired V5.5 ensemble against the synthesis targets (organization#288).
# Run from the repository root:
#   Rscript reports/R/build_practice_v55.R <analysis_dir>
#   Rscript reports/R/build_practice_v55.R <analysis_dir> --freeze=<source_dir>
# <analysis_dir> is the analysis/ folder of a paired contrast run (fullrun_* on SCC, or a local copy). The
# scripts that wrote it, its run record and the V5.5 recount are copied in reports/R/v55/.
# Without --freeze the files are checked against reports/data/statewide_v55/manifest.json and the build
# stops on any difference. --freeze takes a new run's checksums, with <source_dir> as their origin, runs
# every check and builds the outputs with them, and writes manifest.json last, only once the whole build
# has passed. Every number the V5.5 section quotes from the run is generated here, so the checks stop the
# build only where the run no longer supports the wording around those numbers. No model is run.
args <- commandArgs(trailingOnly = TRUE)
freeze <- sub("^--freeze=", "", grep("^--freeze=", args, value = TRUE))
inputs <- grep("^--", args, value = TRUE, invert = TRUE)
if (length(inputs) != 1 || !dir.exists(inputs) || length(freeze) > 1) {
  stop("usage: Rscript reports/R/build_practice_v55.R <analysis_dir> [--freeze=<source_dir>]")
}
data_dir <- "reports/data/statewide_v55"
archive_dir <- "reports/data/statewide"
out <- "reports/generated/v55"
# prev_* are the earlier December pass (fullrun_jan1, SIPNET v2.2.0) extracted and tabulated by the same
# scripts; main_compare_* are compare_main.py's tables of the two passes.
run_files <- c("contrast_summary.md", "contrast_by_site_member_v2.csv", "contrast_overall_v2.csv",
               "cover_per_site_year_v2.csv", "arm_totals_full.csv", "arm_totals_batch2.csv",
               "n2o_ef_by_site_member.csv", "n2o_ef_summary.csv", "events_identical.csv",
               "excluded_runs_main.csv", "prev_arm_totals_all.csv", "prev_n2o_ef_by_site_member.csv",
               "prev_cover_per_site_year_v2.csv", "main_compare_arm_levels.csv", "main_compare_alfalfa.csv")
repo_files <- c("site_year_class_v55.csv", "eligible_pairs_v55.csv", "mineral_n_sites_v55.csv")
sha <- function(f) digest::digest(file = f, algo = "sha256")
manifest_file <- file.path(data_dir, "manifest.json")
if (length(freeze)) {
  missing <- run_files[!file.exists(file.path(inputs, run_files))]
  if (length(missing)) stop("not in ", inputs, ": ", paste(missing, collapse = ", "))
  old <- if (file.exists(manifest_file)) jsonlite::fromJSON(manifest_file) else list()
  # Files kept in the repository keep their recorded checksums, so a change to one still stops the build.
  kept <- if (is.null(old$files)) NULL else old$files[old$files$location == "repo", ]
  new_repo <- setdiff(repo_files, kept$file)
  manifest <- list(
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
        sha256 = vapply(file.path(data_dir, new_repo), sha, character(1), USE.NAMES = FALSE))))
} else {
  manifest <- jsonlite::fromJSON(manifest_file)
}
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
prev_tot <- read_run("prev_arm_totals_all.csv")
prev_ef <- read_run("prev_n2o_ef_by_site_member.csv")
prev_cover_year <- read_run("prev_cover_per_site_year_v2.csv")
arm_levels <- read_run("main_compare_arm_levels.csv")
alfalfa_compare <- read_run("main_compare_alfalfa.csv")
run_summary <- readLines(file.path(inputs, "contrast_summary.md"), encoding = "UTF-8")
site_years <- utils::read.csv(file.path(data_dir, "site_year_class_v55.csv"), stringsAsFactors = FALSE)
eligible <- utils::read.csv(file.path(data_dir, "eligible_pairs_v55.csv"), stringsAsFactors = FALSE)
mineral_n <- utils::read.csv(file.path(data_dir, "mineral_n_sites_v55.csv"), stringsAsFactors = FALSE,
                             colClasses = c(parcel_id = "character"))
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
          all(is.finite(tot$n2o_kgN_ha[!aborted])),
          !anyDuplicated(prev_tot[c("arm", "member", "site_id")]), all(prev_tot$years_ok == 8),
          all(is.finite(prev_tot$n2o_kgN_ha)))
status <- status[match(ids, status$pair_id), ]
members <- sort(unique(sm$member))
n_members <- length(members)
stopifnot(n_members == length(unique(tot$member)), setequal(prev_tot$member, members))

# Site sets from the V5.5 recount (reports/R/v55/recount_v55.R). Cover and tillage are eligible where a
# crop year is annual or rice; organic substitution also needs V5.5 mineral N in such a year, which
# mineral_n_sites_v55.csv records per site and member; rice drying needs a rice crop year.
recount <- function(k, col = "sites") eligible[[col]][eligible$contrast == k]
annual_sites <- as.character(unique(site_years$parcel_id[site_years$group %in% c("annual", "rice")]))
stopifnot(setequal(mineral_n$parcel_id, annual_sites), !anyDuplicated(mineral_n$parcel_id),
          all(mineral_n$members_with_mineral_n %in% c(0, n_members)),
          sum(mineral_n$members_with_mineral_n) == recount("organic_vs_mineral", "site_member_pairs"))
no_mineral_n <- mineral_n$parcel_id[mineral_n$members_with_mineral_n == 0]
organic_sites <- setdiff(annual_sites, no_mineral_n)
alfalfa_years <- tapply(site_years$pft %in% "alfalfa", site_years$parcel_id, sum)
n_fixing_sites <- names(alfalfa_years)[alfalfa_years >= 5]
rice_sites <- unique(tot$site_id[tot$arm == "rice_irrigated_reference"])
# Sites with no complete run in any arm have no pairs left; they stay in the eligible counts.
gone_sites <- names(which(tapply(tot$years_ok == 8, tot$site_id, sum) == 0))
stopifnot(all(no_mineral_n %in% annual_sites),
          length(annual_sites) == recount("no_till"), length(annual_sites) == recount("cover"),
          length(organic_sites) == recount("organic_vs_mineral"),
          length(rice_sites) == recount("rice_one_dry"),
          all(setdiff(c(annual_sites, n_fixing_sites), gone_sites) %in% unique(sm$site_id)))
if (length(gone_sites)) message("sites with no complete run in any arm: ", paste(gone_sites, collapse = ", "))

# The excluded-runs note (run_notes.md) names four causes. A run excluded for any other cause, a run that
# ends with NaN soil C, or a zero-length segment that also stops the baseline needs new wording first.
causes <- c(round = "^rounding size negative", death = "^negative stock at plant death",
            harvest = "^same day harvest", setup = "^not configured")
cause_of <- vapply(excluded$cause, function(x) {
  hit <- names(causes)[vapply(causes, grepl, logical(1), x = x)]
  if (length(hit) != 1) stop("excluded run cause the report does not name: ", x)
  hit
}, character(1), USE.NAMES = FALSE)
setup_sites <- sort(unique(excluded$site_id[cause_of == "setup"]))
harvest_sites <- sort(unique(excluded$site_id[cause_of == "harvest"]))
eligible_gone <- intersect(gone_sites, c(annual_sites, n_fixing_sites, rice_sites))
stopifnot(!any(nan_soil),
          setequal(excluded$arm[cause_of == "setup"],
                   setdiff(unique(tot$arm[tot$site_id %in% setup_sites]), "baseline")))

# Each value is summarized once per member over the sites, then across the members.
over_members <- function(x, member, back = identity) {
  m <- tapply(x, member, mean)
  stopifnot(length(m) == n_members, all(is.finite(m)))
  back(c(mean = mean(m), p05 = stats::quantile(m, 0.05, names = FALSE),
         p95 = stats::quantile(m, 0.95, names = FALSE)))
}
pair <- function(treatment, control, sites = NULL, totals = tot) {
  trt <- totals[totals$arm == treatment, ]
  ctl <- totals[totals$arm == control, ]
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
# Treated site-members with a sensitivity year (a fallow gap of 60 to 89 days) are left out.
cv_treated <- contrast("cover")[contrast("cover")$no_treatment == 0, ]
cv <- cv_treated[cv_treated$cover_main_years > 0 & cv_treated$cover_sensitivity_years == 0, ]
per_member <- sapply(split(cv, cv$member), function(d) sum(d$dsoc_MgC_ha) / sum(d$cover_main_years))
cover_rate <- c(mean = mean(per_member), p05 = stats::quantile(per_member, 0.05, names = FALSE),
                p95 = stats::quantile(per_member, 0.95, names = FALSE))
ref_cover <- cover_year[cover_year$group == "main years only" & cover_year$variable == "dsoc_MgC_ha", ]
stopifnot(abs(cover_rate[["mean"]] - ref_cover$per_site_year_mean) < 1e-5,
          nrow(cv) == ref_cover$site_members,
          all(cv_treated$cover_main_years > 0 | cv_treated$cover_sensitivity_years > 0))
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
# Excluded runs leave each member its own set of points; the no tillage rate at the points complete in
# every member shows how much that moves the mean.
nt_soc <- contrast("tillage_zero", annual_sites)
sites_per_member <- range(table(nt_soc$member))
common_sites <- names(which(table(nt_soc$site_id) == n_members))
nt_common <- nt_soc[nt_soc$site_id %in% common_sites, ]
till_common <- over_members(nt_common$soc_end_MgC_ha / 8, nt_common$member)[["mean"]]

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

# Emission factors from the four mineral N arms (0, 0.5, 1, 1.5 times the reference), for this run and,
# the same way, for the earlier December pass.
levels_n <- c(mineral_N_zero = 0, mineral_N_half = 0.5, fertilizer_reference = 1, mineral_N_one_half = 1.5)
ef_panel <- function(totals, panel) {
  ladder <- lapply(names(levels_n), function(a) {
    x <- totals[totals$arm == a, ]
    x[match(paste(panel$member, panel$site_id), paste(x$member, x$site_id)), ]
  })
  names(ladder) <- names(levels_n)
  stopifnot(all(ladder$mineral_N_zero$fert_minN_kgN_ha == 0),
            all(ladder$fertilizer_reference$fert_minN_kgN_ha > 0),
            isTRUE(all.equal(ladder$fertilizer_reference$fert_minN_kgN_ha, panel$ref_minN_kgN_ha_8y)))
  # Fertilizer-induced EF in percent at each nonzero level, and its least-squares slope on the annual
  # N rate (kg N/ha per year): the Shcherbak et al. (2014) dEF/dN.
  ef_pct <- sapply(names(levels_n)[-1], function(a) {
    100 * (ladder[[a]]$n2o_kgN_ha - ladder$mineral_N_zero$n2o_kgN_ha) / ladder[[a]]$fert_minN_kgN_ha
  })
  rate <- sapply(names(levels_n)[-1], function(a) ladder[[a]]$fert_minN_kgN_ha / 8)
  slope <- vapply(seq_len(nrow(panel)), function(i) {
    x <- rate[i, ] - mean(rate[i, ])
    sum(x * (ef_pct[i, ] - mean(ef_pct[i, ]))) / sum(x^2)
  }, numeric(1))
  stopifnot(max(abs(ef_pct[, "fertilizer_reference"] / 100 - panel$`ef_above_zeroN_1.0x`)) < 1e-5)
  # EF level as the target's operator: N weighted over the panel, per member.
  induced <- ladder$fertilizer_reference$n2o_kgN_ha - ladder$mineral_N_zero$n2o_kgN_ha
  level <- tapply(induced, panel$member, sum) /
    tapply(ladder$fertilizer_reference$fert_minN_kgN_ha, panel$member, sum)
  list(ef_pct = ef_pct, slope = slope, level = level, fix = panel$site_id %in% n_fixing_sites)
}
efp <- ef_panel(tot, ef)
prev_efp <- ef_panel(prev_tot, prev_ef)
ef_pct <- efp$ef_pct
slope <- efp$slope
fix <- efp$fix
stopifnot(abs(stats::median(ef$ef_slope_mineral) -
                ef_summary$site_member_median[ef_summary$quantity == "ef_slope_mineral"]) < 1e-6)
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
level <- efp$level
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

# Control arms: soil plus litter change of their complete runs at the points each carbon row uses, in
# this run and in the earlier December pass.
control_change <- function(totals, arm, sites) {
  x <- totals[totals$arm == arm & totals$years_ok == 8 & totals$site_id %in% sites &
                is.finite(totals$d_soil_litter_MgC_ha), ]
  c(over_members(x$d_soil_litter_MgC_ha / 8, x$member),
    total = mean(tapply(x$d_soil_litter_MgC_ha, x$member, mean)),
    start = mean(tapply(x$soil_litter_start_MgC_ha, x$member, mean)))
}
control_sites <- list(cover_none = annual_sites, tillage_reference = annual_sites,
                      fertilizer_reference = organic_sites)
control_arms <- lapply(names(control_sites), function(a) control_change(tot, a, control_sites[[a]]))
prev_control_arms <- lapply(names(control_sites), function(a) control_change(prev_tot, a, control_sites[[a]]))
names(control_arms) <- names(prev_control_arms) <- names(control_sites)
ctl_mean <- vapply(control_arms, function(x) x[["mean"]], numeric(1))
prev_ctl_mean <- vapply(prev_control_arms, function(x) x[["mean"]], numeric(1))
# The no tillage rate and the cover rate in the earlier December pass: no tillage from its arm totals the
# same way, cover from its own per cover year table.
prev_nt <- pair("tillage_zero", "tillage_reference", annual_sites, prev_tot)
prev_nt_ok <- is.finite(prev_nt$t$soc_end_MgC_ha) & is.finite(prev_nt$c$soc_end_MgC_ha)
prev_till_zero <- over_members((prev_nt$t$soc_end_MgC_ha - prev_nt$c$soc_end_MgC_ha)[prev_nt_ok] / 8,
                               prev_nt$t$member[prev_nt_ok])[["mean"]]
prev_cover <- prev_cover_year$per_site_year_mean[prev_cover_year$group == "main years only" &
                                                   prev_cover_year$variable == "dsoc_MgC_ha"]
stopifnot(length(prev_cover) == 1)
# Cover: added NPP against the soil plus litter gain over the treated site-members (the model quantities set).
cover_npp <- over_members(cv_treated$npp_MgC_ha_8y, cv_treated$member)[["mean"]]
cover_gain <- over_members(cv_treated$soc_end_MgC_ha, cv_treated$member)[["mean"]]

# Status reasons quote these values; the checks stop the build when a rerun no longer supports them.
pct <- function(x) sprintf("%+.1f%%", 100 * (x - 1))
f2 <- function(x) formatC(x, format = "f", digits = 2)
target <- function(id) syn$target_center[ids == id]
rice_ch4 <- rice_ref$ch4_kgC_ha
v <- list(
  cover_vs_target = formatC(model["cover_soc", "model_mean"] / syn$target_center[ids == "cover_soc"],
                            format = "f", digits = 1),
  cover_median = fmt1(model["cover_soc", "model_median_site_member"], "rate"),
  cover_npp = f2(cover_npp), cover_gain = f2(cover_gain),
  cover_kept = sprintf("%.0f%%", 100 * cover_gain / cover_npp),
  till_zero_share = sprintf("%.0f%%", 100 * model["till_zero_soc", "model_mean"] /
                              syn$target_center[ids == "till_zero_soc"]),
  nt_jan1 = fmt1(prev_till_zero, "rate"),
  ctl_cover = f2(-ctl_mean[["cover_none"]]), ctl_till = f2(-ctl_mean[["tillage_reference"]]),
  ctl_fert = f2(-ctl_mean[["fertilizer_reference"]]),
  org_ratio = fmt1(model["org_sub", "model_mean"], "ratio"),
  org_target = fmt1(syn$display_center[ids == "org_sub"], "ratio"),
  org_c = formatC(org_c_added, format = "f", digits = 0),
  org_n = formatC(org_n_multiple, format = "f", digits = 1),
  rice_ch4_median = formatC(stats::median(rice_ch4), format = "fg", digits = 2),
  rice_ch4_mean = formatC(mean(rice_ch4), format = "fg", digits = 2),
  nt_n2o_change = pct(model["till_zero_n2o", "model_mean"]),
  nt_n2o_lower = sprintf("%.0f%%", 100 * mean(nt$lrr < 0)),
  t_nt_n2o = sprintf("%.0f%%", 100 * (syn$display_center[ids == "till_zero_n2o"] - 1)),
  rice_one_n2o = pct(model["rice_one_n2o", "model_mean"]),
  rice_two_n2o = pct(model["rice_two_n2o", "model_mean"]),
  fix_median = fmt1(model["minN_dEFdN_N_fixing_crops", "model_median_site_member"], "slope"),
  fix_sites = as.character(length(n_fixing_sites)),
  fix_below = formatC(round(syn$target_center[ids == "minN_dEFdN_N_fixing_crops"] /
                              model["minN_dEFdN_N_fixing_crops", "model_median_site_member"]),
                      format = "d", big.mark = ","),
  t_fix = formatC(signif(target("minN_dEFdN_N_fixing_crops"), 3), format = "g", digits = 3),
  nonfix_median = fmt1(model["minN_dEFdN_non_N_fixing_crops", "model_median_site_member"], "slope"),
  nonfix_below = formatC(round(syn$target_center[ids == "minN_dEFdN_non_N_fixing_crops"] /
                                 model["minN_dEFdN_non_N_fixing_crops", "model_median_site_member"]),
                         format = "d", big.mark = ","),
  t_nonfix = formatC(signif(target("minN_dEFdN_non_N_fixing_crops"), 3), format = "g", digits = 3),
  ef_level = sprintf("%s%%", fmt1(model["minN_EF_level", "model_mean"], "percent")),
  ef_median = sprintf("%s%%", fmt1(model["minN_EF_level", "model_median_site_member"], "percent")),
  t_ef = sprintf("%s%%", fmt1(target("minN_EF_level"), "percent")),
  t_till = fmt1(target("till_zero_soc"), "rate"))
stopifnot(
  # carbon: right direction at every member, and cover up from the archive
  all(model[c("cover_soc", "till_zero_soc", "till_reduced_soc"), "model_p05"] > 0),
  model["cover_soc", "model_mean"] > model["cover_soc", "archive_value"],
  model["org_sub", "model_p05"] > 1,
  # carbon caveats: the control arms lose soil plus litter, faster than in the earlier December pass,
  # while the no tillage rate rose; nearly all of the cover rise from the archive was there before SIPNET
  # main; the added cover NPP is only partly kept as soil plus litter
  all(ctl_mean < 0), all(prev_ctl_mean < 0), all(ctl_mean < prev_ctl_mean),
  model["till_zero_soc", "model_mean"] > prev_till_zero,
  prev_cover - model["cover_soc", "archive_value"] >
    0.9 * (model["cover_soc", "model_mean"] - model["cover_soc", "archive_value"]),
  cover_npp > cover_gain, cover_gain > 0,
  # rice: the flooded reference makes almost no methane, so no ratio is formed
  stats::median(rice_ch4) < 1, mean(rice_ch4 == 0) > 0.5,
  # no tillage N2O-N falls, against a positive short-duration target
  model["till_zero_n2o", "model_p95"] < 1, mean(nt$lrr < 0) > 0.9, target("till_zero_n2o") > 0,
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
v$cover_jan1 <- fmt1(prev_cover, "rate")
v$ctl_low <- f2(-max(ctl_mean))
v$ctl_high <- f2(-min(ctl_mean))
headline <- fill(paste0(
  sprintf("**%s of the %d comparisons %s comparable yet: %d are qualified and %d blocked.** ",
          if (n_status[["comparable"]] == 0) "None" else n_status[["comparable"]], length(ids),
          if (n_status[["comparable"]] == 1) "is" else "are", n_status[["qualified"]], n_status[["blocked"]]),
  "Cover crops add {cover_model} Mg C/ha per eligible cover year, {cover_vs_target} times the ",
  "synthesis and up from {cover_archive} in the archive; the earlier December pass already gave ",
  "{cover_jan1}, so the rise comes from the December design rather than SIPNET main. The site-member ",
  "median is {cover_median}. No and reduced tillage add {till_zero} and {till_reduced} Mg C/ha per year, ",
  "against {t_till} for no tillage. Organic substitution raises soil C alone by a ratio of {org_ratio}, ",
  "against {org_target}, while the arm adds {org_c} Mg C/ha of organic C over 2016–2023. In all four ",
  "carbon rows the control arm loses {ctl_low} to {ctl_high} Mg C/ha of soil plus litter a year and ",
  "soil N starts from the initial-condition files; neither is checked yet. The flooded rice reference ",
  "makes almost no methane, so the drying ratios cannot be formed. N2O-N changes {nt_n2o_change} under ",
  "no tillage, against about {t_nt_n2o} more in the short-duration class, and the fertilizer-induced ",
  "emission factor is {ef_level} of applied N (site-member median {ef_median}), against {t_ef}."))

# Site sets, and how the completed cover pairs become the pairs used.
cover_completed <- completed("cover_annual", "cover_none")
cover_dropped <- dropped("cover_annual", "cover_none")
cover_short <- sum(cv_treated$cover_sensitivity_years > 0)
stopifnot(cover_completed - cover_dropped - cover_short == nrow(cv), sites_per_member[1] < sites_per_member[2])
site_sets <- sprintf(paste(
  "Excluded runs drop their pairs, so each member averages over its own set of points: the no tillage",
  "comparison uses %d to %d of the %d eligible points in a member. Over the %d points complete in every",
  "member, no tillage gives %s Mg C/ha per year instead of %s. Of the %s completed cover pairs, %d drop",
  "with an excluded run and %d more are left out because a cover year at that site-member has only a",
  "60 to 89 day fallow gap (a sensitivity year), leaving the %d used."),
  sites_per_member[1], sites_per_member[2], length(annual_sites), length(common_sites),
  fmt1(till_common, "rate"), v$till_zero, count(cover_completed), cover_dropped, cover_short, nrow(cv))

# Run notes for "What is not matched yet": control-arm soil carbon, crop growth, soil N and N2O, and the
# excluded runs. The earlier December pass is recomputed from its arm totals where the grouping allows;
# the PFT groups come from compare_main.py, whose all-sites and alfalfa levels are reproduced first.
arm_level <- function(arm, group, variable, col) {
  x <- arm_levels[[col]][arm_levels$arm == arm & arm_levels$group == group & arm_levels$variable == variable]
  stopifnot(length(x) == 1)
  x
}
level_mean <- function(totals, arm, variable, sites) {
  x <- totals[totals$arm == arm & totals$site_id %in% sites & is.finite(totals[[variable]]), ]
  mean(tapply(x[[variable]], x$member, mean))
}
all_sites <- unique(tot$site_id)
alfalfa_sites <- unique(alfalfa_compare$site_id)
for (vv in c("gpp_MgC_ha", "d_soil_only_MgC_ha", "max_lai")) {
  stopifnot(abs(arm_level("cover_none", "all sites", vv, "jan1_mean") -
                  level_mean(prev_tot, "cover_none", vv, all_sites)) < 1e-3,
            abs(arm_level("cover_none", "all sites", vv, "main_mean") -
                  level_mean(tot, "cover_none", vv, all_sites)) < 1e-3,
            abs(arm_level("cover_none", "alfalfa", vv, "jan1_mean") -
                  level_mean(prev_tot, "cover_none", vv, alfalfa_sites)) < 1e-3,
            abs(arm_level("cover_none", "alfalfa", vv, "main_mean") -
                  level_mean(tot, "cover_none", vv, alfalfa_sites)) < 1e-3)
}
alfalfa_runs <- tot[tot$arm == "cover_none" & tot$years_ok == 8 & tot$site_id %in% alfalfa_sites, ]
gpp_ratio <- function(group) arm_level("cover_none", group, "gpp_MgC_ha", "main_mean") /
  arm_level("cover_none", group, "gpp_MgC_ha", "jan1_mean")
# Writer changes the run summary records from its parameter probes (contrast_summary.md is in the manifest).
grab <- function(pattern) {
  m <- regmatches(run_summary, regexec(pattern, run_summary))
  m <- unique(m[lengths(m) > 0])
  stopifnot(length(m) == 1)
  m[[1]][-1]
}
grass_lai <- grab("Grass starts with ([0-9.]+) times the jan1 laiInit")
soil_n <- as.numeric(grab(paste0("soilOrgNInit is now the IC soil N, median ([0-9]+) g N/m2 \\(range [^)]*\\) ",
                                 "against ([0-9]+) in every jan1 run")))
soil_cn <- as.numeric(grab("soil C:N median ([0-9.]+) \\(range [^)]*\\) against ([0-9.]+) in the jan1 pass"))
ref_n2o <- tot$n2o_kgN_ha[tot$arm == "fertilizer_reference" & tot$years_ok == 8]
prev_ref_n2o <- prev_tot$n2o_kgN_ha[prev_tot$arm == "fertilizer_reference"]
prev_fix_median <- stats::median(prev_efp$slope[prev_efp$fix])
prev_nonfix_median <- stats::median(prev_efp$slope[!prev_efp$fix])
stopifnot(sum(alfalfa_runs$max_lai > 15) > 0, gpp_ratio("alfalfa") > 1, gpp_ratio("grass") > 1,
          as.numeric(grass_lai) > 1, soil_n[1] > soil_n[2], soil_cn[1] < soil_cn[2],
          stats::median(ref_n2o) > stats::median(prev_ref_n2o), mean(ref_n2o) > mean(prev_ref_n2o),
          model["minN_dEFdN_N_fixing_crops", "model_median_site_member"] < prev_fix_median,
          model["minN_dEFdN_non_N_fixing_crops", "model_median_site_member"] < prev_nonfix_median,
          prev_fix_median < target("minN_dEFdN_N_fixing_crops"),
          prev_nonfix_median < target("minN_dEFdN_non_N_fixing_crops"))
words <- c("one", "two", "three", "four", "five", "six", "seven", "eight", "nine")
in_words <- function(n) if (n <= 9) words[n] else as.character(n)
and_list <- function(x) if (length(x) <= 1) x else paste(paste(x[-length(x)], collapse = ", "), "and", x[length(x)])
f0 <- function(x) formatC(x, format = "f", digits = 0)
sgn <- function(x) sprintf("%+.2f", x)
n_cause <- table(factor(cause_of, levels = names(causes)))
cn <- control_arms$cover_none
run_notes <- c(
  paste0("- **Soil carbon in the control arms.** The control arms lose soil carbon fast. At the ",
         length(annual_sites), " eligible points the arm without cover loses ", sprintf("%.1f", -cn[["total"]]),
         " of the ", sprintf("%.1f", cn[["start"]]), " Mg C/ha of soil plus litter it starts with over ",
         "2016–2023, a change of ", sgn(ctl_mean[["cover_none"]]), " Mg C/ha per year (5th to 95th ",
         "percentile of members ", sgn(cn[["p05"]]), " to ", sgn(cn[["p95"]]), "). The tillage reference ",
         "changes by ", sgn(ctl_mean[["tillage_reference"]]), " and the fertilizer reference, at the ",
         length(organic_sites), " organic substitution points, by ", sgn(ctl_mean[["fertilizer_reference"]]),
         ". That is ", sprintf("%.1f", min(ctl_mean / prev_ctl_mean)), " to ",
         sprintf("%.1f", max(ctl_mean / prev_ctl_mean)), " times the change in the earlier December pass (",
         and_list(sgn(prev_ctl_mean)), " in the same order), and over the same step the no tillage rate rose from ", v$nt_jan1,
         " to ", v$till_zero, " Mg C/ha per year. Every carbon row is the difference between two arms that ",
         "lose carbon this fast, and no spin-up has checked whether the initial soil C is near equilibrium."),
  paste0("- **Crop growth.** Alfalfa now regrows after each harvest. At the alfalfa points, in the arm ",
         "without cover, its 2016–2023 GPP is ", sprintf("%.1f", gpp_ratio("alfalfa")), " times that of ",
         "the earlier December pass, and its maximum LAI is above 15 in ", sum(alfalfa_runs$max_lai > 15),
         " of ", nrow(alfalfa_runs), " site-members (up to ", f0(max(alfalfa_runs$max_lai)), "), well above ",
         "field values, which points at the alfalfa parameters. Grass starts with ", grass_lai, " times the ",
         "earlier leaf area (the develop writer computes it per kg C) and its GPP is ",
         sprintf("%.1f", gpp_ratio("grass")), " times higher."),
  paste0("- **Soil N and N₂O.** Soil organic N now starts from the initial-condition files, a median of ",
         f0(soil_n[1]), " g N/m² against ", f0(soil_n[2]), " in every run of the earlier pass (about ",
         f0(soil_n[1] / soil_n[2]), " times as much), so the median soil C:N falls from about ", f0(soil_cn[2]),
         " to ", f0(soil_cn[1]), ". Fertilizer reference N₂O-N over 2016–2023 rises from a site-member median ",
         "of ", f0(stats::median(prev_ref_n2o)), " to ", f0(stats::median(ref_n2o)), " kg N/ha (mean ",
         f0(mean(prev_ref_n2o)), " to ", f0(mean(ref_n2o)), "), and every N₂O-N row carries that rise: the ",
         "emission factor level moves from ", sprintf("%.1f%%", 100 * mean(prev_efp$level)), " to ", v$ef_level,
         " and both dEF/dN medians fall further below their targets. The carbon rows come from the same ",
         "runs and carry the new soil N start too. The soil N initialization has not been checked against ",
         "measured soil N, and no N₂O-N row should be relied on until it is."),
  paste0("- **Excluded runs.** ", count(nrow(excluded)), " of the ", count(nrow(tot)), " runs (",
         sprintf("%.1f%%", 100 * nrow(excluded) / nrow(tot)), ") have no output and drop their pairs from ",
         "every number: ", count(n_cause[["round"]]), " stop on a stock below zero by less than 1e-4, ",
         count(n_cause[["death"]]), " on a negative stock where a plant dies, ", count(n_cause[["harvest"]]),
         " at ", in_words(length(harvest_sites)), " points whose events remove more than the whole pool on ",
         "one day (", and_list(harvest_sites), "), and ", count(n_cause[["setup"]]), " were never set up ",
         "because the develop writer fails on a zero-length crop segment at point ", and_list(setup_sites),
         " (every arm but the baseline). ",
         if (length(gone_sites)) paste0("Points ", and_list(gone_sites), " have no complete run in any arm; ",
           if (length(eligible_gone) == 0) "none of them is an eligible point. " else
             paste0(and_list(eligible_gone), if (length(eligible_gone) == 1) " is the only eligible point lost. "
                    else " are the eligible points lost. ")),
         "No run ends with NaN soil C. Each run's cause, stock, value and date are in ",
         "[`generated/v55/excluded_runs.csv`](generated/v55/excluded_runs.csv)."))

comparison <- cbind(match_info[c("pair_id", "comparison", "source_id", "subclass", "source_label")],
                    status = status$status, model[setdiff(names(model), "pair_id")], syn,
                    reason = status$reason, follow_up = status$follow_up)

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
stopifnot(abs(quantity_rows$end_c_difference_mean[quantity_rows$contrast == "cover"] - cover_gain) < 1e-9)

# Every check has passed: write the outputs, then (with --freeze) the manifest.
dir.create(out, recursive = TRUE, showWarnings = FALSE)
writeLines(headline, file.path(out, "headline.md"))
writeLines(site_sets, file.path(out, "site_sets.md"))
writeLines(run_notes, file.path(out, "run_notes.md"))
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
  `Model, mean [5–95%]` = model$model_text, `Model, site-member median` = model$median_text,
  `Archive, Sept (locations)` = model$archive_text, Synthesis = syn$center_text,
  `Synthesis spread` = syn$spread_text, `Pairs eligible / completed / used` = model$pairs_text,
  Status = status$status, check.names = FALSE), "comparison_table.md")
write_table(data.frame(Comparison = comparison$comparison, Status = status$status,
  Why = status$reason, `Next step` = status$follow_up, check.names = FALSE), "status_table.md")
write_table(data.frame(Comparison = comparison$comparison, Source = match_info$source_label,
  Scope = match_info$scope, `Synthesis statistic and weights` = match_info$synthesis_weights,
  `Measured quantity` = match_info$synthesis_support, `Model quantity` = match_info$model_quantity,
  `Model weights` = match_info$model_weights, check.names = FALSE), "sources_table.md")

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
             "Reproduced from both passes' arm totals: compare_main.py's all-sites and alfalfa levels of the arm without cover, EF at the reference rate.",
             "Synthesis targets and archived scorecard checked against the archived manifest."),
           file.path(out, "verification.txt"))
if (length(freeze)) {
  writeLines(jsonlite::toJSON(manifest, pretty = TRUE, auto_unbox = TRUE), manifest_file)
}
