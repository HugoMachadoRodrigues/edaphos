# =============================================================================
# Regression tests for four bhs_fit() / predict.edaphos_bhs() defects found in
# review (2026-12):
#   * the railing tolerance was an absolute 1e-3 for any bracket narrower
#     than 1, so an interior optimum in metre-scale units was flagged railed;
#   * predict() dropped rows with a missing covariate from X but not from the
#     coordinates, and recycled the shorter vector;
#   * predict() checked the column match in the wrong direction;
#   * the spBayes branch passed the unfiltered data with filtered coordinates
#     and ignored `thin`.
# =============================================================================

.mk_gp <- function(n = 70L, seed = 3L, phi = 1) {
  set.seed(seed)
  lon <- stats::runif(n, 0, 5); lat <- stats::runif(n, 0, 5)
  x   <- stats::rnorm(n)
  D   <- as.matrix(stats::dist(cbind(lon, lat)))
  R   <- exp(-phi * D); diag(R) <- diag(R) + 1e-8
  w   <- as.numeric(t(chol(R)) %*% stats::rnorm(n))
  data.frame(y = 1 + 2 * x + w + stats::rnorm(n, 0, 0.3), x = x,
             lon = lon, lat = lat)
}

test_that("railing is judged relative to the bracket, not in absolute units", {
  d <- .mk_gp()
  fit <- bhs_fit(d, y ~ x, nmcmc = 40L, burn = 20L, seed = 1L,
                 phi_range = c(0.8, 3))
  expect_false(fit$phi_railed)

  # The same data with coordinates 1000 times larger (km -> m): phi is 1000
  # times smaller, the bracket too, and nothing about railing changes.
  # Before the fix the tolerance was an absolute 1e-3 on a bracket of width
  # 2.2e-3, so the optimum near 1.6e-3 counted as "at the lower end".
  dm <- d; dm$lon <- dm$lon * 1000; dm$lat <- dm$lat * 1000
  expect_no_warning(
    fit_m <- bhs_fit(dm, y ~ x, nmcmc = 40L, burn = 20L, seed = 1L,
                     phi_range = c(8e-4, 3e-3)))
  expect_false(fit_m$phi_railed)
  expect_true(is.na(fit_m$phi_rail_edge))
})

test_that("predict() keeps rows aligned when a covariate or coordinate is NA", {
  d <- .mk_gp()
  fit <- bhs_fit(d[1:60, ], y ~ x, nmcmc = 60L, burn = 30L, seed = 1L,
                 phi_range = c(0.1, 10))
  nd <- d[61:70, ]
  set.seed(1); full <- predict(fit, nd, n_draws = 30L)

  gap <- nd; gap$x[3] <- NA; gap$lon[7] <- NA
  set.seed(1); pg <- predict(fit, gap, n_draws = 30L, draws = TRUE)
  expect_identical(nrow(pg), nrow(nd))
  expect_true(all(is.na(pg$mean[c(3, 7)])))
  expect_true(all(is.finite(pg$mean[-c(3, 7)])))
  expect_identical(dim(attr(pg, "draws")), c(30L, nrow(nd)))
  # The complete rows are predicted as if the incomplete ones were absent:
  # with the same seed, the same draws.
  set.seed(1); sub <- predict(fit, nd[-c(3, 7), ], n_draws = 30L)
  expect_identical(pg$mean[-c(3, 7)], sub$mean)
})

test_that("predict() reports missing training columns by name", {
  set.seed(2)
  d <- .mk_gp()
  d$g <- factor(sample(c("a", "b", "c"), nrow(d), replace = TRUE))
  fit <- bhs_fit(d, y ~ x + g, nmcmc = 40L, burn = 20L, seed = 1L,
                 phi_range = c(0.1, 10))
  nd <- d[1:4, ]; nd$g <- factor(c("a", "a", "b", "b"))   # level "c" absent
  expect_error(predict(fit, nd, n_draws = 10L), "gc")
  expect_error(predict(fit, d[1:4, c("x", "g")], n_draws = 10L),
               "lon, lat")
})

test_that("spBayes backend fits on the filtered rows and honours thin", {
  skip_if_not_installed("spBayes")
  skip_on_cran()
  d <- .mk_gp(n = 40L)
  d$lon[5] <- NA          # dropped from coords; must also leave the data
  d$y[9]   <- NA          # dropped by the model frame
  s <- suppressMessages(
    bhs_fit(d, y ~ x, backend = "spBayes", nmcmc = 200L, burn = 100L,
            thin = 4L, seed = 1L, phi_range = c(0.1, 10)))
  expect_identical(s$thin, 4L)
  expect_identical(nrow(s$beta_draws), length(seq(101L, 200L, by = 4L)))
  expect_length(s$w_post_mean, nrow(d) - 2L)
})
