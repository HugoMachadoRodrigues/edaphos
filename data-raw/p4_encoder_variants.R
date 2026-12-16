#!/usr/bin/env Rscript
# ---------------------------------------------------------------------------
# data-raw/p4_encoder_variants.R
#
# Pillar 4 with three encoders, on the same buffered folds of the six-method
# benchmark:
#   v1     the published encoder (20,000 steps, 31 channels)
#   nosoc  the same, trained without the SoilGrids carbon channel
#          (data-raw/pretrain_cerrado_train_nosoc.R)
#   v2     the 200,000-step encoder (data-raw/pretrain_cerrado_train_v2.R)
#
# Each variant is a run of data-raw/benchmark_wosis_p4_p5_p7.R with
# EDAPHOS_ENCODER pointing at it and EDAPHOS_P457_OUT naming its output. The
# question the nosoc run answers is whether the embeddings' place in the
# benchmark comes from the leaked carbon layer; the v2 run, whether ten
# times the training helps.
#
# Scores: per-fold NSE against the training-fold mean (averaged, as the
# benchmark does) and RMSE on log1p(g/kg); and, because five folds are too
# few to test, a paired Wilcoxon test of per-profile absolute error between
# each variant and v1, and between each variant and the quantile forest on
# raw covariates run in the same harness.
#
# Output: inst/extdata/p4_encoder_variants.rds (aggregates only)
# ---------------------------------------------------------------------------

suppressMessages(pkgload::load_all(".", quiet = TRUE))

RUNS <- c(v1    = "data-raw/build/benchmark_wosis_p4_p5_p7.rds",
          nosoc = "data-raw/build/benchmark_wosis_p4_p5_p7_nosoc.rds",
          v2    = "data-raw/build/benchmark_wosis_p4_p5_p7_v2.rds")
RUNS <- RUNS[file.exists(RUNS)]
stopifnot("the v1 run is the reference" = "v1" %in% names(RUNS))

per_profile <- function(path, slot) {
  b <- readRDS(path)$posterior_bank
  unlist(lapply(b, function(f) abs(f[[slot]] - f$truth)))
}
agg <- function(path) {
  a <- readRDS(path)$cv_aggregate
  # R-squared against the test-fold mean, interval width and run time travel
  # with the rest: Table 13 prints them for every other row.
  a[grepl("^P4", a$method), c("rmse_mean", "nse_mean", "r2_mean",
                              "picp90_mean", "mpiw90_mean", "crps_mean",
                              "elapsed_sum")]
}
ref_v1  <- per_profile(RUNS[["v1"]], "p4")
ref_qrf <- per_profile(RUNS[["v1"]], "p5")
# the folds and truth must be identical across runs for a paired test
truth_of <- function(path) unlist(lapply(readRDS(path)$posterior_bank, `[[`, "truth"))
for (r in RUNS) stopifnot(isTRUE(all.equal(truth_of(r), truth_of(RUNS[["v1"]]))))

tab <- do.call(rbind, lapply(names(RUNS), function(v) {
  e <- per_profile(RUNS[[v]], "p4")
  cbind(encoder = v, agg(RUNS[[v]]),
        mae = mean(e),
        p_vs_v1 = if (v == "v1") NA_real_ else
          stats::wilcox.test(e, ref_v1, paired = TRUE)$p.value,
        better_than_v1 = if (v == "v1") NA_integer_ else sum(e < ref_v1),
        p_vs_qrf = stats::wilcox.test(e, ref_qrf, paired = TRUE)$p.value,
        better_than_qrf = sum(e < ref_qrf),
        n = length(e))
}))
# Fold-level scores of each encoder (aggregates over a fold's held-out
# profiles), so a comparison with another method can be paired by fold.
by_fold <- do.call(rbind, lapply(names(RUNS), function(v) {
  f <- readRDS(RUNS[[v]])$cv_fold_table
  f <- f[grepl("^P4", f$method), c("fold", "rmse", "nse", "crps")]
  cbind(encoder = v, f[order(f$fold), ], row.names = NULL)
}))
qrf <- readRDS(RUNS[["v1"]])$cv_aggregate
qrf <- qrf[grepl("^P5", qrf$method), c("rmse_mean", "nse_mean")]
print(tab, row.names = FALSE, digits = 3); print(qrf)

saveRDS(list(provenance = edaphos_provenance(), table = tab,
             qrf_raw_covariates = qrf, encoders = names(RUNS), by_fold = by_fold,
             built_by = "data-raw/p4_encoder_variants.R"),
        "inst/extdata/p4_encoder_variants.rds", version = 3, compress = "xz")
message("wrote inst/extdata/p4_encoder_variants.rds")
