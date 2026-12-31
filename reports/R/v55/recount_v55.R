# Recount eligible practice-contrast pairs at the 100 design sites using V5.5.
# Usage: Rscript recount_v55.R <site_info.csv> <management_dir> <crops_all_years.parq> <archive_exposure.csv> <out_dir> <crop2pft.csv>
# Read only. Writes per site-year classification, a summary table and the mineral N sites to <out_dir>.
suppressMessages({library(arrow); library(dplyr); library(tidyr)})
a <- commandArgs(TRUE)
sites <- read.csv(a[1], colClasses = "character")
mgmt <- a[2]; crops_f <- a[3]; arch_f <- a[4]; out <- a[5]
dir.create(out, showWarnings = FALSE, recursive = TRUE)
ids <- as.integer(sites$parcel_id)
years <- 2016:2023
n_members <- 20L

crops <- open_dataset(crops_f) |>
  filter(parcel_id %in% ids, year %in% years) |>
  select(parcel_id, year, season, CLASS, SUBCLASS, COVER) |>
  collect() |> mutate(parcel_id = as.integer(parcel_id), year = as.integer(year))
stopifnot(all(ids %in% crops$parcel_id))

main <- crops |> filter(season == 2) |>
  transmute(parcel_id, year, main_class = CLASS,
            main_code = ifelse(is.na(CLASS), NA, paste0(CLASS, SUBCLASS)))
# winter crop that is not itself a cover: any active non-main season flagged COVER = FALSE
winter <- crops |> filter(season != 2, !is.na(CLASS)) |>
  group_by(parcel_id, year) |>
  summarise(other_cash = any(!COVER %in% TRUE), other_cover = any(COVER %in% TRUE), .groups = "drop")

# group by the run's own crop -> pft table (bush berries and blueberries are woody, turf is grass);
# the CLASS letter is only a fallback for codes missing from it
pft_map <- read.csv(a[6], colClasses = "character")
sy <- tidyr::expand_grid(parcel_id = ids, year = years) |>
  left_join(main, by = c("parcel_id", "year")) |>
  left_join(winter, by = c("parcel_id", "year")) |>
  left_join(pft_map |> select(crop_code, pft), by = c("main_code" = "crop_code")) |>
  mutate(other_cash = coalesce(other_cash, FALSE), other_cover = coalesce(other_cover, FALSE),
         group = case_when(pft == "rice" ~ "rice",
                           pft %in% c("woody_perennial", "almond") ~ "woody",
                           pft %in% c("alfalfa", "grass") ~ "perennial_forage",
                           pft == "soil" ~ "idle_or_other",
                           !is.na(pft) ~ "annual",
                           main_class == "R" ~ "rice",
                           main_class %in% c("G", "F", "T") ~ "annual",
                           main_class == "P" ~ "perennial_forage",
                           main_class %in% c("C", "D", "V", "YP") ~ "woody",
                           TRUE ~ "idle_or_other"))
cat("crop years whose code is not in the pft table:", sum(is.na(sy$pft) & !is.na(sy$main_code)),
    paste(unique(sy$main_code[is.na(sy$pft) & !is.na(sy$main_code)]), collapse = " "), "\n")

# mineral and organic N by site, year and member (V5.5 members)
fert <- open_dataset(file.path(mgmt, "fertilization")) |>
  filter(parcel_id %in% ids) |> collect() |>
  mutate(parcel_id = as.integer(parcel_id), year = as.integer(format(date, "%Y")), min_n = nh4_n_kg_m2 + no3_n_kg_m2) |>
  filter(year %in% years) |>
  group_by(parcel_id, ens_id, year) |>
  summarise(min_n = sum(min_n), org_n_fert = sum(org_n_kg_m2), .groups = "drop")
ncc <- open_dataset(file.path(mgmt, "ncc")) |>
  filter(parcel_id %in% ids) |> collect() |>
  mutate(parcel_id = as.integer(parcel_id), year = as.integer(format(date, "%Y"))) |>
  filter(year %in% years) |>
  group_by(parcel_id, ens_id, year) |>
  summarise(org_n_ncc = sum(org_n_kg_m2), .groups = "drop")
members <- sort(unique(fert$ens_id))
cat("fertilizer members:", length(members), "\n")

sym <- tidyr::expand_grid(sy, ens_id = members) |>
  left_join(fert, by = c("parcel_id", "ens_id", "year")) |>
  left_join(ncc, by = c("parcel_id", "ens_id", "year")) |>
  mutate(across(c(min_n, org_n_fert, org_n_ncc), ~ coalesce(.x, 0)))

annual_like <- c("annual", "rice")
elig <- list(
  cover        = sy |> filter(group %in% annual_like),
  cover_open_winter = sy |> filter(group %in% annual_like, !other_cash),
  reduced_till = sy |> filter(group %in% annual_like),
  no_till      = sy |> filter(group %in% annual_like),
  rice_one_dry = sy |> filter(group == "rice"),
  rice_two_dry = sy |> filter(group == "rice")
)
summ <- bind_rows(lapply(names(elig), function(k) {
  d <- elig[[k]]
  tibble(contrast = k, sites = n_distinct(d$parcel_id), site_years = nrow(d),
         site_member_pairs = n_distinct(d$parcel_id) * length(members))
}))
org <- sym |> filter(group %in% annual_like, min_n > 0)
summ <- bind_rows(summ, tibble(
  contrast = "organic_vs_mineral", sites = n_distinct(org$parcel_id),
  site_years = nrow(distinct(org, parcel_id, year)),
  site_member_pairs = nrow(distinct(org, parcel_id, ens_id))))

# archive (Sept, monitoring member 001) for comparison
arch <- read.csv(arch_f, colClasses = "character") |> filter(startsWith(status, "prepared"))
arch_s <- arch |> group_by(practice) |> summarise(arch_sites = n_distinct(site_id), arch_site_years = n(), .groups = "drop")
map <- c(cover = "cover_annual", cover_open_winter = "cover_annual", reduced_till = "tillage_reduced",
         no_till = "tillage_zero", rice_one_dry = "rice_one_dry", rice_two_dry = "rice_two_dry",
         organic_vs_mineral = "organic_substitution")
summ <- summ |> mutate(practice = map[contrast]) |> left_join(arch_s, by = "practice") |> select(-practice)

grp <- sy |> count(group, name = "site_years") |>
  left_join(sy |> group_by(group) |> summarise(sites_any_year = n_distinct(parcel_id)), by = "group")

write.csv(sy, file.path(out, "site_year_class_v55.csv"), row.names = FALSE)
write.csv(summ, file.path(out, "eligible_pairs_v55.csv"), row.names = FALSE)
print(as.data.frame(grp)); cat("\n"); print(as.data.frame(summ))

# sites that changed eligibility vs the archive
arch_sites <- function(p) unique(arch$site_id[arch$practice == p])
for (p in c("cover", "rice_one_dry")) {
  now <- as.character(unique(elig[[p]]$parcel_id)); was <- arch_sites(map[[p]])
  cat(sprintf("\n%s: now %d, archive %d, gained %d, lost %d\n", p, length(now), length(was),
              length(setdiff(now, was)), length(setdiff(was, now))))
  cat(" gained:", head(setdiff(now, was), 40), "\n lost:", head(setdiff(was, now), 40), "\n")
}
cat("\nsites with zero mineral N in every annual year and member:",
    setdiff(unique(sy$parcel_id[sy$group %in% annual_like]), unique(org$parcel_id)), "\n")
# Per annual or rice site: its annual or rice crop years, and the members with mineral N in at least one of
# them. calibration reports/R/build_practice_v55.R takes the organic substitution sites from this table.
mineral_n <- sy |> filter(group %in% annual_like) |> count(parcel_id, name = "annual_rice_years") |>
  left_join(org |> distinct(parcel_id, ens_id) |> count(parcel_id, name = "members_with_mineral_n"),
            by = "parcel_id") |>
  mutate(members_with_mineral_n = coalesce(members_with_mineral_n, 0L)) |> arrange(parcel_id)
write.csv(mineral_n, file.path(out, "mineral_n_sites_v55.csv"), row.names = FALSE)
cat("rice site-years by site:\n"); print(table(elig$rice_one_dry$parcel_id))
