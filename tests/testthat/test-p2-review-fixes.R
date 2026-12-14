## Regression tests for the Pillar 2 (PIML) review fixes.

test_that(
    "bridge: a Bayesian ode_fit is evaluated at its MAP, one value per depth", {
  depths <- c(5, 15, 30, 60, 100)
  values <- c(25, 18, 12, 8, 6.5)
  fb <- piml_profile_fit_bayesian(depths, values, seed = 1)
  z  <- c(10, 20, 40, 80, 120, 150, 200)
  got <- .pqk_ode_predict(fb, z)
  expect_length(got, length(z))
  expect_identical(got, piml_profile_predict(fb$map, z))
})

test_that("bridge: a plain parameter list uses the closed-form profile", {
  pars <- list(lambda0 = 0.02, mu = 0.01, y_inf = 4, y0 = 25)
  z <- c(0, 10, 50)
  expect_identical(.pqk_ode_predict(pars, z), piml_profile_predict(pars, z))
  expect_identical(.pqk_ode_predict(list(params = pars), z),
               piml_profile_predict(pars, z))
  expect_error(.pqk_ode_predict(list(a = 1), z), "lambda0")
})

test_that("bridge: predict.edaphos_piml_qkrr needs one depth per new row", {
  set.seed(1)
  z <- seq(5, 100, length.out = 12)
  y <- 5 + 20 * exp(-0.03 * z) + rnorm(12, sd = 0.5)
  X <- quantum_scale(cbind(z / 100, y / 30))
  pars <- list(lambda0 = 0.03, mu = 0.001, y_inf = 5, y0 = 25)
  fit <- piml_qkrr_fit(X, y, z, pars, reps = 1L)
  expect_error(predict(fit, X[1:3, ]), "newdepths")
  expect_error(predict(fit, X[1:3, ], newdepths = z[1:2]))
  expect_length(predict(fit, X[1:3, ], newdepths = z[1:3]), 3L)
})

test_that("Bayesian fit: a partial custom prior is completed from the default",
          {
  depths <- c(5, 15, 30, 60, 100)
  values <- c(25, 18, 12, 8, 6.5)
  # Before the fix `sigma_scale` came back NULL and the fit failed.
  pr <- list(log_kappa_mean = log(3), log_kappa_sd = 1.5)
  fit <- piml_profile_fit_bayesian(depths, values, prior = pr, seed = 1)
  expect_s3_class(fit, "edaphos_piml_bayes")
  expect_true(all(is.finite(summary(fit)$mean)))
  expect_error(piml_profile_fit_bayesian(depths, values,
                                         prior = list(sigma_scal = 1)),
               "unknown")
})

test_that(
    paste0("piml_hierarchical_fit refuses missing values instead of training",
           " a NaN model"), {
  .skip_if_no_torch()   # skips on CRAN; see helper-torch.R
  pedons <- data.frame(pedon = rep(c("A", "B"), each = 3),
                       depth = rep(c(5, 20, 50), 2),
                       soc = c(20, 12, 6, 18, NA, 5),
                       twi = rep(c(1, 2), each = 3))
  expect_error(piml_hierarchical_fit(pedons, "pedon", "depth", "soc",
                                     covariate_cols = "twi", epochs = 2L),
               "soc")
  pedons$soc[5] <- 10
  pedons$twi[1] <- NA
  expect_error(piml_hierarchical_fit(pedons, "pedon", "depth", "soc",
                                     covariate_cols = "twi", epochs = 2L),
               "twi")
})
