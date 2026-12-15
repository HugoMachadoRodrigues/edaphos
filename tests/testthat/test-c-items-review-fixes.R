## Regression tests for the review items whose fixes changed shipped
## bundles (each bundle was re-run afterwards).

test_that("quantum_krr_posterior is centred on predict(), not on zero", {
  set.seed(1)
  X <- quantum_scale(matrix(runif(40 * 2), 40, 2))
  y <- 25 + 3 * X[, 1] + rnorm(40, sd = 0.5)
  fit  <- quantum_krr_fit(X[1:30, ], y[1:30], reps = 1L, lambda = 0.1)
  post <- quantum_krr_posterior(fit, X[31:40, ], n_samples = 50L)
  expect_equal(as.numeric(post$mean), as.numeric(predict(fit, X[31:40, ])),
               tolerance = 1e-8)
  expect_gt(min(post$mean), 20)
})

test_that(
    paste0("qf_krr_benchmark ignores rows outside train_ix / test_ix and",
           " centres the RBF ridge"), {
  set.seed(2)
  n <- 40L
  emb <- matrix(rnorm(n * 6L), n, 6L); colnames(emb) <- paste0("e", 1:6)
  cov <- matrix(rnorm(n * 4L), n, 4L); colnames(cov) <- paste0("c", 1:4)
  y <- 10 + emb[, 1] + rnorm(n, sd = 0.2)
  tr <- 1:25; te <- 26:35            # rows 36:40 are in neither set
  run <- function(E, C, Y) suppressWarnings(
    qf_krr_benchmark(E, C, Y, train_ix = tr, test_ix = te, n_pcs = 3L,
                     reps = 1L, lambda = 0.1))
  set.seed(9); a <- run(emb, cov, y)
  emb2 <- emb; emb2[36:40, ] <- emb2[36:40, ] * 50
  cov2 <- cov; cov2[36:40, ] <- cov2[36:40, ] * 50
  set.seed(9); b <- run(emb2, cov2, y)
  keep <- a$method != "ranger (raw covariates)"
  expect_identical(a$rmse[keep], b$rmse[keep])
  # With an intercept, shifting y shifts every prediction by the same amount.
  set.seed(9); d <- run(emb, cov, y + 1000)
  rb <- a$method == "RBF-KRR on foundation PCs"
  expect_equal(d$rmse[rb], a$rmse[rb], tolerance = 1e-6)
})

test_that("benchmark_fit_p6_quantum encodes each test row independently of the others", {
  data(br_cerrado, package = "edaphos", envir = environment())
  set.seed(3)
  sub <- br_cerrado[sample(nrow(br_cerrado), 60L), ]
  names(sub)[names(sub) == "x"] <- "lon"
  names(sub)[names(sub) == "y"] <- "lat"
  covs <- c("elev", "slope", "twi", "map_mm")
  train <- sub[1:40, ]
  p_small <- benchmark_fit_p6_quantum(train, sub[41:45, ], covs, n_pcs = 2L,
                                      reps = 1L, n_boot = 2L, seed = 1L,
                                      calibrate = FALSE)
  p_big   <- benchmark_fit_p6_quantum(train, sub[41:60, ], covs, n_pcs = 2L,
                                      reps = 1L, n_boot = 2L, seed = 1L,
                                      calibrate = FALSE)
  # Equal, not identical: with a different number of test rows the BLAS can
  # round the kernel products differently in the last bits.
  expect_equal(p_small$samples, p_big$samples[, 1:5, drop = FALSE],
               tolerance = 1e-12)
})

test_that(
    paste0("gain_row_norm is a per-cell H x W map that al_query_temporal",
           " ranks directly"), {
  set.seed(4)
  fc <- array(rnorm(12 * 5 * 6, 10), c(12L, 5L, 6L))
  ku <- temporal_kalman_update(fc, obs_value = c(11, 9), obs_row = c(2L, 4L),
                               obs_col = c(2L, 5L), obs_sd = 0.3, seed = 1L)
  expect_identical(dim(ku$gain_row_norm), c(5L, 6L))
  expect_length(ku$gain_obs_norm, 2L)
  q <- al_query_temporal(ku, n_select = 3L, combine = "gain")
  expect_identical(nrow(q), 3L)
  # With localization the update is concentrated around the observed
  # cells, so their gain row norms sit above the grid median.
  kl <- temporal_kalman_update(fc, obs_value = c(11, 9), obs_row = c(2L, 4L),
                               obs_col = c(2L, 5L), obs_sd = 0.3, seed = 1L,
                               localization_radius = 1)
  g <- kl$gain_row_norm
  expect_true(all(g[cbind(c(2L, 4L), c(2L, 5L))] > stats::median(g)))
})

test_that(
    "piml_prior_literature puts sigma_scale in the units of the fit's family", {
  expect_identical(piml_prior_literature()$sigma_scale, 2 / sqrt(25 * 3))
  expect_identical(piml_prior_literature(family = "gaussian")$sigma_scale, 2)
  expect_identical(piml_prior_literature(family = "gamma")$sigma_scale,
               2 / sqrt(75))
  expect_equal(piml_prior_literature(sigma_scale = 0.5)$sigma_scale, 0.5)
  depths <- c(5, 15, 30, 60, 100); values <- c(25, 18, 12, 8, 6.5)
  expect_warning(piml_profile_fit_bayesian(
    depths, values, family = "gaussian",
    prior = piml_prior_literature(), seed = 1), "built for family")
})

test_that(
    "benchmark_fit_p10_gat passes its buffer to the inner residual-scale CV", {
  .skip_if_no_torch()   # skips on CRAN; see helper-torch.R
  seen <- NULL
  here <- environment()  # the mock below updates this test's variables
  local_mocked_bindings(.p10_inner_sigma = function(..., buffer_km) {
    here$seen <- buffer_km
    1
  })
  data(br_cerrado, package = "edaphos", envir = environment())
  set.seed(5)
  sub <- br_cerrado[sample(nrow(br_cerrado), 40L), ]
  names(sub)[names(sub) == "x"] <- "lon"
  names(sub)[names(sub) == "y"] <- "lat"
  covs <- c("elev", "twi")
  p <- benchmark_fit_p10_gat(sub[1:30, ], sub[31:40, ], covs, k = 4L,
                             hidden = 4L, n_heads = 1L, n_layers = 1L,
                             epochs = 1L, n_ensemble = 1L, buffer_km = 0)
  expect_identical(seen, 0)
  expect_identical(p$metadata$buffer_km, 0)
  benchmark_fit_p10_gat(sub[1:30, ], sub[31:40, ], covs, k = 4L,
                        hidden = 4L, n_heads = 1L, n_layers = 1L,
                        epochs = 1L, n_ensemble = 1L)
  expect_identical(seen, 68)
})
