#!/usr/bin/env Rscript
# ---------------------------------------------------------------------------
# data-raw/piml_specification_checks.R
#
# The specification paragraphs of the Pillar-2 section quote three numbers
# about the multi-horizon sample: the median kappa (how much of the
# y0 -> y_inf gap the median profile closes), and how a lognormal likelihood
# compares with a Gaussian one when the deepest horizon is held out. Those
# numbers were computed once, interactively, and typed into the text; when the
# sample was clipped to the IBGE Cerrado polygon they no longer described it.
# This script computes them from the record cache.
#
# The third number in those paragraphs -- how often the pre-2.0 free-sign
# parameterisation returned an inadmissible fit -- cannot be recomputed: that
# parameterisation no longer exists in the package. The manuscript reports it
# as a historical observation on the earlier sample, with its NEWS.md entry.
#
# Output: inst/extdata/piml_specification_checks.rds (aggregates only)
# ---------------------------------------------------------------------------

suppressMessages(pkgload::load_all(".", quiet = TRUE))
source("data-raw/records.R")  # record-level inputs, not shipped

D <- readRDS(records_path("piml_wosis_cerrado"))
h <- D$horizons
profs <- lapply(split(h, h$profile_id), function(s) s[order(s$top), ])
message(sprintf("%d profiles, %d horizons", length(profs), nrow(h)))

# -- 1. kappa over all profiles, full-profile fits ---------------------------
kap <- vapply(profs, function(s) {
  f <- tryCatch(piml_profile_fit(s$depth_mid, s$soc_g_kg,
                                 top = s$top, bottom = s$bottom),
                error = function(e) NULL)
  if (is.null(f)) NA_real_ else unname(f$params$kappa)
}, numeric(1))
kappa <- list(n_fitted = sum(is.finite(kap)), n = length(kap),
              median = stats::median(kap, na.rm = TRUE),
              gap_closed_at_median = 1 - exp(-stats::median(kap, na.rm = TRUE)))
message(sprintf("median kappa %.2f -> the median profile closes %.0f%% of its gap",
                kappa$median, 100 * kappa$gap_closed_at_median))

# -- 2. lognormal vs Gaussian, deepest horizon held out ----------------------
pred_deepest <- function(s, family) {
  k <- nrow(s); tr <- s[-k, ]; te <- s[k, ]
  if (nrow(tr) < 3L) return(NA_real_)
  f <- tryCatch(piml_profile_fit(tr$depth_mid, tr$soc_g_kg, top = tr$top,
                                 bottom = tr$bottom, family = family),
                error = function(e) NULL)
  if (is.null(f)) return(NA_real_)
  tryCatch(as.numeric(.piml_layer_mean(te$top, te$bottom, f$params)),
           error = function(e) NA_real_)
}
obs <- vapply(profs, function(s) s$soc_g_kg[nrow(s)], numeric(1))
p_ln <- vapply(profs, pred_deepest, numeric(1), family = "lognormal")
p_ga <- vapply(profs, pred_deepest, numeric(1), family = "gaussian")
ok <- is.finite(p_ln) & is.finite(p_ga) & abs(p_ln) < 1e4 & abs(p_ga) < 1e4
e_ln <- abs(p_ln - obs)[ok]; e_ga <- abs(p_ga - obs)[ok]
likelihood <- list(
  n = sum(ok), n_dropped = sum(!ok),
  lognormal_wins = sum(e_ln < e_ga), gaussian_wins = sum(e_ga < e_ln),
  p = stats::wilcox.test(e_ln, e_ga, paired = TRUE)$p.value,
  mae_lognormal = mean(e_ln), mae_gaussian = mean(e_ga),
  rmse_lognormal = sqrt(mean(e_ln^2)), rmse_gaussian = sqrt(mean(e_ga^2)),
  median_ae_lognormal = stats::median(e_ln),
  median_ae_gaussian = stats::median(e_ga))
str(likelihood)

out <- list(kappa = kappa, likelihood = likelihood,
            n_profiles = length(profs), n_horizons = nrow(h),
            depth_median = stats::median(D$profiles$z_max),
            depth_max = max(D$profiles$z_max),
            n_monotone = sum(D$profiles$monotone_decreasing),
            n_bbox_profiles = D$meta$n_profiles_bbox_all_horizons,
            n_duplicates_removed = length(D$meta$duplicate_profiles_removed),
            provenance = edaphos_provenance(),
            built_by = "data-raw/piml_specification_checks.R")
saveRDS(out, "inst/extdata/piml_specification_checks.rds", version = 3,
        compress = "xz")
message("wrote inst/extdata/piml_specification_checks.rds")
