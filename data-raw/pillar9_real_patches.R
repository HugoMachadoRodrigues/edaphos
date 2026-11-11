#!/usr/bin/env Rscript
# ---------------------------------------------------------------------------
# data-raw/pillar9_real_patches.R
#
# Pillar 9 on real data: can a conditional diffusion model generate a soil
# map patch, at a place it was not trained on, better than geostatistical
# simulation does?
#
# PRE-DECLARED, before the first run.
#
# Field. log of SoilGrids topsoil organic carbon over the Cerrado stack used
#   to pretrain the Pillar 4 encoder (tools/pretrain/cerrado_stack.tif,
#   0.01 deg, 31 layers; not shipped). SoilGrids is itself a predicted map,
#   smoother than the soil; the experiment asks whether a generator
#   reproduces such a map's local structure, not the soil's.
#
# Patches. Non-overlapping 16 x 16 cells (about 16 km), any NA dropped.
#   Conditioning: the patch means of annual precipitation, mean annual
#   temperature, elevation, slope, clay and sand, standardised on the
#   training patches.
#
# Evaluation. Five spatially blocked folds on patch centres
#   (spatial_block_folds(k = 5, buffer_km = 68)). In each fold every method
#   draws K = 30 patches for each of up to 100 held-out patches, given only
#   that patch's conditioning.
#
# Methods.
#   ddpm    dm_fit(backend = "torch") with the conditioning, trained on the
#           fold's training patches.
#   grf     geostatistical simulation: the patch mean from a linear
#           regression on the conditioning, plus its residual spread, plus
#           a zero-mean Gaussian field with an exponential covariance whose
#           sill and range are fitted to the training patches' pooled
#           within-patch semivariogram.
#   analog  real training patches: each draw is one of the 30 training
#           patches nearest in conditioning space.
#
# Scores, per held-out patch (lower is better).
#   energy  the energy score of the draws' summary vector -- patch mean,
#           within-patch sd, lag-one spatial autocorrelation, each scaled
#           by its training-set sd -- against the held-out patch's. Proper
#           for the joint distribution of the three.
#   crps    the CRPS of the patch mean.
#   Reported: means over held-out patches; paired Wilcoxon tests of ddpm
#   against grf and against analog on the energy score.
#
# Decision rule. The diffusion model earns its place in this comparison if
#   it beats grf on the energy score at p < 0.05. If it does not, the
#   result is reported as it is.
#
# Output: inst/extdata/pillar9_real_patches.rds (aggregates only)
# ---------------------------------------------------------------------------

suppressMessages(pkgload::load_all(".", quiet = TRUE))
suppressMessages(library(terra))
set.seed(20261111L)

STACK <- "tools/pretrain/cerrado_stack.tif"
P <- 16L; K <- 30L; N_TEST <- 100L
DDPM <- list(T = 100L, epochs = 4000L, hidden = 32L, lr = 1e-3,
             batch_size = 64L)

r <- rast(STACK)
v <- as.matrix(values(r))
nr <- nrow(r); nc <- ncol(r)
grid_of <- function(x) matrix(x, nr, nc, byrow = TRUE)
soc   <- grid_of(log(v[, "soilgrids_soc"]))
covs  <- list(
  prec  = grid_of(rowSums(v[, grep("^wc_prec_", colnames(v))])),
  tavg  = grid_of(rowMeans(v[, grep("^wc_tavg_", colnames(v))])),
  elev  = grid_of(v[, "elev"]),
  slope = grid_of(v[, "slope"]),
  clay  = grid_of(v[, "soilgrids_clay"]),
  sand  = grid_of(v[, "soilgrids_sand"]))
xy <- xyFromCell(r, 1:ncell(r))
lon <- grid_of(xy[, 1]); lat <- grid_of(xy[, 2])

# -- patches -----------------------------------------------------------------
starts_r <- seq(1L, nr - P + 1L, by = P); starts_c <- seq(1L, nc - P + 1L, by = P)
pg <- expand.grid(i = starts_r, j = starts_c)
patch <- function(m, i, j) m[i:(i + P - 1L), j:(j + P - 1L)]
keep <- logical(nrow(pg)); arr <- array(NA_real_, c(nrow(pg), P, P))
C <- matrix(NA_real_, nrow(pg), length(covs), dimnames = list(NULL, names(covs)))
cen <- matrix(NA_real_, nrow(pg), 2)
for (k in seq_len(nrow(pg))) {
  p <- patch(soc, pg$i[k], pg$j[k])
  cv <- vapply(covs, function(m) mean(patch(m, pg$i[k], pg$j[k])), 0)
  if (anyNA(p) || anyNA(cv) || any(!is.finite(p))) next
  keep[k] <- TRUE; arr[k, , ] <- p; C[k, ] <- cv
  cen[k, ] <- c(mean(patch(lon, pg$i[k], pg$j[k])), mean(patch(lat, pg$i[k], pg$j[k])))
}
arr <- arr[keep, , , drop = FALSE]; C <- C[keep, , drop = FALSE]; cen <- cen[keep, ]
message(sprintf("%d complete %dx%d patches of %d", nrow(C), P, P, nrow(pg)))

lag1 <- function(p) {
  h <- stats::cor(as.vector(p[, -P]), as.vector(p[, -1]))
  v <- stats::cor(as.vector(p[-P, ]), as.vector(p[-1, ])); (h + v) / 2
}
stats3 <- function(a) t(apply(a, 1, function(p) c(mean(p), stats::sd(as.vector(p)), lag1(p))))

energy_score <- function(X, y) {          # X: draws x d, y: d
  n <- nrow(X)
  e1 <- mean(sqrt(rowSums(sweep(X, 2, y)^2)))
  D <- as.matrix(stats::dist(X))
  e1 - sum(D) / (2 * n^2)
}
crps_s <- function(x, y) mean(abs(x - y)) - mean(abs(outer(x, x, "-"))) / 2

# -- GRF fitted on training patches ------------------------------------------
fit_grf <- function(A, Cz) {
  m <- apply(A, 1, mean)
  fit <- stats::lm(m ~ ., data = data.frame(m = m, Cz))
  # pooled within-patch semivariogram, lags 1..8 along rows and columns
  lags <- 1:8
  gam <- vapply(lags, function(h) {
    d1 <- A[, , -(1:h), drop = FALSE] - A[, , 1:(P - h), drop = FALSE]
    d2 <- A[, -(1:h), , drop = FALSE] - A[, 1:(P - h), , drop = FALSE]
    0.5 * mean(c(d1^2, d2^2))
  }, 0)
  nl <- stats::nls(gam ~ s * (1 - exp(-lags / a)),
                   start = list(s = max(gam), a = 3),
                   lower = c(1e-8, 0.1), upper = c(10 * max(gam) + 1, 500),
                   algorithm = "port")
  cf <- stats::coef(nl)
  g <- expand.grid(r = 1:P, c = 1:P)
  D <- as.matrix(stats::dist(g))
  L <- t(chol(cf[["s"]] * exp(-D / cf[["a"]]) + diag(1e-8, P * P)))
  list(lm = fit, sigma = summary(fit)$sigma, L = L, sill = cf[["s"]],
       range_cells = cf[["a"]])
}
draw_grf <- function(g, cz, n) {
  mu <- stats::predict(g$lm, newdata = as.data.frame(t(cz)))
  out <- array(NA_real_, c(n, P, P))
  for (s in 1:n) out[s, , ] <- mu + stats::rnorm(1, 0, g$sigma) +
      matrix(g$L %*% stats::rnorm(P * P), P, P)
  out
}

# -- folds ---------------------------------------------------------------------
SF <- spatial_block_folds(cen, k = 5L, buffer_km = 68, seed = 20261111L)
rows <- list(); fold_info <- list()
for (fd in seq_along(SF$test)) {
  tr <- SF$train[[fd]]; te <- SF$test[[fd]]
  if (length(te) > N_TEST) te <- sort(sample(te, N_TEST))
  mu_c <- colMeans(C[tr, ]); sd_c <- apply(C[tr, ], 2, stats::sd)
  Cz <- sweep(sweep(C, 2, mu_c), 2, sd_c, "/")
  S_tr <- stats3(arr[tr, , , drop = FALSE])
  s_scale <- apply(S_tr, 2, stats::sd)
  message(sprintf("fold %d: %d training / %d scored patches", fd, length(tr), length(te)))

  t0 <- Sys.time()
  dm <- dm_fit(arr[tr, , , drop = FALSE], conditioning = Cz[tr, , drop = FALSE],
               T = DDPM$T, epochs = DDPM$epochs, hidden = DDPM$hidden,
               lr = DDPM$lr, seed = fd, backend = "torch", device = "cpu",
               batch_size = DDPM$batch_size)
  t_fit <- as.numeric(difftime(Sys.time(), t0, units = "secs"))
  cond_rep <- Cz[rep(te, each = K), , drop = FALSE]
  gen <- dm_sample(dm, n_samples = nrow(cond_rep), conditioning = cond_rep,
                   seed = 100L + fd)
  g <- fit_grf(arr[tr, , , drop = FALSE], Cz[tr, , drop = FALSE])

  for (q in seq_along(te)) {
    y_arr <- arr[te[q], , , drop = FALSE]
    y_s <- stats3(y_arr)[1, ] / s_scale
    draws <- list(
      ddpm   = gen[((q - 1) * K + 1):(q * K), , , drop = FALSE],
      grf    = draw_grf(g, Cz[te[q], ], K),
      analog = {
        d <- sqrt(colSums((t(Cz[tr, ]) - Cz[te[q], ])^2))
        nn <- tr[order(d)[1:30]]
        arr[sample(nn, K, replace = TRUE), , , drop = FALSE]
      })
    for (m in names(draws)) {
      X <- stats3(draws[[m]]); X <- sweep(X, 2, s_scale, "/")
      X[!is.finite(X)] <- 0
      rows[[length(rows) + 1L]] <- data.frame(
        fold = fd, patch = te[q], method = m,
        energy = energy_score(X, y_s),
        crps_mean = crps_s(apply(draws[[m]], 1, mean), mean(y_arr)),
        sd_ratio = mean(X[, 2]) / y_s[2],
        lag1_draws = mean(X[, 3] * s_scale[3]), lag1_truth = y_s[3] * s_scale[3])
    }
  }
  fold_info[[fd]] <- data.frame(fold = fd, n_train = length(tr), n_scored = length(te),
                                ddpm_fit_sec = t_fit,
                                ddpm_final_loss = utils::tail(dm$history, 1),
                                grf_range_cells = g$range_cells, grf_sill = g$sill)
}
R <- do.call(rbind, rows); FI <- do.call(rbind, fold_info)

tab <- do.call(rbind, lapply(split(R, R$method), function(d) data.frame(
  method = d$method[1], n = nrow(d), energy = mean(d$energy),
  crps_mean = mean(d$crps_mean), sd_ratio = stats::median(d$sd_ratio),
  lag1_draws = mean(d$lag1_draws), lag1_truth = mean(d$lag1_truth))))
W <- stats::reshape(R[, c("fold", "patch", "method", "energy")],
                    idvar = c("fold", "patch"), timevar = "method", direction = "wide")
test_vs <- function(other) {
  d <- W$energy.ddpm - W[[paste0("energy.", other)]]
  data.frame(comparison = paste("ddpm vs", other), mean_diff = mean(d),
             ddpm_wins = sum(d < 0), n = length(d),
             p = stats::wilcox.test(W$energy.ddpm, W[[paste0("energy.", other)]],
                                    paired = TRUE)$p.value)
}
tests <- rbind(test_vs("grf"), test_vs("analog"))
verdict <- if (tests$p[1] < 0.05 && tests$mean_diff[1] < 0)
  "ddpm beats geostatistical simulation on the energy score" else
  "ddpm does not beat geostatistical simulation on the energy score"

print(tab, row.names = FALSE, digits = 3); print(tests, row.names = FALSE, digits = 3)
print(FI, row.names = FALSE, digits = 3); cat("verdict:", verdict, "\n")

saveRDS(list(
  provenance = edaphos_provenance(),
  field = "log SoilGrids topsoil SOC, Cerrado stack (0.01 deg)",
  patch_cells = P, draws_per_patch = K, n_patches = nrow(C),
  conditioning = names(covs), ddpm = DDPM, buffer_km = SF$buffer_km,
  table = tab, tests = tests, folds = FI, verdict = verdict,
  built_by = "data-raw/pillar9_real_patches.R"),
  "inst/extdata/pillar9_real_patches.rds", version = 3, compress = "xz")
message("wrote inst/extdata/pillar9_real_patches.rds")
