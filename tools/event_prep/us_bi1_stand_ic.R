#!/usr/bin/env Rscript
# Put the US-Bi1 alfalfa stand into its initial condition files (decided 2026-12-03 on
# calibration#19). The run starts on 2017-01-01 with a stand that went in about 2013 (Paw U et al.
# 2018, Field Campaign Report, Appendix B, p. B-SI-8), so it has crowns and roots and no planting
# event (us_bi1_build_events.R).
#
# usage: us_bi1_stand_ic.R <ic_dir> <out_dir>
#   ic_dir:  the bare US-Bi1 IC_site_US-Bi1_<n>.nc files, with no plant (calval_sa_inputs v0.4
#            US-Bi1/IC as of its 2026-11-30 update)
#   out_dir: where the stand files and stand_params.csv go; ic_dir is not changed
#
# A US-Bi1 run needs the stand files as its IC and the two root fractions below. events.json has
# no planting, so a run on the bare files has no plant at all. A file without
# coarse_root_carbon_content is a bare one. Where the stand files are on S3 is in the
# calval_sa_inputs v0.4 README.
#
# Every member gets the same plant pools; soil C, soil N and soil moisture stay as they are.
# Pools, kg C m-2:
#   coarse root 0.300  crowns and taproots: the median of the four three year old fields in Cela
#                      et al. 2013 Table 1 (taproot plus crown biomass x its C, 0-30 cm, lateral
#                      roots left out): 102, 245, 362 and 422 g C m-2, median 304
#   fine root   0.100  the roots split 75% coarse and 25% fine (decided 2026-12-03 on
#                      calibration#19)
#   shoots      0.060  standing stubble after a cut: the median Russell Ranch alfalfa cut, 3699 kg
#                      dry matter/ha (cal-val-data, 78 records), with 74.4% of the shoots removed,
#                      leaves 1.27 Mg/ha, about 60 g C m-2 (decided 2026-12-03 on calibration#19)
#   of which 90% stem (wood) and 10% leaf (decided 2026-12-03 on calibration#19). AbvGrndWood is
#   the whole 0.060, since the v0.4 IC files count it as wood plus leaf.
#
# PEcAn's write.config.SIPNET takes wood and leaf C from these files (LAI is leaf C times the
# member's SLA) but not the roots: it sets plantWoodInit = wood / (1 - fineRootFrac -
# coarseRootFrac) with both fractions from its parameter file: PEcAn.SIPNET's stock file for the
# run's SIPNET revision (template.param_v2 for SIPNET 2, template.param in older PEcAn.SIPNET),
# 0.2 each, unless settings$model$default.param names another. SIPNET uses them only to split
# plantWoodInit at the start. So the run must also set coarseRootFrac and fineRootFrac to the values
# written to stand_params.csv, where the run's SIPNET parameters are set; this repository does not
# control that yet (top-level README, Known gaps). With the stock file's 0.2 the stand would start
# with 18 g C m-2 in each root pool.
# The root pools are still written to the files, as coarse_root_carbon_content and
# fine_root_carbon_content, so the file records the stand.
# With the stock file's fracLeafFall 1, leafOnDay 144 and leafOffDay 285, write.config.SIPNET also
# sets laiInit to 0 on a 1 January start, so the leaf does not reach SIPNET; the stem and roots do.

args <- commandArgs(trailingOnly = TRUE)
if (length(args) != 2L) stop("usage: us_bi1_stand_ic.R <ic_dir> <out_dir>")
ic_dir <- args[1]
out_dir <- args[2]

COARSE <- 0.300
FINE <- 0.100
SHOOTS <- 0.060
LEAF <- 0.1 * SHOOTS
WOOD <- SHOOTS - LEAF
# LAI from leaf C with the alfalfa prior's median SLA, 21.2 m2 per kg dry leaf, and 48% C. PEcAn
# recomputes LAI from leaf C and the member's own SLA, so this value only keeps the file consistent.
LAI <- round(LEAF / 0.48 * 21.2, 3)

files <- list.files(ic_dir, pattern = "^IC_site_US-Bi1_[0-9]+\\.nc$", full.names = TRUE)
if (length(files) != 100L) stop("expected 100 US-Bi1 IC files in ", ic_dir, ", found ", length(files))
dir.create(out_dir, showWarnings = FALSE, recursive = TRUE)
# file.copy refuses only the same path string; another spelling of ic_dir would truncate the input
if (normalizePath(out_dir) == normalizePath(ic_dir)) stop("out_dir must not be ic_dir")

frac <- round(c(coarseRootFrac = COARSE, fineRootFrac = FINE) / (WOOD + COARSE + FINE), 6)
set_vars <- c(AbvGrndWood = SHOOTS, wood_carbon_content = WOOD, leaf_carbon_content = LEAF, LAI = LAI)
new_vars <- c(coarse_root_carbon_content = COARSE, fine_root_carbon_content = FINE)

for (f in files) {
  out <- file.path(out_dir, basename(f))
  stopifnot(file.copy(f, out, overwrite = TRUE))
  nc <- ncdf4::nc_open(out, write = TRUE)
  have <- names(nc$var)
  stopifnot(all(names(set_vars) %in% have), !any(names(new_vars) %in% have))
  # the bare v0.4 files have no plant; a plant already here means the input is not one of them
  stopifnot(all(vapply(names(set_vars), function(v) ncdf4::ncvar_get(nc, v), 0) == 0))
  for (v in names(set_vars)) ncdf4::ncvar_put(nc, v, set_vars[[v]])
  time_dim <- nc$dim$time
  for (v in names(new_vars)) {
    nc <- ncdf4::ncvar_add(nc, ncdf4::ncvar_def(v, "kg C m-2", list(time_dim), missval = -999, prec = "double"))
    ncdf4::ncvar_put(nc, v, new_vars[[v]])
  }
  ncdf4::ncatt_put(nc, 0, "us_bi1_stand", sprintf(paste(
    "Alfalfa stand at 2017-01-01 written by calibration tools/event_prep/us_bi1_stand_ic.R:",
    "coarse root %.3f, fine root %.3f, wood %.3f, leaf %.3f kg C m-2. write.config.SIPNET does not",
    "read the root pools, so a run needs coarseRootFrac %.6f and fineRootFrac %.6f."),
    COARSE, FINE, WOOD, LEAF, frac[["coarseRootFrac"]], frac[["fineRootFrac"]]))
  ncdf4::nc_close(nc)
}

params <- data.frame(
  parameter = names(frac),
  value = unname(frac),
  note = sprintf("with wood_carbon_content %.3f kg C m-2, gives plantWoodInit %.0f g C m-2 split %.0f wood, %.0f coarse root, %.0f fine root",
                 WOOD, 1000 * (WOOD + COARSE + FINE), 1000 * WOOD, 1000 * COARSE, 1000 * FINE))
utils::write.csv(params, file.path(out_dir, "stand_params.csv"), row.names = FALSE)
message("wrote ", length(files), " files and stand_params.csv to ", out_dir)
print(params[, 1:2], row.names = FALSE)
