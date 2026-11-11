#!/usr/bin/env Rscript
# ---------------------------------------------------------------------------
# data-raw/p4_leakage_check.R
#
# How much does the leaked channel know about the label?
#
# The Pillar 4 encoder's input stack begins with SoilGrids topsoil organic
# carbon, so every embedding is a function of another product's estimate of
# the quantity the benchmark predicts. The manuscript states what that layer
# alone is worth; this script is where those numbers come from (they were
# typed into the text before it existed).
#
# Measured on the 1,095 profiles and the buffered spatial folds of the
# six-method benchmark, on its response scale (log1p g/kg):
#   * Pearson and Spearman correlation between the SoilGrids 0-5 cm carbon
#     layer at each profile's coordinate and the WoSIS topsoil measurement;
#   * a linear model with that layer as its only predictor, scored per fold
#     by NSE against the training-fold mean, averaged over folds exactly as
#     the benchmark's nse_mean is.
#
# Input:  record cache; the real 31-channel stack (EDAPHOS_GEOCACHE)
# Output: inst/extdata/p4_leakage_check.rds (aggregates only)
# ---------------------------------------------------------------------------

suppressMessages(pkgload::load_all(".", quiet = TRUE))
source("data-raw/records.R")  # record-level inputs, not shipped
suppressMessages(library(terra))

prof <- readRDS(records_path("causal_cerrado_real"))$profiles
prof <- prof[!is.na(prof$soc_topsoil_gkg) & !is.na(prof$lon) & !is.na(prof$lat), ]
cov_cols <- c("wc_bio_12", "wc_bio_01", "slope", "elev", "soilgrids_clay",
              "soilgrids_sand", "soilgrids_bdod", "wc_landcover_trees",
              "wc_landcover_cropland", "wc_landcover_grassland")
prof <- prof[stats::complete.cases(prof[, intersect(cov_cols, names(prof))]), ]

SF <- readRDS("data-raw/build/benchmark_wosis_p4_p5_p7.rds")$spatial_folds
stopifnot(SF$n == nrow(prof))

bbox <- c(min(prof$lon) - 0.2, min(prof$lat) - 0.2,
          max(prof$lon) + 0.2, max(prof$lat) + 0.2)
stk <- foundation_build_cerrado_stack(
  bbox = bbox, target_res = 0.01, schema = "v1_encoder",
  cache_dir = Sys.getenv("EDAPHOS_GEOCACHE",
                         tools::R_user_dir("edaphos", which = "cache")))
sg <- terra::extract(stk[[1]], as.matrix(prof[, c("lon", "lat")]))[, 1]
stopifnot(grepl("soc", names(stk)[1]))

y_raw <- prof$soc_topsoil_gkg
y <- log1p(y_raw)
ok <- is.finite(sg)

nse <- function(t, p, n) 1 - sum((t - p)^2) / sum((t - n)^2)
fold_nse <- vapply(seq_along(SF$test), function(fd) {
  tr <- intersect(SF$train[[fd]], which(ok)); te <- intersect(SF$test[[fd]], which(ok))
  m <- stats::lm(y ~ sg, data = data.frame(y = y[tr], sg = sg[tr]))
  nse(y[te], stats::predict(m, data.frame(sg = sg[te])), mean(y[tr]))
}, 0)

out <- list(
  provenance = edaphos_provenance(),
  n_profiles = nrow(prof), n_with_layer = sum(ok),
  layer = names(stk)[1],
  pearson_r = stats::cor(sg[ok], y_raw[ok]),
  spearman_rho = stats::cor(sg[ok], y_raw[ok], method = "spearman"),
  pearson_r_log = stats::cor(sg[ok], y[ok]),
  fold_nse = fold_nse, nse_mean = mean(fold_nse),
  response_scale = "log1p(g/kg)", buffer_km = SF$buffer_km,
  built_by = "data-raw/p4_leakage_check.R")
print(out[c("n_with_layer", "pearson_r", "spearman_rho", "nse_mean")])
saveRDS(out, "inst/extdata/p4_leakage_check.rds", version = 3, compress = "xz")
message("wrote inst/extdata/p4_leakage_check.rds")
