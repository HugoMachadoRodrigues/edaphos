#!/usr/bin/env Rscript
# ---------------------------------------------------------------------------
# data-raw/check_record_totals.R
#
# Check, before any table is generated, that the rebuilt record-level samples
# are the samples the manuscript describes.
#
# The published results rest on three record-level samples, all drawn from
# the WoSIS extract of April 2026 that case_cerrado_prepare.R saves in
# tools/case_cerrado/, and all clipped to the IBGE 2019 Cerrado polygon
# (cerrado_domain.R). Each total is counted here from the profiles
# themselves, with the filter of the script that uses them, not read from a
# bundle's own summary:
#
#   benchmark  1,095  topsoil profiles of tools/case_cerrado/case_cerrado_bundle.rds
#                     (step 1) with the response, coordinates and the ten
#                     benchmark covariates observed, the filter of
#                     benchmark_wosis_6pillar.R
#   causal     1,096  profiles of the record causal_cerrado_real_v2 (step 2)
#   depth        281  profiles of the record piml_wosis_cerrado (step 3)
#   monotone     239  of those whose horizons above the deepest are
#                     non-increasing in carbon, at least three of them, the
#                     validity-domain rule of piml_depth_benchmark.R
#
# Each line reports one of three outcomes: "ok"; "missing", when the file it
# is counted from does not exist, so the step that writes it has not been
# run; or "different sample", when the file exists but holds another number
# of profiles -- which is what a fresh WoSIS request returns once WoSIS has
# changed since April 2026. A different sample does not stop the
# record-level tables from being recomputed; they will not match the
# published ones. Every number in the text still recomputes from the
# aggregates shipped in inst/extdata.
#
# restore_records.R does NOT produce these samples: it restores the August
# 2026 snapshot, taken before the biome clip, whose causal and depth samples
# hold 3,077 and 1,105 profiles.
#
# Usage, from the package root:  Rscript data-raw/check_record_totals.R
# Exits with status 1 if any total is missing or differs.
# ---------------------------------------------------------------------------

source("data-raw/records.R")

expected <- c(benchmark = 1095L, causal = 1096L, depth = 281L, depth_monotone = 239L)

step1 <- file.path("tools", "case_cerrado", "case_cerrado_bundle.rds")
src <- c(benchmark      = step1,
         causal         = records_path("causal_cerrado_real_v2"),
         depth          = records_path("piml_wosis_cerrado"),
         depth_monotone = records_path("piml_wosis_cerrado"))

count_benchmark <- function(p) {
  # benchmark_wosis_6pillar.R: response and coordinates present, then
  # complete cases on map, mat, slope, elev, clay, sand, bd and the three
  # land-cover fractions
  v <- c("soc_topsoil_gkg", "lon", "lat", "wc_bio_12", "wc_bio_01", "slope",
         "elev", "soilgrids_clay", "soilgrids_sand", "soilgrids_bdod",
         "wc_landcover_trees", "wc_landcover_cropland", "wc_landcover_grassland")
  sum(stats::complete.cases(readRDS(p)$profiles[, v]))
}
depth_profiles <- function(p) {
  h <- readRDS(p)$horizons
  lapply(split(h, h$profile_id), function(s) s[order(s$top), ])
}
count_monotone <- function(p) {
  # piml_depth_benchmark.R, task B: the deepest horizon is held out, the
  # profile is in the domain if the training horizons never increase, and a
  # split with fewer than three training horizons is not fitted
  sum(vapply(depth_profiles(p), function(s) {
    tr <- s[-nrow(s), , drop = FALSE]
    nrow(tr) >= 3L && all(diff(tr$soc_g_kg) <= 0)
  }, logical(1)))
}
counters <- list(benchmark      = count_benchmark,
                 causal         = function(p) nrow(readRDS(p)$profiles),
                 depth          = function(p) length(depth_profiles(p)),
                 depth_monotone = count_monotone)

observed <- vapply(names(expected), function(k)
  if (file.exists(src[[k]])) as.integer(counters[[k]](src[[k]])) else NA_integer_,
  integer(1))

# The shipped aggregates must agree with the paper as well.
ext <- function(n) readRDS(file.path("inst", "extdata", paste0(n, ".rds")))
shipped <- c(
  benchmark      = as.integer(ext("benchmark_wosis_6pillar")$n_profiles),
  causal         = as.integer(ext("causal_cerrado_real_v2")$n_profiles),
  depth          = as.integer(ext("piml_depth_benchmark")$n_profiles),
  depth_monotone = as.integer(ext("piml_depth_benchmark")$n_monotone))

status <- ifelse(is.na(observed), "missing",
                 ifelse(observed == expected, "ok", "different sample"))
status[shipped != expected] <- paste(status[shipped != expected],
                                     "(shipped aggregate differs)")

tab <- data.frame(sample = names(expected), expected = expected,
                  counted = observed, shipped = shipped, status = status,
                  counted_from = sub("^\\./", "", unname(src)), row.names = NULL)
print(tab, row.names = FALSE)

if (any(status == "missing"))
  message("\n'missing': the step that writes that file has not been run. ",
          "Follow RUN-ORDER.md, \"Rebuilding the record-level samples\".")
if (any(grepl("different sample", status)))
  message("\n'different sample': the file exists but holds another sample, ",
          "most likely because WoSIS has changed since the extract of April ",
          "2026. The record-level tables will not reproduce exactly; the ",
          "numbers in the text still recompute from inst/extdata.")
if (!all(status == "ok")) quit(status = 1L)
message("\nThe rebuilt samples match the manuscript.")
