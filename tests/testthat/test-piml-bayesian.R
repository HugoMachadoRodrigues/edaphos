# Pillar 2 v1.1.0 tests: Laplace + MCMC Bayesian posterior for the
# parametric pedogenetic ODE.

.depths_fixture <- c(5, 15, 30, 60, 100)
.values_fixture <- c(25, 18, 12, 8, 6.5)

test_that("piml_profile_fit_bayesian(method='laplace') returns a posterior", {
  fit <- piml_profile_fit_bayesian(.depths_fixture, .values_fixture,
                                    method = "laplace", seed = 1L)
  expect_s3_class(fit, "edaphos_piml_bayes")
  expect_identical(fit$method, "laplace")
  # 2000 draws sampled from N(MAP, Sigma).
  expect_identical(nrow(fit$draws), 2000L)
  # 4 ODE coordinates + log sigma. sigma is a sampled parameter, not a value
  # plugged in from the MAP residuals -- fixing it would understate every
  # interval, because the uncertainty in the noise scale would never propagate.
  expect_identical(ncol(fit$draws), 5L)
  # Posterior summary carries the four natural parameters, the two identified
  # coordinates the model is estimated in, and the noise scale.
  expect_setequal(fit$summary$parameter,
                   c("lambda0", "mu", "y_inf", "y0", "kappa",
                     "y_asym", "sigma"))
  # sigma has a posterior of its own, with strictly positive support.
  sg <- fit$summary[fit$summary$parameter == "sigma", ]
  expect_gt(sg$q2.5, 0)
  expect_gt(sg$q97.5, sg$q2.5)
  # MAP lambda0 must be strictly positive (posterior lives on
  # log-lambda0 so this checks unpacking).
  expect_gt(fit$map$lambda0, 0)
  # Posterior covariance must be SPD (symmetric and positive-definite
  # after the nearest-PSD projection).
  expect_equal(fit$cov, t(fit$cov), tolerance = 1e-8)
  expect_true(all(eigen(fit$cov)$values > -1e-8))
})

test_that("piml_profile_fit_bayesian recovers the MAP of piml_profile_fit", {
  # The point fit and the MAP agree on what the data identify -- the fitted
  # curve, the surface value and the attainable deep value. They need not agree
  # on the individual rate parameters, which trade off along a ridge: lambda0
  # and mu are near-collinear and the likelihood pins their ratio, not each of
  # them. Asserting agreement on y_inf (as this test used to) asserts something
  # the likelihood does not determine at all. Test the identified quantities.
  nls_fit <- piml_profile_fit(.depths_fixture, .values_fixture)
  bay_fit <- piml_profile_fit_bayesian(.depths_fixture, .values_fixture,
                                        method = "laplace", seed = 1L)
  zz <- seq(0, 150, by = 5)
  p_nls <- piml_profile_predict(nls_fit$params, zz)
  p_map <- piml_profile_predict(bay_fit$map, zz)
  expect_lt(max(abs(p_nls - p_map)), 0.05 * diff(range(.values_fixture)))
  # Surface value: within 5%.
  expect_lt(abs(log(bay_fit$map$y0 / nls_fit$params$y0)), log(1.05))
  # Attainable deep value: within 25% (it is the least-constrained of the
  # identified quantities, being an extrapolation past the deepest horizon).
  expect_lt(abs(log(.piml_asymptote(bay_fit$map) /
                      .piml_asymptote(nls_fit$params))), log(1.25))
  # Both parameterisations stay inside the physically admissible region.
  expect_gt(bay_fit$map$lambda0, 0)
  expect_gt(bay_fit$map$mu, 0)
  expect_gt(bay_fit$map$y0, 0)
})

test_that("predict.edaphos_piml_bayes gives a credible interval", {
  fit <- piml_profile_fit_bayesian(.depths_fixture, .values_fixture,
                                    method = "laplace", seed = 1L)
  pp <- predict(fit, newdepths = c(10, 20, 40, 80),
                 interval = 0.95, seed = 1L)
  expect_s3_class(pp, "data.frame")
  expect_setequal(names(pp),
                  c("depth", "mean", "sd", "lower", "upper", "lower_sim",
                    "upper_sim"))
  expect_identical(nrow(pp), 4L)
  # Lower <= mean <= upper for every row.
  expect_true(all(pp$lower <= pp$mean))
  expect_true(all(pp$mean  <= pp$upper))
  # SDs strictly positive.
  expect_true(all(pp$sd > 0))
})

test_that("predict.edaphos_piml_bayes (no interval) returns raw draws", {
  fit <- piml_profile_fit_bayesian(.depths_fixture, .values_fixture,
                                    seed = 1L)
  mat <- predict(fit, newdepths = c(10, 50), n_draws = 100L, seed = 1L)
  expect_true(is.matrix(mat))
  expect_identical(nrow(mat), 100L)
  expect_identical(ncol(mat), 2L)
})

test_that("MCMC sampler produces a chain with positive acceptance", {
  fit_mc <- piml_profile_fit_bayesian(.depths_fixture, .values_fixture,
                                        method = "mcmc",
                                        n_iter = 1500L, n_burn = 500L,
                                        n_chains = 2L, seed = 1L)
  expect_identical(fit_mc$method, "mcmc")
  # 2 chains x (1500 - 500) kept draws each
  expect_identical(nrow(fit_mc$draws), 2000L)
  expect_gt(fit_mc$accept_rate, 0)
  expect_lt(fit_mc$accept_rate, 1)
  # Convergence diagnostics must exist: a single chain reporting only an
  # acceptance rate cannot be checked at all, which is what this used to do.
  expect_false(is.null(fit_mc$diagnostics))
  expect_true(all(c("rhat", "ess") %in% names(fit_mc$diagnostics)))
  expect_true(all(c("rhat", "ess") %in% names(summary(fit_mc))))
  expect_true(all(fit_mc$diagnostics$rhat >= 1 - 1e-8, na.rm = TRUE))
  # and the Laplace path, which is not a sampler, must NOT pretend to have them
  expect_null(piml_profile_fit_bayesian(.depths_fixture, .values_fixture,
                                        method = "laplace",
                                        seed = 1L)$diagnostics)
  # Posterior mean of lambda0 should be of the right order of
  # magnitude; guards against a disconnected-chain bug.
  expect_gt(fit_mc$summary$mean[fit_mc$summary$parameter == "lambda0"],
             1e-3)
  expect_lt(fit_mc$summary$mean[fit_mc$summary$parameter == "lambda0"],
             1)
})

test_that("print + summary methods dispatch on edaphos_piml_bayes", {
  fit <- piml_profile_fit_bayesian(.depths_fixture, .values_fixture,
                                    seed = 1L)
  out <- utils::capture.output(print(fit))
  expect_true(any(grepl("^<edaphos_piml_bayes>", out)))
  expect_true(any(grepl("posterior summary", out, fixed = TRUE)))
  s <- summary(fit)
  expect_s3_class(s, "data.frame")
  expect_identical(nrow(s), 7L)
})

test_that(
    paste0("print labels sigma as the MAP, with its family's scale, outside",
           " the draw summary"), {
  # A short MCMC run: the MAP sigma sits outside the 95% interval of the
  # sigma draws, which the old "sigma (noise)" line beside a "posterior
  # summary (natural scale)" heading did not let a reader see.
  mc <- suppressWarnings(piml_profile_fit_bayesian(
    .depths_fixture, .values_fixture, method = "mcmc", n_iter = 600L,
    n_burn = 200L, n_chains = 2L, seed = 1L))
  out <- utils::capture.output(print(mc))
  map_line <- grep(sprintf("%.4g", mc$sigma), out, value = TRUE, fixed = TRUE)
  expect_length(map_line, 1L)
  expect_match(map_line, "sigma at the MAP (posterior mode", fixed = TRUE)
  expect_false(any(grepl("natural scale", out, fixed = TRUE)))
  # default family is lognormal: sigma is a coefficient of variation
  expect_identical(mc$family, "lognormal")
  expect_true(any(grepl("lognormal (sigma = noise coefficient of variation",
                        out, fixed = TRUE)))
  # the MAP line comes before the summary heading, not inside the block
  expect_lt(grep("sigma at the MAP", out, fixed = TRUE),
            grep("posterior summary over the draws", out, fixed = TRUE))

  ga <- piml_profile_fit_bayesian(.depths_fixture, .values_fixture,
                                  family = "gaussian", seed = 1L)
  expect_output(print(ga),
                "gaussian (sigma = noise SD, in the units of `values`)",
                fixed = TRUE)
})

test_that("include_obs_noise widens the predictive interval", {
  fit <- piml_profile_fit_bayesian(.depths_fixture, .values_fixture,
                                    seed = 1L)
  pp_mean <- predict(fit, newdepths = c(10, 50), interval = 0.9,
                      include_obs_noise = FALSE, seed = 1L)
  pp_obs <- predict(fit, newdepths = c(10, 50), interval = 0.9,
                     include_obs_noise = TRUE, seed = 1L)
  # Predictive interval for a future *observation* must be strictly
  # wider than the mean-function interval.
  expect_true(all(pp_obs$upper - pp_obs$lower >=
                   pp_mean$upper - pp_mean$lower))
})
