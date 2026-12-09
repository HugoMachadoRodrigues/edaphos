## data-raw/pillar10_gat_tuning.R
##
## Nested cross-validation comparing the Pillar 10 GAT against a quantile
## regression forest on the WoSIS Cerrado benchmark.
##
## PROTOCOL.  The outer loop is the same 5 spatially blocked folds the main
## benchmark uses, WITH the same 68 km buffer (training rows within 68 km of
## any test row are dropped), read from the P4/P5/P7 bundle exactly as
## benchmark_wosis_6pillar.R reads it, so this comparison and Table 14 score
## the same split.  Its test folds are never seen during tuning.  Inside
## each outer training set an inner blocked split, buffered the same way,
## selects hyperparameters; the
## chosen configuration is then refitted on the full outer training set and
## scored once on the untouched outer test fold.  Both methods get a tuning
## budget, because giving one method a grid search and the other its defaults
## measures the budget, not the method.
##
## This exists because the GAT's headline number has to survive the question
## "did you tune on the test set?".  Tuning on the blocked folds and reporting
## those folds is exactly the leak this package spent a release removing.
##
##   Rscript data-raw/pillar10_gat_tuning.R
##   -> inst/extdata/pillar10_gat_tuning.rds

suppressMessages(devtools::load_all(".", quiet = TRUE))
source("data-raw/records.R")  # record-level inputs, not shipped
suppressMessages({ library(dplyr); library(ranger) })

OUT_PATH <- file.path("inst", "extdata", "pillar10_gat_tuning.rds")
# Members per GAT ensemble.  QRF gets 500-1000 trees; 10 GAT members is still
# a far smaller ensemble, and the residual asymmetry favours QRF -- recorded
# rather than quietly equalised in the GAT's favour.
N_ENSEMBLE <- 10L
N_WORKERS  <- as.integer(Sys.getenv("EDAPHOS_WORKERS", "4"))
set.seed(20260726L)

# Scores of finished configurations (gitignored). The key includes the model
# code, so a change to it never reuses an old score.
CACHE_DIR <- file.path("data-raw", "build", "gat_tuning")
dir.create(CACHE_DIR, recursive = TRUE, showWarnings = FALSE)
# The script itself is part of the key: a change of protocol must not reuse
# scores computed under the old one.
CODE_KEY <- digest::digest(lapply(c(Sys.glob("R/pillar10*.R"), Sys.glob("R/spatial_folds.R"),
                                    "data-raw/pillar10_gat_tuning.R",
                                    "data-raw/build/benchmark_wosis_p4_p5_p7.rds",
                                    Sys.glob("data-raw/build/records/*6pillar.rds"),
                                    Sys.glob("data-raw/build/records/causal_cerrado_real.rds")),
                                  digest::digest, file = TRUE))

# ---------------------------------------------------------------------------
# Data + outer folds (identical to the 6-pillar benchmark)
# ---------------------------------------------------------------------------
bench <- read_records("benchmark_wosis_6pillar")  # needs $folds, removed from the shipped bundle
prof  <- readRDS(records_path("causal_cerrado_real"))$profiles |>
  filter(!is.na(soc_topsoil_gkg), !is.na(lon), !is.na(lat)) |>
  mutate(soc = log1p(soc_topsoil_gkg), map = wc_bio_12, mat = wc_bio_01 / 10,
         trees = wc_landcover_trees, cropland = wc_landcover_cropland,
         grass = wc_landcover_grassland, clay = soilgrids_clay,
         sand = soilgrids_sand, bd = soilgrids_bdod)
cov_cols <- bench$cov_cols
prof <- prof[stats::complete.cases(prof[, cov_cols]), ]
outer_folds <- bench$folds
stopifnot(length(outer_folds) == nrow(prof))
# The buffered split itself (training indices with the 68 km buffer removed).
SF <- readRDS(file.path("data-raw", "build", "benchmark_wosis_p4_p5_p7.rds"))$spatial_folds
stopifnot(!is.null(SF), SF$buffer_km == 68,
          identical(as.integer(unname(outer_folds)), as.integer(SF$fold)))
BUFFER_KM <- SF$buffer_km
message(sprintf("n = %d, outer folds = %s", nrow(prof),
                paste(table(outer_folds), collapse = "/")))

# inner folds: spatial blocks inside each outer training set, built by the
# same helper and with the same buffer as the outer split, so the tuning sees
# the same kind of shift the outer evaluation will apply. Indices returned
# are rows of `prof`.
inner_blocks <- function(idx, n_inner = 3L, seed = 1L) {
  isf <- spatial_block_folds(prof[idx, c("lon", "lat")], k = n_inner,
                             buffer_km = BUFFER_KM, seed = seed)
  list(train = lapply(isf$train, function(j) idx[j]),
       test  = lapply(isf$test,  function(j) idx[j]))
}

nse <- function(truth, pred, null_pred)
  1 - sum((truth - pred)^2) / sum((truth - null_pred)^2)

# ---------------------------------------------------------------------------
# Search spaces
# ---------------------------------------------------------------------------
gat_grid <- expand.grid(
  k             = c(8L, 15L, 25L),
  hidden        = c(4L, 8L, 16L),
  n_heads       = c(1L, 2L, 4L),
  n_layers      = c(1L, 2L),
  lr            = c(0.01, 0.03),
  weight_decay  = c(1e-4, 1e-2, 0.1),
  edges         = c("feature", "spatial", "hybrid"),
  stringsAsFactors = FALSE
)
# keep the run tractable: a random subsample of the full factorial
set.seed(11L)
gat_grid <- gat_grid[sample(nrow(gat_grid), min(30L, nrow(gat_grid))), ]

qrf_grid <- expand.grid(
  num.trees      = c(500L, 1000L),
  mtry           = c(2L, 3L, 5L, 7L),
  min.node.size  = c(5L, 10L, 20L),
  stringsAsFactors = FALSE
)
message(sprintf("grids: GAT %d configs, QRF %d configs",
                nrow(gat_grid), nrow(qrf_grid)))

fit_gat <- function(train_df, test_df, cfg, seed = 1L) {
  all_df <- rbind(train_df[, c("lon", "lat", cov_cols)],
                   test_df[,  c("lon", "lat", cov_cols)])
  y <- c(train_df$soc, rep(NA_real_, nrow(test_df)))
  mask <- c(rep(TRUE, nrow(train_df)), rep(FALSE, nrow(test_df)))
  g <- gnn_build_graph(all_df, k = cfg$k, feature_cols = cov_cols,
                        edges = cfg$edges)
  # Seed ensemble, so the comparison is ensemble-vs-ensemble.  A single GAT
  # against a 500-tree forest measures the ensembling as much as the method.
  f <- gnn_fit_ensemble(g, y, train_mask = mask, n_ensemble = N_ENSEMBLE,
                         hidden = cfg$hidden, n_heads = cfg$n_heads,
                         n_layers = cfg$n_layers, epochs = 250L,
                         lr = cfg$lr, weight_decay = cfg$weight_decay,
                         seed = seed)
  stats::predict(f)[!mask]
}

fit_qrf <- function(train_df, test_df, cfg, seed = 1L) {
  fml <- stats::as.formula(paste("soc ~", paste(cov_cols, collapse = " + ")))
  m <- ranger::ranger(fml, data = train_df, num.trees = cfg$num.trees,
                       mtry = cfg$mtry, min.node.size = cfg$min.node.size,
                       quantreg = TRUE, seed = seed)
  stats::predict(m, data = test_df)$predictions
}

# ---------------------------------------------------------------------------
# Nested CV
# ---------------------------------------------------------------------------
rows <- list(); chosen <- list()
pred_gat <- pred_qrf <- null_v <- rep(NA_real_, nrow(prof))

for (of in sort(unique(outer_folds))) {
  te_i <- SF$test[[of]]
  tr_i <- SF$train[[of]]   # buffered: rows within 68 km of the test fold dropped
  stopifnot(setequal(te_i, which(outer_folds == of)))
  message(sprintf("\n=== outer fold %d  (train %d / test %d) ===",
                  of, length(tr_i), length(te_i)))
  inner <- inner_blocks(tr_i, seed = of)

  score_grid <- function(grid, fitter, label) {
    # Configurations run in parallel. Every fit sets its own seed, and the
    # refits and the bootstrap below run in this process, so the result
    # does not depend on the number of workers.
    sc <- unlist(parallel::mclapply(seq_len(nrow(grid)), function(g_i) {
      cfg <- grid[g_i, , drop = FALSE]
      # Each finished configuration is kept on disk, so an interrupted run
      # resumes; the key carries everything the score depends on here.
      cf <- file.path(CACHE_DIR, sprintf("%s_fold%d_%s.rds", label, of,
                                         digest::digest(list(cfg, N_ENSEMBLE, CODE_KEY))))
      if (file.exists(cf)) return(readRDS(cf))
      v <- vapply(seq_along(inner$test), function(inf) {
        i_te <- inner$test[[inf]]; i_tr <- inner$train[[inf]]
        p <- tryCatch(fitter(prof[i_tr, ], prof[i_te, ], cfg, seed = of * 10L + inf),
                      error = function(e) rep(NA_real_, length(i_te)))
        nse(prof$soc[i_te], p, rep(mean(prof$soc[i_tr]), length(i_te)))
      }, numeric(1))
      out <- mean(v, na.rm = TRUE)
      if (is.finite(out)) saveRDS(out, cf)
      out
    }, mc.cores = N_WORKERS, mc.preschedule = FALSE))
    best <- which.max(sc)
    message(sprintf("  %s: best inner NSE = %+.4f", label, sc[best]))
    list(cfg = grid[best, , drop = FALSE], inner_nse = sc[best], all = sc)
  }

  g_sel <- score_grid(gat_grid, fit_gat, "GAT")
  q_sel <- score_grid(qrf_grid, fit_qrf, "QRF")

  pred_gat[te_i] <- fit_gat(prof[tr_i, ], prof[te_i, ], g_sel$cfg, seed = of)
  pred_qrf[te_i] <- fit_qrf(prof[tr_i, ], prof[te_i, ], q_sel$cfg, seed = of)
  null_v[te_i]   <- mean(prof$soc[tr_i])

  chosen[[as.character(of)]] <- list(gat = g_sel$cfg, qrf = q_sel$cfg,
                                      gat_inner = g_sel$inner_nse,
                                      qrf_inner = q_sel$inner_nse)
  rows[[length(rows) + 1L]] <- data.frame(
    fold = of, n_test = length(te_i),
    gat_nse = nse(prof$soc[te_i], pred_gat[te_i], null_v[te_i]),
    qrf_nse = nse(prof$soc[te_i], pred_qrf[te_i], null_v[te_i]),
    stringsAsFactors = FALSE)
  message(sprintf("  OUTER fold %d: GAT %+.4f | QRF %+.4f", of,
                  rows[[length(rows)]]$gat_nse, rows[[length(rows)]]$qrf_nse))
}

fold_tbl <- bind_rows(rows)
pooled <- data.frame(
  method = c(sprintf("P10 GAT (tuned, %d-member ensemble)", N_ENSEMBLE),
             "QRF (tuned)"),
  pooled_rmse = c(edaphos_rmse(prof$soc, pred_gat),
                  edaphos_rmse(prof$soc, pred_qrf)),
  pooled_r2   = c(edaphos_r2(prof$soc, pred_gat),
                  edaphos_r2(prof$soc, pred_qrf)),
  nse_vs_training_fold_mean = c(nse(prof$soc, pred_gat, null_v),
                                nse(prof$soc, pred_qrf, null_v)),
  stringsAsFactors = FALSE)

cat("\n=== per outer fold ===\n"); print(fold_tbl, row.names = FALSE)
cat("\n=== pooled (nested CV, no tuning on the evaluated folds) ===\n")
print(pooled, row.names = FALSE)

# paired block bootstrap over the 5 spatial folds
set.seed(99L)
B <- 4000L
d_boot <- replicate(B, {
  s <- sample(sort(unique(outer_folds)), replace = TRUE)
  i <- unlist(lapply(s, function(f) which(outer_folds == f)))
  nse(prof$soc[i], pred_gat[i], null_v[i]) -
    nse(prof$soc[i], pred_qrf[i], null_v[i])
})
ci <- stats::quantile(d_boot, c(0.025, 0.975), na.rm = TRUE)
cat(sprintf("\nGAT - QRF pooled NSE difference: %+.4f  [95%% block-bootstrap CI %+.4f, %+.4f]\n",
            pooled$nse_vs_training_fold_mean[1] - pooled$nse_vs_training_fold_mean[2],
            ci[1], ci[2]))
cat(sprintf("P(GAT beats QRF) = %.3f\n", mean(d_boot > 0, na.rm = TRUE)))

saveRDS(list(
  provenance = edaphos_provenance(),
  protocol = "nested CV: outer = the 5 spatially blocked folds of Table 14 with their 68 km buffer (never tuned on); inner = 3 spatial blocks within each outer training set, built by spatial_block_folds() with the same 68 km buffer",
  buffer_km = BUFFER_KM,
  edges_dedup = "hybrid graphs keep one edge per (src, dst) pair (fixed December 2026)",
  response_scale = "log1p(g/kg)",
  n_profiles = nrow(prof), cov_cols = cov_cols,
  gat_grid = gat_grid, qrf_grid = qrf_grid, gat_n_ensemble = N_ENSEMBLE,
  chosen_per_fold = chosen, fold_table = fold_tbl, pooled = pooled,
  boot_diff_ci = ci, p_gat_beats_qrf = mean(d_boot > 0, na.rm = TRUE),
  date_computed = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
), OUT_PATH, compress = "xz")
message(sprintf("\n=== DONE | %s ===", OUT_PATH))
