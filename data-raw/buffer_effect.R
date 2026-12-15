#!/usr/bin/env Rscript
# ---------------------------------------------------------------------------
# data-raw/buffer_effect.R
#
# What does the 68 km CV buffer cost each method?
#
# The manuscript claims the buffer changes the ranking -- that the graph
# attention network scores half a rank better without it, and that no other
# method moves by more than 0.01 RMSE. Both halves were measured once, by
# hand, and hard-coded into a sentence. Neither could be reproduced from the
# repository, and the GAT number in particular was taken before the Pillar-10
# graph was corrected to great-circle distance, so it described a different
# model from the one the buffered figure describes.
#
# This script runs BOTH conditions in one loop -- the 68 km buffer and no
# buffer -- through the same fitting code, on the same k-means blocks, with
# the same graph, quantile grid, sampler budget, ensemble sizes and seeds.
# Only the training rows within the buffer distance of the test block differ.
# An earlier version compared a fresh unbuffered run against the shipped
# buffered bundle, and the two differed in more than the buffer (P1 without
# the graph, 40 quantiles instead of 99, a different BHS chain and predictive,
# P6 with reps = 2 instead of 1), so its differences could not be attributed
# to the buffer. The one deliberate coupling: P10 tunes its residual scale by
# an inner CV, and that inner CV uses the same buffer as the outer folds,
# because the buffer is part of the validation regime being compared.
#
# Output: inst/extdata/buffer_effect.rds
# ---------------------------------------------------------------------------

suppressMessages(pkgload::load_all(".", quiet = TRUE))
source("data-raw/records.R")  # record-level inputs, not shipped
suppressMessages(library(dplyr))

BUF <- readRDS("inst/extdata/benchmark_wosis_6pillar.rds")
v28 <- readRDS("data-raw/build/benchmark_wosis_p4_p5_p7.rds")
causal_rds <- readRDS(records_path("causal_cerrado_real"))

P <- causal_rds$profiles |>
  filter(!is.na(soc_topsoil_gkg), !is.na(lon), !is.na(lat)) |>
  mutate(soc = soc_topsoil_gkg, map = wc_bio_12, mat = wc_bio_01 / 10,
         trees = wc_landcover_trees, cropland = wc_landcover_cropland,
         grass = wc_landcover_grassland, clay = soilgrids_clay,
         sand = soilgrids_sand, bd = soilgrids_bdod)
cov_cols <- BUF$cov_cols
P <- P[stats::complete.cases(P[, cov_cols]), ]
if (identical(BUF$response_scale, "log1p")) P$soc <- log1p(P$soc)
prof <- P[, c("lon", "lat", "soc", cov_cols)]

SF   <- v28$spatial_folds
fold <- SF$fold
stopifnot(length(fold) == nrow(prof))
K <- length(unique(fold))
message(sprintf("%d profiles, %d blocks; the buffer discards %d training rows",
                nrow(prof), K, sum(SF$n_buffered)))

fml <- stats::as.formula(paste("soc ~", paste(cov_cols, collapse = " + ")))
# as benchmark_wosis_p4_p5_p7.R
QS  <- seq(0.01, 0.99, length.out = 99L)

fit_p5 <- function(train, test) {
  rf <- ranger::ranger(fml, data = train, num.trees = 500L, quantreg = TRUE,
                       seed = 1L, verbose = FALSE)
  edaphos_posterior(samples = t(stats::predict(rf, data = test,
                                type = "quantiles", quantiles = QS)$predictions),
                    method = "loo_cv", query_type = "map",
                    units = BUF$response_units)
}
fit_p7 <- function(train, test) {
  b7 <- bhs_fit(data = train, formula = fml, coords = c("lon", "lat"),
                backend = "rcpp", nmcmc = 300L, burn = 150L, seed = 1L,
                verbose = FALSE)
  pr <- stats::predict(b7, newdata = test,
                       quantiles = seq(0.025, 0.975, length.out = 20L),
                       n_draws = 200L, draws = TRUE)
  edaphos_posterior(samples = attr(pr, "draws"), method = "bayesian",
                    query_type = "map", units = BUF$response_units)
}

rows <- list()
here <- environment()  # add() below appends to `rows` here
for (cond in c("buffered", "unbuffered")) for (fd in seq_len(K)) {
  message(sprintf("  %s, fold %d/%d ...", cond, fd, K))
  test  <- prof[fold == fd, ]
  train <- if (cond == "buffered") prof[SF$train[[fd]],
                                        ] else prof[fold != fd, ]
  bkm   <- if (cond == "buffered") SF$buffer_km else 0
  truth <- test$soc
  train_mean <- mean(train$soc)
  pick <- function(v, keys) {
    for (k in keys) if (k %in% names(v)) return(as.numeric(v[[k]]))
    NA_real_
  }
  add <- function(label, post, secs) {
    if (is.null(post)) return(invisible(NULL))
    cal <- tryCatch(uncertainty_calibrate(post, truth = truth),
                    error = function(e) NULL)
    pt <- colMeans(post$samples)
    here$rows[[length(rows) + 1L]] <- data.frame(
      condition = cond, fold = fd, method = label, n_train = nrow(train),
      rmse = sqrt(mean((pt - truth)^2)),
      nse  = edaphos_nse(truth, pt, null_prediction = train_mean),
      picp90 = if (is.null(cal)) NA_real_ else pick(cal$picp, c("0.90", "0.9")),
      elapsed = unname(secs), stringsAsFactors = FALSE)
  }
  set.seed(1000L + fd)
  t1 <- system.time({
    p1 <- tryCatch(
      benchmark_fit_p1_causal(train, test, cov_cols, dag = causal_rds$dag,
                              n_boot = 300L),
      error = function(e) NULL)
  })["elapsed"]
  add("P1 OLS (DAG-selected covariates)", p1, t1)
  set.seed(2000L + fd)
  t5 <- system.time({
    p5 <- fit_p5(train, test)
  })["elapsed"]
  add("P5 QRF", p5, t5)
  set.seed(3000L + fd)
  t7 <- system.time({
    p7 <- tryCatch(fit_p7(train, test), error = function(e) NULL)
  })["elapsed"]
  add("P7 BHS", p7, t7)
  set.seed(4000L + fd)
  t6 <- system.time({
    p6 <- tryCatch(
      benchmark_fit_p6_quantum(train, test, cov_cols, n_pcs = 6L, reps = 1L,
                               lambda = 0.5, n_boot = 100L),
      error = function(e) NULL)
  })["elapsed"]
  add("P6 Quantum KRR", p6, t6)
  set.seed(5000L + fd)
  t10 <- system.time({
    p10 <- tryCatch(
      benchmark_fit_p10_gat(train, test, cov_cols, k = 8L, hidden = 12L,
                            n_heads = 2L, n_layers = 2L, epochs = 80L,
                            lr = 0.03, n_ensemble = 8L, buffer_km = bkm),
      error = function(e) NULL)
  })["elapsed"]
  add("P10 GAT (trained attention)", p10, t10)
}

# P4 needs the MoCo encoder and the covariate stack; it is scored in the
# P4/P5/P7 harness (data-raw/benchmark_wosis_p4_p5_p7.R) rather than here.
# Reported as absent rather than omitted.
FT  <- do.call(rbind, rows)
stopifnot(nrow(FT) == 2L * 5L * K)                 # every fit succeeded
agg <- FT |>
  group_by(condition, method) |>
  summarise(rmse_mean = mean(rmse), nse_mean = mean(nse),
            picp90_mean = mean(picp90, na.rm = TRUE), .groups = "drop") |>
  as.data.frame()
w <- function(cn, sfx) { x <- agg[agg$condition == cn, -1L]
  names(x)[-1L] <- paste0(names(x)[-1L], sfx); x }
cmp <- merge(w("unbuffered", "_unbuf"), w("buffered", "_buf"), by = "method")
cmp$d_rmse <- cmp$rmse_mean_buf - cmp$rmse_mean_unbuf
cmp <- cmp[order(cmp$rmse_mean_buf), ]
cmp$rank_buf   <- rank(cmp$rmse_mean_buf)
cmp$rank_unbuf <- rank(cmp$rmse_mean_unbuf)

cat("\n=== what the 68 km buffer costs each method (RMSE, log1p g/kg) ===\n")
cat(sprintf("%-34s %9s %9s %8s %6s %6s\n", "method", "unbuffered", "buffered",
            "delta", "rk_un", "rk_bu"))
for (i in seq_len(nrow(cmp)))
  cat(sprintf("%-34s %9.3f %9.3f %+8.3f %6.0f %6.0f\n", cmp$method[i],
              cmp$rmse_mean_unbuf[i], cmp$rmse_mean_buf[i], cmp$d_rmse[i],
              cmp$rank_unbuf[i], cmp$rank_buf[i]))
cat(sprintf("\nlargest movement: %s (%+.3f)\n",
            cmp$method[which.max(abs(cmp$d_rmse))], max(abs(cmp$d_rmse))))
others <- cmp$d_rmse[-which.max(abs(cmp$d_rmse))]
cat(sprintf("every other method moved by at most %.3f\n", max(abs(others))))
cat(
    paste0("\nNOTE: P4 (foundation embeddings) is scored in",
           " benchmark_wosis_p4_p5_p7.R and is\n"))
cat("      not re-run here, so it is absent from this comparison.\n")

saveRDS(list(fold_table = FT, aggregate = agg, comparison = cmp,
             matched = TRUE,
             buffer_km = v28$spatial_folds$buffer_km,
             n_buffered = v28$spatial_folds$n_buffered,
             built_by = "data-raw/buffer_effect.R"),
        "inst/extdata/buffer_effect.rds")
message("\nwrote inst/extdata/buffer_effect.rds")
