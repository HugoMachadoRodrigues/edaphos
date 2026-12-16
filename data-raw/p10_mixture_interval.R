#!/usr/bin/env Rscript
# ---------------------------------------------------------------------------
# data-raw/p10_mixture_interval.R
#
# How much of P10's under-coverage is the interval procedure itself?
#
# The graph attention network's predictive distribution is a mixture: eight
# seed-distinct networks, each with residual noise of scale sigma around its
# own prediction,
#
#     F(y) = (1/8) sum_m Phi((y - mu_m) / sigma).
#
# The benchmark (Table 13) does not score that mixture. It adds ONE draw of
# noise to each member, centres the eight draws, and reads the 5% and 95%
# quantiles off those eight values. With so few values the empirical quantiles
# sit inside the distribution's own, so the interval is too narrow whatever
# sigma is. A synthetic control isolates the procedure: eight members at
# mu = 0, sigma = 1, and a target drawn from N(0, 1).
#
# This script scores the same member means and the same sigma three ways, on
# the same buffered folds and the same held-out profiles:
#   implemented   the published interval (one draw per member);
#   d draws       d draws per member (8d values), centred as published;
#   mixture       the exact quantiles of F, and its exact CRPS.
# It reads the record cache written by data-raw/benchmark_wosis_6pillar.R
# (member means, sigma, held-out targets) and ships aggregates only.
#
# Output: inst/extdata/p10_mixture_interval.rds
# ---------------------------------------------------------------------------

suppressMessages(pkgload::load_all(".", quiet = TRUE))
source("data-raw/records.R")  # record-level inputs, not shipped
set.seed(20261215L)

B <- read_records("benchmark_wosis_6pillar")
banks <- Filter(function(el) !is.null(el$p10_member_means), B$posterior_bank)
stopifnot(length(banks) == 5L)

# --- the published procedure, with d draws per member -----------------------
# As .bench_inject_aleatoric(): Gaussian noise, centred per profile and
# rescaled so centring does not shrink its variance.
draws_interval <- function(mu, sigma, d) {
  M <- nrow(mu); n <- ncol(mu); N <- M * d
  S <- mu[rep(seq_len(M), each = d), , drop = FALSE]
  noise <- matrix(stats::rnorm(N * n, 0, sigma), N, n)
  noise <- sweep(noise, 2L, colMeans(noise), "-") * sqrt(N / (N - 1))
  S + noise
}

# --- the exact mixture -------------------------------------------------------
mix_quantile <- function(m, sigma, p) {
  f <- function(q) mean(stats::pnorm((q - m) / sigma)) - p
  stats::uniroot(f, range(m) + c(-8, 8) * sigma, tol = 1e-10)$root
}
# CRPS of an equal-weight Gaussian mixture (Grimit et al. 2006):
#   sum_i w_i A(y - mu_i, s^2) - 1/2 sum_ij w_i w_j A(mu_i - mu_j, 2 s^2),
#   A(m, v) = 2 sqrt(v) phi(m / sqrt(v)) + m (2 Phi(m / sqrt(v)) - 1).
A <- function(m, v) {
  s <- sqrt(v)
  2 * s * stats::dnorm(m / s) + m * (2 * stats::pnorm(m / s) - 1)
}
mix_crps <- function(m, sigma, y) {
  w <- 1 / length(m)
  sum(w * A(y - m, sigma^2)) -
    0.5 * sum(w * w * A(outer(m, m, "-"), 2 * sigma^2))
}

score_samples <- function(S, y) {
  cal <- uncertainty_calibrate(
    edaphos_posterior(samples = S, method = "ensemble", query_type = "map"),
    truth = y)
  lo <- apply(S, 2L, stats::quantile, probs = 0.05)
  hi <- apply(S, 2L, stats::quantile, probs = 0.95)
  list(cover = y >= lo & y <= hi, width = hi - lo, crps = cal$crps_per)
}

D_GRID <- c(1L, 2L, 5L, 10L, 25L, 100L, 1000L)
N_REP  <- c(`1` = 50L, `2` = 25L, `5` = 10L, `10` = 5L, `25` = 2L,
            `100` = 1L, `1000` = 1L)

rows <- list()
for (fd in seq_along(banks)) {
  el <- banks[[fd]]
  mu <- el$p10_member_means; sigma <- el$p10_sigma_resid; y <- el$truth
  stopifnot(ncol(mu) == length(y), is.finite(sigma), sigma > 0)
  message(sprintf("fold %d: %d profiles, %d members, sigma %.3f",
                  fd, length(y), nrow(mu), sigma))

  # implemented: the interval the benchmark scored
  iv <- el$p10_interval90
  rows[[length(rows) + 1L]] <- data.frame(
    fold = fd, n = length(y), sigma = sigma, scheme = "implemented",
    draws_per_member = 1L, n_values = nrow(mu), n_rep = 1L,
    picp90 = mean(y >= iv[, "lo"] & y <= iv[, "hi"]),
    mpiw90 = mean(iv[, "hi"] - iv[, "lo"]), crps = NA_real_,
    stringsAsFactors = FALSE)

  for (d in D_GRID) {
    r <- N_REP[[as.character(d)]]
    sc <- lapply(seq_len(r), function(i) score_samples(draws_interval(mu, sigma, d), y))
    rows[[length(rows) + 1L]] <- data.frame(
      fold = fd, n = length(y), sigma = sigma, scheme = "draws",
      draws_per_member = d, n_values = nrow(mu) * d, n_rep = r,
      picp90 = mean(vapply(sc, function(z) mean(z$cover), 0)),
      mpiw90 = mean(vapply(sc, function(z) mean(z$width), 0)),
      crps   = mean(vapply(sc, function(z) mean(z$crps), 0)),
      stringsAsFactors = FALSE)
  }

  lo <- vapply(seq_along(y), function(j) mix_quantile(mu[, j], sigma, 0.05), 0)
  hi <- vapply(seq_along(y), function(j) mix_quantile(mu[, j], sigma, 0.95), 0)
  cr <- vapply(seq_along(y), function(j) mix_crps(mu[, j], sigma, y[j]), 0)
  rows[[length(rows) + 1L]] <- data.frame(
    fold = fd, n = length(y), sigma = sigma, scheme = "mixture",
    draws_per_member = NA_integer_, n_values = NA_integer_, n_rep = 1L,
    picp90 = mean(y >= lo & y <= hi), mpiw90 = mean(hi - lo),
    crps = mean(cr), stringsAsFactors = FALSE)
}
by_fold <- do.call(rbind, rows)

# Fold means (as Table 13) and the per-profile rate pooled over folds.
key <- paste(by_fold$scheme, by_fold$draws_per_member)
summary <- do.call(rbind, lapply(unique(key), function(k) {
  b <- by_fold[key == k, ]
  data.frame(scheme = b$scheme[1], draws_per_member = b$draws_per_member[1],
             n_values = b$n_values[1],
             picp90_fold_mean = mean(b$picp90),
             picp90_pooled = sum(b$picp90 * b$n) / sum(b$n),
             mpiw90_fold_mean = mean(b$mpiw90),
             crps_fold_mean = mean(b$crps),
             stringsAsFactors = FALSE)
}))
print(summary, row.names = FALSE, digits = 4)

# --- synthetic control: the procedure alone ----------------------------------
# Eight members at mu = 0, sigma = 1, a target from N(0, 1): a correctly
# specified model, so every shortfall from 0.90 is the procedure's.
N_SYN <- 100000L
syn <- vapply(D_GRID, function(d) {
  N <- 8L * d
  hit <- 0
  done <- 0L
  while (done < N_SYN) {
    b <- min(20000L, N_SYN - done)
    Z <- matrix(stats::rnorm(N * b), N, b)
    Z <- sweep(Z, 2L, colMeans(Z), "-") * sqrt(N / (N - 1))
    lo <- apply(Z, 2L, stats::quantile, probs = 0.05)
    hi <- apply(Z, 2L, stats::quantile, probs = 0.95)
    yy <- stats::rnorm(b)
    hit <- hit + sum(yy >= lo & yy <= hi)
    done <- done + b
  }
  hit / N_SYN
}, numeric(1))
synthetic <- data.frame(draws_per_member = D_GRID, n_values = 8L * D_GRID,
                        picp90 = syn, n_rep = N_SYN)
print(synthetic, row.names = FALSE, digits = 4)

saveRDS(list(provenance = edaphos_provenance(script = "data-raw/p10_mixture_interval.R"),
             summary = summary, by_fold = by_fold, synthetic = synthetic,
             members = nrow(banks[[1]]$p10_member_means),
             note = paste("Aggregates over the five buffered folds of the",
                          "six-method benchmark; per-profile values are not",
                          "shipped."),
             built_by = "data-raw/p10_mixture_interval.R"),
        "inst/extdata/p10_mixture_interval.rds", version = 3, compress = "xz")
message("wrote inst/extdata/p10_mixture_interval.rds")
