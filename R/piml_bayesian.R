# Pillar 2 -- Bayesian posterior for the pedogenetic ODE.
#
# `piml_profile_fit()` (R/piml_profile.R) returns a single point-
# estimate for the parametric ODE
#
#   dy/dz = -lambda0 * exp(-mu z) * (y - y_inf),     y(0) = y0
#
# which is adequate for descriptive fitting but hides the identification
# risk that is native to this class of ODEs: lambda0, mu and y_inf trade
# against one another in a correlated and non-linear way, so a point
# estimate hides a potentially wide posterior. For any downstream
# propagation of uncertainty (Pillar 3 data assimilation, Pillar 5
# Active Learning uncertainty, publishable parameter intervals) we need
# the *posterior* p(lambda0, mu, y_inf, y0 | depths, values), not just
# the MAP.
#
# This file provides two levels of Bayesian inference on top of the
# existing forward-model:
#
#   1) Laplace approximation (default, cheap, ~50 ms per pedon).
#      A Gaussian posterior whose mean is the MAP and whose covariance
#      is the inverse observed Fisher information (i.e. -H^{-1} where H
#      is the log-posterior Hessian at the MAP). Exact for a linear
#      model with conjugate Gaussian prior and an accurate asymptotic
#      approximation for well-identified non-linear problems [Bishop
#      2006, chapter 4.4].
#
#   2) Adaptive random-walk Metropolis (full MCMC, ~5 s per pedon for
#      5000 iterations). Uses the Laplace covariance, scaled by the
#      Roberts-Gelman-Gilks 2.38^2/d optimal factor and adapted online
#      by Haario/Saksman recursion, as the proposal covariance.
#      Returns full posterior samples so non-Gaussian / multimodal
#      posteriors (typical when the data are sparse in the top horizon)
#      are captured faithfully.
#
# Weakly-informative priors match the physical ranges of the four
# parameters (lambda0 > 0, |mu| < 1 in 1/cm, y_inf and y0 in the data's
# observed range) but can be overridden via the `prior` argument for a
# proper Bayesian analysis with literature priors.
#
# Posterior predictive draws --------------------------------------------
#
# Given M posterior samples theta_1, ..., theta_M, the predictive
# posterior at a new depth z* is
#
#   p(y* | z*, D) = integral p(y* | z*, theta) p(theta | D) d theta
#                 approx (1/M) sum_m N(y* ; g(z*, theta_m), sigma^2),
#
# where g is the ODE forward map and sigma^2 is the observation noise
# (estimated from the MAP residual RMSE). `predict()` on the Bayesian
# fit returns either a matrix of M draws per depth or a tidy
# (mean, sd, lower, upper) summary.

# --- forward model + log-density helpers -------------------------------

# Negative log-posterior at theta = (log kappa, log mu, log y_asym, log y0),
# the identified coordinates of `.piml_unpack()`. Every coordinate is a log,
# so each prior below is log-normal on its natural scale -- which is the right
# family for a rate, a depth scale and a concentration, and which puts zero
# mass on the impossible region (negative carbon, rates growing with depth)
# that the previous free-sign parameterisation left open.
#
# Priors are placed on kappa and y_asym rather than on lambda0 and y_inf
# deliberately: those are the coordinates the data identify. A prior on y_inf
# is a prior on a value the profile never attains, and it leaks into the fit
# through a ratio the likelihood barely constrains.
#
# sigma is the LAST element of theta, on the log scale, and is sampled like
# any other parameter. It used to be estimated once from the MAP residuals and
# then held fixed through the whole MCMC run -- empirical Bayes on 7 points
# with 4 parameters, which guarantees intervals that are too narrow, because
# the uncertainty in the noise scale never propagates. Its prior is the
# standard weakly-informative half-Student-t(3, 0, s0) on sigma (Gelman 2006),
# with s0 set from the spread of the observations, plus the log Jacobian.
.piml_bayes_neg_log_post <- function(theta, depths, obs, y_surface,
                                       sigma = NULL, prior, top = NULL,
                                       bottom = NULL, family = "gaussian") {
  if (is.null(sigma)) {
    np    <- length(theta) - 1L
    sigma <- exp(theta[np + 1L])
    theta <- theta[seq_len(np)]
    sample_sigma <- TRUE
  } else {
    sample_sigma <- FALSE
  }
  if (!is.finite(sigma) || sigma <= 0) return(1e9)
  params <- .piml_unpack(theta, y_surface)
  pred   <- tryCatch(
    if (is.null(top) || is.null(bottom)) .piml_solution(depths, params)
    else .piml_layer_mean(top, bottom, params),
    error = function(e) NULL)
  if (is.null(pred) || !all(is.finite(pred))) return(1e9)

  # Observation likelihood. For "gaussian" sigma is an SD in the property's
  # units; for "lognormal" and "gamma" it is a coefficient of variation, and
  # both are parameterised so the prediction is the MEAN of the observation.
  nll <- .piml_nll(obs, pred, sigma, family)
  if (!is.finite(nll)) return(1e9)

  # Priors. All expressed as `0.5 * ((x - mu) / sd)^2 + const` so they
  # are additive in -log-posterior.
  nlp <- 0
  # log(kappa) ~ N(prior$log_kappa_mean, prior$log_kappa_sd^2)
  nlp <- nlp + 0.5 * ((theta[1L] - prior$log_kappa_mean) /
                        prior$log_kappa_sd)^2
  # log(mu) ~ N(prior$log_mu_mean, prior$log_mu_sd^2)
  nlp <- nlp + 0.5 * ((theta[2L] - prior$log_mu_mean) / prior$log_mu_sd)^2
  # log(y_asym) ~ N(prior$log_y_asym_mean, prior$log_y_asym_sd^2)
  nlp <- nlp + 0.5 * ((theta[3L] - prior$log_y_asym_mean) /
                        prior$log_y_asym_sd)^2
  if (is.null(y_surface)) {
    # log(y0) ~ N(prior$log_y0_mean, prior$log_y0_sd^2)
    nlp <- nlp + 0.5 * ((theta[4L] - prior$log_y0_mean) /
                          prior$log_y0_sd)^2
  }
  if (sample_sigma) {
    # sigma ~ half-t(nu = 3, scale = s0); on log sigma add -log(sigma) for the
    # change of variable.
    s0 <- prior$sigma_scale
    nlp <- nlp + 2 * log1p(sigma^2 / (3 * s0^2)) - log(sigma)
  }
  nll + nlp
}

# Default prior. THIS IS EMPIRICAL BAYES, NOT A PRIOR IN THE STRICT SENSE.
#
# Three of its hyperparameters are functions of the response being fitted:
# log_y_asym_mean is the deepest observation, log_y0_mean is the shallowest,
# and sigma_scale is sd(obs). The data therefore enter twice -- once through
# the likelihood and once through the prior -- which narrows intervals and
# makes the "prior sensitivity" of the fit partly a sensitivity to itself.
#
# It is kept as the default because with four to nine horizons a genuinely
# flat prior lets the kappa ridge run away, and an empirical-Bayes centring
# is more honest than a made-up "weakly informative" number that happens to
# sit near the data anyway. But it is labelled for what it is, and
# `piml_prior_literature()` gives a non-circular alternative built from
# published values, so the circularity can be tested rather than assumed
# harmless. Only log_mu_mean (sampling geometry, not outcome) and
# log_kappa_mean (a modelling convention) are free of the response.
.piml_bayes_default_prior <- function(depths, obs, y_surface,
                                      family = "gaussian") {
  o <- order(depths)
  zmax <- max(depths, na.rm = TRUE)
  y_deep <- max(obs[o[length(o)]], 1e-3)
  y_top  <- max(if (is.null(y_surface)) obs[o[1L]] else y_surface, 1e-3)
  list(
    # kappa = lambda0/mu is the total relaxation: kappa = 3 means the profile
    # traverses 95% of its y0 -> y_inf gap. Centre there, 1.5 log units wide.
    log_kappa_mean   = log(3),
    log_kappa_sd     = 1.5,
    # mu sets the depth over which the decay rate itself decays; centre it on
    # the observed profile length, which is the only scale the data can speak
    # to, and allow two orders of magnitude either side.
    log_mu_mean      = log(2 / max(zmax, 1)),
    log_mu_sd        = 2,
    # the attainable deep value: centre on the deepest observation.
    log_y_asym_mean  = log(y_deep),
    log_y_asym_sd    = 1,
    log_y0_mean      = log(y_top),
    log_y0_sd        = 1,
    # Scale of the half-t prior on the observation noise. Its UNITS depend on
    # the family: an SD in g/kg for "gaussian", a coefficient of variation for
    # the other two. A prior centred on sd(obs) would be absurd for a CV.
    sigma_scale      = if (identical(family, "gaussian"))
                         max(stats::sd(obs, na.rm = TRUE), 1e-3) else 0.3
  )
}

#' A literature prior for the pedogenetic ODE, independent of the data
#'
#' The default prior used by [piml_profile_fit_bayesian()] centres three of
#' its hyperparameters on the response being fitted (the deepest observation,
#' the shallowest observation, and `sd(obs)`). That is empirical Bayes: the
#' data enter both the likelihood and the prior, intervals narrow, and a
#' prior-sensitivity check against it is partly a check of the data against
#' themselves.
#'
#' This constructor builds a prior from published values instead, so the two
#' can be compared and the circularity measured rather than assumed harmless.
#'
#' @param y_asym_mean,y_asym_sd Prior mean and log-scale spread for the
#'   attainable deep concentration, in the property's units. The default,
#'   3 g/kg, is the order of magnitude of deep (>1 m) mineral-associated
#'   organic carbon in deeply weathered tropical soils.
#' @param y0_mean,y0_sd Prior mean and log-scale spread for the surface
#'   concentration. The default, 25 g/kg, is a Cerrado topsoil value.
#' @param z_scale Depth scale in cm over which the decay rate itself decays,
#'   used to centre `mu`. The default, 35 cm, follows the Jackson et al.
#'   (1996) tropical-savanna rooting parameter beta = 0.972 via
#'   `z = -1/log(beta)`.
#' @param kappa_mean Prior mean for the total relaxation `lambda0/mu`.
#'   `kappa = 3` means the profile closes 95% of its gap.
#' @param sigma_sd Observation noise in the property's units that the
#'   prior on `sigma` is built from. The default, 2 g/kg, reflects
#'   laboratory plus short-range spatial variability rather than the
#'   spread of any one profile.
#' @param family The observation family of the fit this prior is for, as
#'   in [piml_profile_fit_bayesian()] (default `"lognormal"`, that
#'   function's default). It fixes the units of `sigma_scale`.
#' @param sigma_scale Scale of the half-t(3) prior on the observation
#'   noise, in the units `family` gives `sigma`: an SD in the property's
#'   units for `"gaussian"`, a coefficient of variation for `"lognormal"`
#'   and `"gamma"`. By default it is derived from `sigma_sd`: used as is
#'   for `"gaussian"`, and for the other two families converted to the CV
#'   that `sigma_sd` represents at the geometric mean of the prior surface
#'   and deep concentrations, `sigma_sd / sqrt(y0_mean * y_asym_mean)`
#'   (2 / sqrt(25 * 3) = 0.231 with the defaults). The geometric mean is
#'   used because lognormal and gamma noise act on the log scale, where the
#'   profile's midpoint between 25 and 3 g/kg is their geometric mean.
#'   Earlier versions passed 2 through unchanged, which the default
#'   lognormal fit read as a CV of 200%. Supply a value to override.
#'
#' @return A list in the form [piml_profile_fit_bayesian()] expects for its
#'   `prior` argument.
#'
#' @references
#' Jackson RB, Canadell J, Ehleringer JR, Mooney HA, Sala OE, Schulze ED
#' (1996). A global analysis of root distributions for terrestrial biomes.
#' *Oecologia* 108:389-411.
#'
#' @export
#' @examples
#' # Compare the empirical-Bayes default against a non-circular prior on a
#' # simulated deep profile. These are not measurements -- see
#' # [edaphos_example_profiles()].
#' p <- edaphos_example_profiles(what = "pedon")
#' a <- piml_profile_fit_bayesian(p$depth_mid, p$soc_g_kg,
#'                                top = p$top, bottom = p$bottom, seed = 7L)
#' b <- piml_profile_fit_bayesian(p$depth_mid, p$soc_g_kg,
#'                                top = p$top, bottom = p$bottom,
#'                                prior = piml_prior_literature(), seed = 7L)
#' # If the two disagree, the default's data-dependence is doing real work.
#' round(cbind(empirical_bayes = summary(a)$mean,
#'             literature      = summary(b)$mean), 4)
piml_prior_literature <- function(y_asym_mean = 3, y_asym_sd = 1.2,
                                  y0_mean = 25, y0_sd = 0.8,
                                  z_scale = 35, kappa_mean = 3,
                                  sigma_sd = 2,
                                  family = c("lognormal", "gaussian",
                                             "gamma"),
                                  sigma_scale = NULL) {
  family <- match.arg(family)
  stopifnot(y_asym_mean > 0, y0_mean > 0, z_scale > 0, kappa_mean > 0,
            sigma_sd > 0)
  if (is.null(sigma_scale)) {
    sigma_scale <- if (identical(family, "gaussian")) sigma_sd else
      sigma_sd / sqrt(y0_mean * y_asym_mean)
  }
  stopifnot(is.numeric(sigma_scale), length(sigma_scale) == 1L,
            sigma_scale > 0)
  out <- list(
    log_kappa_mean  = log(kappa_mean),
    log_kappa_sd    = 1.5,
    log_mu_mean     = log(1 / z_scale),
    log_mu_sd       = 1.5,
    log_y_asym_mean = log(y_asym_mean),
    log_y_asym_sd   = y_asym_sd,
    log_y0_mean     = log(y0_mean),
    log_y0_sd       = y0_sd,
    sigma_scale     = sigma_scale
  )
  attr(out, "family") <- family
  out
}

# Numerical Hessian via finite differences at `theta`. `fn(theta + eps)`
# and `fn(theta - eps)` are called for each pair of coordinates; the
# Hessian is O(d^2) evaluations of `fn`. For d = 4 that is 16 forward
# ODE integrations per Laplace fit — trivial.
.piml_numerical_hessian <- function(fn, theta, eps = 1e-4, ...) {
  d <- length(theta)
  H <- matrix(0, d, d)
  fx <- fn(theta, ...)
  for (i in seq_len(d)) {
    for (j in seq_len(d)) {
      if (i == j) {
        tp <- theta; tp[i] <- tp[i] + eps
        tm <- theta; tm[i] <- tm[i] - eps
        H[i, i] <- (fn(tp, ...) - 2 * fx + fn(tm, ...)) / eps^2
      } else if (j > i) {
        tpp <- theta; tpp[i] <- tpp[i] + eps; tpp[j] <- tpp[j] + eps
        tpm <- theta; tpm[i] <- tpm[i] + eps; tpm[j] <- tpm[j] - eps
        tmp <- theta; tmp[i] <- tmp[i] - eps; tmp[j] <- tmp[j] + eps
        tmm <- theta; tmm[i] <- tmm[i] - eps; tmm[j] <- tmm[j] - eps
        H[i, j] <- (fn(tpp, ...) - fn(tpm, ...) -
                     fn(tmp, ...) + fn(tmm, ...)) / (4 * eps^2)
        H[j, i] <- H[i, j]
      }
    }
  }
  H
}

# Regularise a covariance matrix: project to nearest PSD by flooring
# eigenvalues at a small positive value. Needed because the finite-
# difference Hessian of a non-convex loss surface occasionally has one
# tiny negative eigenvalue from numerical noise.
.piml_nearest_psd <- function(Sigma, floor_eig = 1e-10) {
  es <- eigen(Sigma, symmetric = TRUE)
  d  <- pmax(es$values, floor_eig)
  es$vectors %*% diag(d, length(d)) %*% t(es$vectors)
}

# --- Laplace fit -------------------------------------------------------

.piml_laplace_fit <- function(depths, values, y_surface, prior,
                                top = NULL, bottom = NULL, family = "gaussian",
                                start, control) {
  # Stage 1: locate the parameters at a provisional noise scale. This is only
  # an initialisation -- sigma is a sampled parameter, not a plug-in.
  fit0 <- stats::optim(
    par       = start,
    fn        = function(th, ...) .piml_bayes_neg_log_post(th, ...),
    depths    = depths,
    obs       = values,
    y_surface = y_surface,
    top       = top,
    bottom    = bottom,
    family    = family,
    sigma     = 1.0,
    prior     = prior,
    method    = "Nelder-Mead",
    control   = control
  )
  params0 <- .piml_unpack(fit0$par, y_surface)
  pred0   <- if (is.null(top)) .piml_solution(depths, params0) else
    .piml_layer_mean(top, bottom, params0)
  sigma0  <- max(sqrt(mean((values - pred0)^2)), 1e-6)

  # Stage 2: joint MAP over (parameters, log sigma). Passing sigma = NULL
  # tells the log-posterior that the last coordinate IS log sigma.
  start2 <- c(fit0$par, log_sigma = log(sigma0))
  fit <- stats::optim(
    par       = start2,
    fn        = function(th, ...) .piml_bayes_neg_log_post(th, ...),
    depths    = depths,
    obs       = values,
    y_surface = y_surface,
    top       = top,
    bottom    = bottom,
    family    = family,
    sigma     = NULL,
    prior     = prior,
    method    = "Nelder-Mead",
    control   = control
  )
  np    <- length(fit$par) - 1L
  sigma <- exp(fit$par[np + 1L])
  H <- .piml_numerical_hessian(
    fn        = .piml_bayes_neg_log_post,
    theta     = fit$par,
    depths    = depths,
    obs       = values,
    y_surface = y_surface,
    top       = top,
    bottom    = bottom,
    family    = family,
    sigma     = NULL,
    prior     = prior
  )
  # SVD-based Moore-Penrose pseudo-inverse fallback — avoids a MASS
  # dependency just for ginv().
  ginv_svd <- function(M, tol = sqrt(.Machine$double.eps)) {
    s <- svd(M)
    pos <- s$d > max(tol * max(s$d), 0)
    if (!any(pos)) return(matrix(0, nrow(M), ncol(M)))
    s$v[, pos, drop = FALSE] %*%
      (t(s$u[, pos, drop = FALSE]) / s$d[pos])
  }
  Sigma <- tryCatch(solve(H), error = function(e) ginv_svd(H))
  Sigma <- .piml_nearest_psd(Sigma)
  list(map = fit$par, sigma = sigma, cov = Sigma,
       neg_log_post = fit$value)
}

# --- convergence diagnostics -------------------------------------------

# Split-Rhat and bulk effective sample size (Vehtari et al. 2021, Bayesian
# Analysis 16:667-718), computed on the rank-normalised draws.
#
# The sampler used to run a single chain and report nothing but the acceptance
# rate. On a posterior whose covariance needs eigenvalue flooring to be
# positive-definite, an acceptance rate says nothing about whether the chain
# explored the ridge -- and with one chain, R-hat cannot be computed even in
# principle. `piml_profile_fit_bayesian(method = "mcmc")` now runs several
# chains from dispersed starts and reports both.
#
# `chains` is a list of (n_draws x n_par) matrices.
.piml_rhat_ess <- function(chains) {
  M <- length(chains)
  N <- nrow(chains[[1L]])
  d <- ncol(chains[[1L]])
  # Split each chain in half, so a single long chain that has not mixed
  # within itself is still caught (Gelman et al. 2013, sec 11.4).
  h <- floor(N / 2)

  # HOW FAILURE IS ENCODED, and why it is not NA.
  #
  # NA is the statistically honest report for a diagnostic that could not be
  # computed (Vehtari et al. 2021 give R-hat as undefined for a constant
  # chain). It is also unsafe, because NA does not survive R's reductions in
  # the direction a diagnostic needs: `max(all_NA, na.rm = TRUE)` is -Inf and
  # `min(all_NA, na.rm = TRUE)` is +Inf -- the identity elements of max and min
  # over the empty set -- and both sit on the PASSING side of a one-sided
  # threshold. A chain that never moved was therefore certified as converged,
  # by every consumer in this package at once, including its own tests.
  #
  # So the numeric slots carry a failure-SAFE encoding, rhat = Inf and
  # ess = 0, chosen so that every existing reduction fails on a degenerate
  # chain even where nobody remembered to fix the call site; and `status`
  # carries the honest report for anything that wants to print it.
  fail <- function(msg) list(rhat = rep(Inf, d), ess = rep(0, d),
                             status = rep(msg, d))
  if (h < 2L) return(fail("undefined: fewer than 4 kept draws per chain"))

  split <- unlist(lapply(chains, function(cm)
    list(cm[seq_len(h), , drop = FALSE],
         cm[(N - h + 1L):N, , drop = FALSE])), recursive = FALSE)
  m <- length(split)

  # Cap the autocorrelation search. The Geyer rule walks until the sum of a
  # consecutive pair of autocorrelations turns negative, which for a chain
  # that has not mixed never happens -- it walked to h - 2 = 6998 on a real
  # profile. Combined with recomputing acf() inside the loop at a growing
  # lag.max, that made the DIAGNOSTIC cost 197 s of a 202 s fit: quadratic in
  # exactly the quantity that signals failure, so the fits that most needed
  # reporting were the ones that timed out before they could report.
  #
  # acf() is now computed once per split at a bounded lag, and reaching the
  # bound is itself recorded: it means the chain is still correlated at lag
  # `lag_cap`, so the ESS that comes out is an upper bound, not an estimate.
  #
  # THE BOUND IS CHOSEN SO IT DOES NOT CHANGE THE ANSWER. Truncating the
  # Geyer sum early understates tau and therefore OVERSTATES the ESS. Swept on
  # a deliberately hard case (AR(1) with phi = 0.995 over 14,000 draws, where
  # the uncapped walk runs to 6,998): a cap of 256 inflates the minimum ESS by
  # 24% and 512 by 1.1%, while 1024, 2048, 4096 and no cap at all return
  # 169.7 to one decimal. 2048 is used, which reproduces the uncapped result
  # with headroom and costs 0.27 s against 0.53 s uncapped -- the 197 s came
  # from recomputing acf() inside the loop, not from the lag depth.
  lag_cap <- min(h - 2L, 2048L)

  out_rhat <- out_ess <- numeric(d)
  status <- rep("ok", d)
  for (j in seq_len(d)) {
    X <- vapply(split, function(cm) cm[, j], numeric(h))   # h x m
    # Rank-normalise: makes the diagnostic robust to heavy tails and to
    # parameters with infinite variance, which the kappa ridge can produce.
    r <- matrix(rank(as.numeric(X), ties.method = "average"), h, m)
    z <- stats::qnorm((r - 3 / 8) / (h * m - 1 / 4 + 1 / 4))

    cm_ <- colMeans(z)
    B <- h * stats::var(cm_)
    W <- mean(apply(z, 2L, stats::var))
    if (!is.finite(W) || W <= 0) {
      # W == 0 means every split of every chain is constant on this
      # coordinate: the sampler never moved. The formula below would give
      # sqrt(var_hat / 0) = +Inf, never a small number, so Inf is also the
      # limit of the statistic and not merely a sentinel.
      out_rhat[j] <- Inf
      out_ess[j]  <- 0
      status[j]   <- if (is.finite(B) && B > 0)
        paste0("degenerate: zero within-chain variance, chains frozen at",
               " different points")
      else "degenerate: every draw identical"
      next
    }
    var_hat <- ((h - 1) / h) * W + B / h
    out_rhat[j] <- sqrt(var_hat / W)
    if (!is.finite(out_rhat[j])) {
      out_rhat[j] <- Inf
      status[j]   <- "degenerate: non-finite split-R-hat"
    }

    # Bulk ESS from the autocorrelation of the rank-normalised draws,
    # truncated by the Geyer initial-positive-sequence rule.
    A <- vapply(seq_len(m), function(k)
      as.numeric(stats::acf(z[, k], lag.max = lag_cap, plot = FALSE,
                            demean = TRUE)$acf),
      numeric(lag_cap + 1L))                      # (lag_cap + 1) x m, lags 0..
    rho_sum <- 0
    t <- 1L
    hit_cap <- TRUE
    while (t + 1L <= lag_cap) {
      rho_t <- mean(A[t + 1L, ] + A[t + 2L, ], na.rm = TRUE)
      if (!is.finite(rho_t) || rho_t <= 0) { hit_cap <- FALSE; break }
      rho_sum <- rho_sum + rho_t
      t <- t + 2L
    }
    tau <- 1 + 2 * rho_sum
    if (is.finite(tau) && tau > 0) {
      out_ess[j] <- (m * h) / tau
      if (hit_cap && status[j] == "ok")
        status[j] <- sprintf(
          "still autocorrelated at lag %d; ESS is an upper bound", lag_cap)
    } else {
      out_ess[j] <- 0
      status[j]  <- "degenerate: non-finite autocorrelation time"
    }
  }
  list(rhat = out_rhat, ess = pmin(out_ess, M * N), status = status)
}

#' Did this MCMC fit converge?
#'
#' The single verdict function for [piml_profile_fit_bayesian()]. Every call
#' site asks this rather than re-deriving the threshold rule -- which is how
#' the same inverted comparison came to sit in five places at once.
#'
#' @section Why the comparison was inverted:
#' Split-\eqn{\hat{R}} is undefined for a chain that never moved (Vehtari et
#' al. 2021), and `.piml_rhat_ess()` correctly returned `NA` for it. But `NA`
#' does not survive R's reductions in the direction a diagnostic needs:
#' `max(x, na.rm = TRUE)` over an all-`NA` vector empties the argument set and
#' returns \eqn{-\infty}, the identity element of the maximum over an empty
#' set; `min` likewise returns \eqn{+\infty}. Both sit on the PASSING side of
#' a one-sided threshold, so a chain with an acceptance rate of 0.00 was
#' certified as converged. On a 60-profile sample of the shipped WoSIS extract,
#' a quarter of every positive verdict was of that kind.
#'
#' The diagnostics now encode an uncomputable statistic as
#' \eqn{\hat{R} = \infty} and ESS \eqn{= 0}, so every reduction fails on it,
#' and this function reads them without `na.rm`.
#'
#' @param fit An `edaphos_piml_bayes` object.
#' @param rhat_max Numeric; the split-\eqn{\hat{R}} ceiling. Default 1.01.
#' @param ess_min Numeric; the bulk-ESS floor. Default 400.
#' @param accept_min Numeric; an acceptance rate below this is reported in its
#'   own right, because a frozen chain is easier to recognise from its
#'   acceptance rate than from a diagnostic. Default 0.005.
#'
#' @return A list with `ok` (logical, or `NA` when the object carries no MCMC
#'   diagnostics), `reasons` (character; empty when `ok`) and `caveats`
#'   (character; conditions that qualify the result without disqualifying it,
#'   such as an effective sample size that is an upper bound).
#'
#' @references
#' Vehtari A, Gelman A, Simpson D, Carpenter B, Bürkner P-C (2021).
#' Rank-normalization, folding, and localization: an improved \eqn{\hat{R}}
#' for assessing convergence of MCMC. *Bayesian Analysis* 16:667-718.
#'
#' @seealso [piml_profile_fit_bayesian()]
#' @export
#' @examples
#' # The diagnostics a fit carries when its chains never moved: R-hat is
#' # undefined and encoded as Inf, not NA, and the verdict says so rather
#' # than letting an empty-set reduction turn it into a pass.
#' frozen <- list(diagnostics = list(rhat = c(Inf, Inf), ess = c(0, 0),
#'                                   status = rep("degenerate: frozen", 2)),
#'                accept_rate = rep(0, 4))
#' piml_bayes_converged(frozen)
#'
#' # The same call on diagnostics that pass.
#' good <- list(diagnostics = list(rhat = c(1.002, 1.004), ess = c(900, 850),
#'                                 status = c("ok", "ok")),
#'              accept_rate = rep(0.25, 4))
#' piml_bayes_converged(good)$ok
piml_bayes_converged <- function(fit, rhat_max = 1.01, ess_min = 400,
                                 accept_min = 0.005) {
  reasons <- character(0)
  dg <- fit$diagnostics
  if (is.null(dg) || !length(dg$rhat)) {
    return(list(ok = NA, reasons = "no MCMC diagnostics on this object"))
  }
  rh <- dg$rhat; es <- dg$ess
  # NO na.rm anywhere below. An NA means the diagnostic could not be computed,
  # which is a failure, not a value to skip past.
  if (anyNA(rh) || anyNA(es))
    reasons <- c(reasons, "diagnostic returned NA for at least one parameter")
  n_bad <- sum(!is.finite(rh) & !is.na(rh))
  if (n_bad > 0L)
    reasons <- c(reasons, sprintf(
      "split-R-hat undefined for %d of %d parameters", n_bad, length(rh)))
  fin <- rh[is.finite(rh)]
  if (length(fin) && max(fin) > rhat_max)
    reasons <- c(reasons, sprintf("max split-R-hat %.3f > %.2f",
                                  max(fin), rhat_max))
  fes <- es[!is.na(es)]
  if (length(fes) && min(fes) < ess_min)
    reasons <- c(reasons, sprintf("min bulk ESS %.0f < %.0f",
                                  min(fes), ess_min))
  # A chain that never moved is the case the R-hat encoding above exists to
  # catch, but the acceptance rate says it more directly and in units a user
  # recognises, so it is reported in its own right.
  ar <- fit$accept_rate
  if (!is.null(ar) && is.finite(mean(ar)) && mean(ar) < accept_min)
    reasons <- c(reasons,
                 sprintf("acceptance rate %.4f: the chain barely moved",
                                  mean(ar)))
  # Statuses split into two kinds, and conflating them was a mistake worth
  # naming: "degenerate: ..." disqualifies the fit, while "still
  # autocorrelated at lag N" is a CAVEAT -- the ESS is an upper bound, which
  # matters for interpretation but does not make the chain unusable. Treating
  # every non-"ok" status as failure made two perfectly serviceable
  # prior-sensitivity arms abort.
  st <- dg$status
  caveats <- character(0)
  if (!is.null(st)) {
    bad <- unique(grep("^degenerate|^undefined", st, value = TRUE))
    if (length(bad)) reasons <- c(reasons, bad)
    caveats <- unique(st[st != "ok" & !grepl("^degenerate|^undefined", st)])
  }
  list(ok = length(reasons) == 0L, reasons = reasons, caveats = caveats)
}

# --- adaptive random-walk Metropolis -----------------------------------

.piml_mcmc_adaptive_rwm <- function(neg_log_post_fn, start, proposal_cov,
                                      n_iter, n_burn, thin = 1L,
                                      seed = NULL, verbose = FALSE) {
  if (!is.null(seed)) set.seed(seed)
  d <- length(start)
  # Roberts-Gelman-Gilks optimal scaling for RWM on d-dim Gaussian.
  sd_opt <- (2.38)^2 / d
  Sigma  <- sd_opt * proposal_cov

  theta <- start
  U     <- neg_log_post_fn(theta)
  samples <- matrix(NA_real_, nrow = n_iter, ncol = d)
  accept  <- logical(n_iter)
  adapt_start <- max(100L, floor(n_iter / 20))

  # Haario/Saksman online covariance update.
  running_mean <- theta
  running_cov  <- Sigma

  for (it in seq_len(n_iter)) {
    # Cholesky of current proposal covariance; fall back to its PSD
    # nearest neighbour if the matrix went non-PD during adaptation.
    L <- tryCatch(t(chol(Sigma)),
                   error = function(e) t(chol(.piml_nearest_psd(Sigma))))
    proposal <- as.numeric(theta + L %*% stats::rnorm(d))
    U_prop   <- neg_log_post_fn(proposal)
    log_acc  <- U - U_prop
    if (!is.finite(log_acc)) log_acc <- -Inf
    if (log(stats::runif(1)) < log_acc) {
      theta <- proposal
      U     <- U_prop
      accept[it] <- TRUE
    }
    samples[it, ] <- theta

    # Adapt after burn-in: recursive mean + covariance of the visited
    # states (Haario, Saksman, Tamminen 2001).
    if (it > adapt_start) {
      n_adapt     <- it - adapt_start
      delta       <- theta - running_mean
      running_mean <- running_mean + delta / n_adapt
      delta2       <- theta - running_mean
      running_cov  <- ((n_adapt - 1L) * running_cov +
                        (delta %o% delta2)) / n_adapt
      # Scale by optimal factor + small diagonal regulariser.
      Sigma <- sd_opt * (running_cov + 1e-8 * diag(d))
    }

    if (isTRUE(verbose) && it %% max(1L, floor(n_iter / 10)) == 0L) {
      message(sprintf("[mcmc-rwm] iter %d / %d   accept=%.2f",
                       it, n_iter, mean(accept[seq_len(it)])))
    }
  }
  keep <- seq(from = n_burn + 1L, to = n_iter, by = thin)
  list(
    draws         = samples[keep, , drop = FALSE],
    accept_rate   = mean(accept[seq(n_burn + 1L, n_iter)]),
    n_iter        = n_iter,
    n_burn        = n_burn,
    thin          = as.integer(thin),
    proposal_cov  = Sigma
  )
}

# --- public entry point -------------------------------------------------

#' Bayesian posterior for the Pillar 2 pedogenetic ODE
#'
#' Returns the posterior distribution of
#' \eqn{(\lambda_0, \mu, y_\infty, y_0)} conditional on the observed
#' depth profile. Two levels of approximation are offered:
#'
#' \describe{
#'   \item{`method = "laplace"` (default)}{Gaussian posterior obtained
#'     from the MAP and the inverse observed information at the MAP.
#'     Accurate when the posterior is approximately Gaussian, which is
#'     typical for well-identified profiles with \eqn{n \geq 4} horizons.
#'     Runtime: O(milliseconds).}
#'   \item{`method = "mcmc"`}{Adaptive random-walk Metropolis
#'     (Haario, Saksman and Tamminen 2001; see the @references
#'     section below). Proposal covariance starts at the Laplace
#'     covariance, scaled by the Roberts-Gelman-Gilks
#'     \eqn{(2.38)^2 / d} factor, and is updated online by Haario
#'     recursion after a warm-up period. Returns full posterior samples
#'     so non-Gaussian / multimodal posteriors are captured faithfully.
#'     Runtime: a few seconds for the default 5000 iterations.}
#' }
#'
#' The noise scale \eqn{\sigma} is a parameter of the posterior: it is
#' optimised jointly with the profile parameters for the MAP and sampled
#' (as \eqn{\log\sigma}) by MCMC, not held fixed. Weakly-informative,
#' data-driven priors are applied by default; pass a custom `prior`
#' list to override them.
#'
#' @param depths,values Numeric vectors — same as [piml_profile_fit()].
#' @param y_surface Optional fixed surface value.
#' @param method One of `"laplace"` (default) or `"mcmc"`.
#' @param family Observation family, as in [piml_profile_fit()]:
#'   `"lognormal"` (default), `"gaussian"` or `"gamma"`. `"gaussian"`
#'   puts predictive mass below zero and weights every horizon by the
#'   same absolute error; `"lognormal"` and `"gamma"` are strictly
#'   positive, mean-preserving, and weight by relative error. When it is not
#'   `"gaussian"`, `sigma` is a coefficient of variation rather than an SD in
#'   the property's units, and the default prior on it changes accordingly.
#' @param top,bottom Optional horizon boundaries — same as
#'   [piml_profile_fit()]. When supplied, each observation is compared to
#'   the model's depth-average over its horizon rather than to a point
#'   evaluation at the mid-depth.
#' @param prior Named list of hyperparameters for the priors, placed on the
#'   identified log coordinates (fields `log_kappa_mean`, `log_kappa_sd`,
#'   `log_mu_mean`, `log_mu_sd`, `log_y_asym_mean`, `log_y_asym_sd`,
#'   `log_y0_mean`, `log_y0_sd`, plus `sigma_scale`, the scale of the
#'   half-t(3) prior on the observation noise -- an SD in the units of
#'   `values` for `family = "gaussian"`, a coefficient of variation
#'   otherwise). Fields left out of a custom list are filled from the
#'   default (data-centred) prior; unknown field names are an error.
#'   Each is log-normal on its natural scale,
#'   which is the right family for a rate, a depth scale and a
#'   concentration, and which puts no mass on the impossible region. Note
#'   there is no prior on `y_inf`: it is a derived coordinate the profile
#'   never attains, and the data do not identify it.
#' @param start Optional starting vector. Defaults to
#'   [piml_profile_fit()]'s point-estimate theta for the MAP search.
#' @param control `optim` control list for the MAP step.
#' @param n_chains Integer, number of MCMC chains started from dispersed
#'   points around the Laplace mode. Four or more are needed for split-R-hat
#'   to mean anything; with one chain there is no between-chain variance and
#'   convergence cannot be assessed at all. Only consulted when
#'   `method = "mcmc"`.
#' @param n_iter,n_burn,thin MCMC settings. The defaults were 5000/2000,
#'   which do NOT converge on this posterior: four chains on the shipped pedon
#'   gave max split-R-hat 1.015 and min bulk ESS 361 at 6000 iterations,
#'   against 1.004 and 1113 at 20000. A default that silently fails its own
#'   diagnostic is a trap, so the default is now the converging one. Only
#'   consulted when
#'   `method = "mcmc"`.
#' @param seed Optional integer seed. Consulted by *both* methods, not
#'   only by MCMC: with `method = "laplace"` it seeds the 2000 Gaussian
#'   draws taken from the Laplace posterior, and with `method = "mcmc"`
#'   it seeds the Metropolis chain. Because every entry of the returned
#'   `summary` (and of any downstream `predict()`) is a Monte-Carlo
#'   average over those draws, leaving `seed = NULL` makes the reported
#'   posterior means, SDs and quantiles change on every call. Set it
#'   whenever you intend to quote or compare the numbers.
#' @param verbose Logical — print one progress line per 10% of MCMC
#'   iterations.
#' @return An `edaphos_piml_bayes` object with:
#' \describe{
#'   \item{method}{`"laplace"` or `"mcmc"`.}
#'   \item{map}{Named list with the MAP values of the natural
#'     parameters `(lambda0, mu, y_inf, y0)`.}
#'   \item{theta_map}{Unconstrained parameter vector at the MAP.}
#'   \item{sigma}{Observation-noise scale at the joint MAP (a posterior
#'     mode, not a summary of `draws`): an SD in the units of `values` for
#'     `family = "gaussian"`, a coefficient of variation otherwise. The
#'     posterior of sigma is the `sigma` row of `summary`.}
#'   \item{cov}{The \eqn{d \times d} posterior covariance matrix on
#'     the unconstrained scale (Laplace), or the empirical sample
#'     covariance of the MCMC chain.}
#'   \item{draws}{An M-by-d matrix of posterior samples on the
#'     unconstrained scale. For Laplace, 2000 draws are pre-sampled
#'     from \eqn{N(\text{map}, \text{cov})} for predictive
#'     convenience; for MCMC, the kept post-burn-in chain.}
#'   \item{summary}{A data frame with `mean`, `sd`, `q2.5`, `q50`,
#'     `q97.5` per parameter (natural scale: `lambda0`, `mu`,
#'     `y_inf`, `y0`).}
#'   \item{accept_rate}{MCMC acceptance rate (only for `method = "mcmc"`).}
#' }
#' @seealso [piml_profile_fit()] for the point estimate;
#'   [predict.edaphos_piml_bayes()] for posterior predictive draws.
#' @references
#' Bishop, C. M. (2006). *Pattern Recognition and Machine Learning*.
#' Springer, chapter 4.4 (Laplace approximation).
#'
#' Haario, H., Saksman, E. and Tamminen, J. (2001). An adaptive
#' Metropolis algorithm. *Bernoulli* **7**, 223–242.
#' @examples
#' depths <- c(5, 15, 30, 60, 100)
#' values <- c(25, 18, 12, 8, 6.5)
#' # The posterior summary is a Monte-Carlo average over 2000 draws from
#' # the Laplace posterior, so `seed` is required for it to be
#' # reproducible. Drop the seed and the printed means and quantiles
#' # change in the 4th significant figure on every call.
#' fit_bayes <- piml_profile_fit_bayesian(depths, values, seed = 1)
#' fit_bayes
#' summary(fit_bayes)
#'
#' # With seed = 1 and the default lognormal family this profile gives a
#' # lambda0 posterior mean of 0.0374 and a 95% credible interval of
#' # [0.01894, 0.06675] -- wider than the mean itself, so five horizons
#' # pin the decay rate down only to within a factor of about two and the
#' # point estimate alone would overstate what they buy.
#' round(subset(summary(fit_bayes), parameter == "lambda0",
#'              c("mean", "q2.5", "q97.5")), 5)
#' @export
piml_profile_fit_bayesian <- function(depths, values, y_surface = NULL,
                                        top = NULL, bottom = NULL,
                                        family = c("lognormal", "gaussian",
                                                   "gamma"),
                                        method  = c("laplace", "mcmc"),
                                        prior   = NULL,
                                        start   = NULL,
                                        control = list(maxit = 2000),
                                        n_iter  = 20000L,
                                        n_burn  = 6000L,
                                        n_chains = 4L,
                                        thin    = 1L,
                                        seed    = NULL,
                                        verbose = FALSE) {
  stopifnot(length(depths) == length(values),
            length(depths) >= 2L,
            all(is.finite(depths)), all(is.finite(values)),
            all(depths >= 0))
  method <- match.arg(method)
  family <- match.arg(family)

  default_prior <- .piml_bayes_default_prior(depths, values, y_surface,
                                             family)
  if (is.null(prior)) {
    prior <- default_prior
  } else {
    # A partial list used to leave e.g. `sigma_scale` NULL, which turned
    # the log-posterior into numeric(0) and failed deep inside optim().
    stopifnot(is.list(prior))
    pf <- attr(prior, "family")
    if (!is.null(pf) && !identical(pf, family))
      warning("`prior` was built for family = \"", pf, "\" but the fit ",
              "uses family = \"", family, "\"; its `sigma_scale` is in ",
              "the wrong units.", call. = FALSE)
    unknown <- setdiff(names(prior), names(default_prior))
    if (length(unknown) || is.null(names(prior)) ||
        !all(nzchar(names(prior)))) {
      stop("`prior` must be a named list with fields among: ",
           toString(names(default_prior)),
           if (length(unknown)) paste0("; unknown: ",
                                       toString(unknown)),
           call. = FALSE)
    }
    prior <- utils::modifyList(default_prior, prior)
  }
  if (is.null(start)) {
    start <- piml_profile_fit(depths, values, y_surface = y_surface,
                                top = top, bottom = bottom, family = family,
                                control = control)$theta
  }

  lap <- .piml_laplace_fit(depths, values, y_surface, prior, start,
                             control, top = top, bottom = bottom,
                             family = family)

  if (method == "laplace") {
    # 2000 draws for downstream predict().
    if (!is.null(seed)) set.seed(seed)
    d <- length(lap$map)
    L <- tryCatch(t(chol(lap$cov)),
                   error = function(e) t(chol(.piml_nearest_psd(lap$cov))))
    Z <- matrix(stats::rnorm(2000L * d), 2000L, d)
    draws <- sweep(Z %*% t(L), 2, lap$map, `+`)
    accept_rate <- NA_real_
    post_cov    <- lap$cov
    diag_ <- NULL
  } else {
    nlp_closure <- function(th) {
      .piml_bayes_neg_log_post(th, depths = depths, obs = values,
                                 y_surface = y_surface, sigma = NULL,
                                 prior = prior, top = top, bottom = bottom,
                                 family = family)
    }
    # Several chains from dispersed starts. One chain cannot be checked for
    # convergence: R-hat compares between-chain to within-chain variance, and
    # with M = 1 there is no between-chain term. Starts are drawn from the
    # Laplace approximation and inflated, so the chains genuinely begin apart.
    n_chains <- max(1L, as.integer(n_chains))
    L_start <- tryCatch(t(chol(lap$cov)),
                        error = function(e) t(chol(.piml_nearest_psd(lap$cov))))
    if (!is.null(seed)) set.seed(seed)
    starts <- c(list(lap$map), lapply(seq_len(n_chains - 1L), function(k)
      as.numeric(lap$map + 2 * L_start %*% stats::rnorm(length(lap$map)))))
    chains <- lapply(seq_len(n_chains), function(k) {
      .piml_mcmc_adaptive_rwm(
        neg_log_post_fn = nlp_closure,
        start           = starts[[k]],
        proposal_cov    = lap$cov,
        n_iter          = as.integer(n_iter),
        n_burn          = as.integer(n_burn),
        thin            = as.integer(thin),
        seed            = if (is.null(seed)) NULL else as.integer(seed + k - 1L),
        verbose         = verbose
      )
    })
    draws       <- do.call(rbind, lapply(chains, `[[`, "draws"))
    accept_rate <- mean(vapply(chains, `[[`, numeric(1), "accept_rate"))
    post_cov    <- stats::cov(draws)
    diag_ <- .piml_rhat_ess(lapply(chains, `[[`, "draws"))
  }

  # Natural-scale posterior summaries.
  # The last column of `draws` is log sigma, so strip it before unpacking the
  # ODE parameters, and report sigma on its natural scale alongside them.
  n_par <- ncol(draws) - 1L
  nat <- t(apply(draws, 1L, function(th) {
    p <- .piml_unpack(th[seq_len(n_par)], y_surface)
    c(lambda0 = p$lambda0, mu = p$mu, y_inf = p$y_inf, y0 = p$y0,
      kappa = p$kappa, y_asym = .piml_asymptote(p), sigma = exp(th[n_par + 1L]))
  }))
  summ <- data.frame(
    parameter = colnames(nat),
    mean      = colMeans(nat),
    sd        = apply(nat, 2L, stats::sd),
    q2.5      = apply(nat, 2L, stats::quantile, probs = 0.025),
    q50       = apply(nat, 2L, stats::quantile, probs = 0.5),
    q97.5     = apply(nat, 2L, stats::quantile, probs = 0.975),
    row.names = NULL, stringsAsFactors = FALSE
  )
  # Convergence diagnostics, on the SAMPLED coordinates. They are reported per
  # sampled parameter (log kappa, log mu, log y_asym, log y0, log sigma) rather
  # than per derived quantity, because that is where the chain actually moves;
  # they are mapped onto the summary rows that each coordinate drives.
  if (!is.null(diag_)) {
    .map_row <- c(kappa = 1L, mu = 2L, y_asym = 3L, y0 = 4L, sigma = 5L,
                  lambda0 = 1L, y_inf = 3L)
    idx <- .map_row[summ$parameter]
    summ$rhat <- ifelse(is.na(idx), NA_real_, diag_$rhat[idx])
    summ$ess  <- ifelse(is.na(idx), NA_real_, diag_$ess[idx])
  }

  out <- structure(
    list(
      method      = method,
      map         = .piml_unpack(lap$map[seq_len(length(lap$map) - 1L)],
                                 y_surface),
      theta_map   = lap$map,
      sigma       = lap$sigma,
      cov         = post_cov,
      draws       = draws,
      summary     = summ,
      accept_rate = accept_rate,
      family      = family,
      # NULL for the Laplace path, which is not a sampler and for which these
      # diagnostics are undefined.
      diagnostics = diag_,
      n_chains    = if (is.null(diag_)) NA_integer_ else as.integer(n_chains),
      # The verdict is computed once, here, and attached -- so a consumer that
      # wants to know whether to trust this object reads a field instead of
      # re-deriving a threshold rule. Five call sites re-derived it and all
      # five had the same inverted comparison.
      converged   = NA,
      conv_reasons = character(0),
      depths      = depths,
      values      = values,
      y_surface   = y_surface,
      prior       = prior
    ),
    class = "edaphos_piml_bayes"
  )
  # Computed once, on the finished object, and attached. Consumers read
  # `converged` rather than re-deriving a threshold rule -- which is how the
  # same inverted comparison came to sit in five places at once.
  if (!is.null(out$diagnostics)) {
    v <- piml_bayes_converged(out)
    out$converged    <- v$ok
    out$conv_reasons <- v$reasons
  }
  out
}

#' @export
print.edaphos_piml_bayes <- function(x, ...) {
  cat("<edaphos_piml_bayes>\n")
  cat(sprintf("  method     : %s\n", x$method))
  cat(sprintf("  n draws    : %d\n", nrow(x$draws)))
  if (!is.na(x$accept_rate)) {
    cat(sprintf("  accept rate: %.2f   chains: %d\n",
                x$accept_rate, x$n_chains))
    if (!is.null(x$diagnostics)) {
      # An acceptance rate says nothing about whether the chain crossed the
      # ridge. Split-Rhat and bulk ESS do, and a fit that fails them should
      # say so on its own face rather than in a vignette.
      # NO na.rm: on an all-NA vector it empties the argument set, and R
      # returns -Inf for max and +Inf for min -- both of which pass the test
      # below. That is how a chain with acceptance rate 0.00 printed clean.
      rh <- max(x$diagnostics$rhat)
      es <- min(x$diagnostics$ess)
      verdict <- piml_bayes_converged(x)
      cat(sprintf("  max split-Rhat: %s   min bulk ESS: %s%s\n",
                  if (is.finite(rh)) sprintf("%.3f", rh) else "undefined",
                  if (is.finite(es)) sprintf("%.0f", es) else "undefined",
                  if (isTRUE(verdict$ok)) "" else "   <-- NOT CONVERGED"))
      if (!isTRUE(verdict$ok)) {
        cat("  the posterior summary below is not trustworthy:\n")
        for (r in verdict$reasons) cat("    - ", r, "\n", sep = "")
        cat("  Increase n_iter, or use method = \"laplace\" and report it as\n",
            "  an approximation.\n", sep = "")
      }
      if (length(verdict$caveats))
        for (r in verdict$caveats) cat("  note: ", r, "\n", sep = "")
    }
  }
  # `x$sigma` is the joint MAP (a mode), not a summary of the draws: on a short
  # or skewed posterior it can sit outside the interval printed below, so it is
  # labelled as such and kept off the summary block. What sigma MEASURES depends
  # on the family -- an SD in the data's units for "gaussian", a coefficient of
  # variation (unitless) for "lognormal" and "gamma".
  fam <- x$family %||% "gaussian"
  cat(sprintf("  family     : %s (sigma = %s)\n", fam,
              if (identical(fam,
                            "gaussian")) "noise SD, in the units of `values`"
              else "noise coefficient of variation, unitless"))
  cat(sprintf("  sigma at the MAP (posterior mode, not a draw summary): %.4g\n",
              x$sigma))
  cat("  posterior summary over the draws (log coordinates back-transformed):\n")
  print(format(x$summary, digits = 4L), row.names = FALSE)
  invisible(x)
}

#' @export
summary.edaphos_piml_bayes <- function(object, ...) object$summary

# ---------------------------------------------------------------------------
# Simultaneous credible band over a whole depth curve.
#
# `apply(pred, 2, quantile)` gives a POINTWISE band: at each depth taken alone
# it covers with probability `interval`. It does not cover the whole curve with
# that probability, and a figure that draws it as a ribbon and calls it "the
# 95% posterior band for the profile" is claiming something it has not
# computed. Over a few hundred depths on a smooth curve the gap is large --
# measured on this package's own capstone fit, a nominally 95% pointwise
# ribbon contains a complete posterior curve about 80% of the time.
#
# CONSTRUCTION. The obvious sup-t form -- standardise by a location and a
# scale, take the supremum of |standardised| within each draw -- is SYMMETRIC,
# so on a skewed predictive distribution it can come out NARROWER than the
# pointwise band on one side. That is absurd for a band meant to be more
# conservative, and it is not hypothetical: the first version of this helper
# did exactly that and failed its own containment test.
#
# What is used instead calibrates a common POINTWISE LEVEL. Let u_ij be the
# empirical quantile level of draw i at depth j among all draws at that depth.
# Draw i lies entirely inside the pointwise band of level (1 - g) exactly when
#
#     min_j min(u_ij, 1 - u_ij)  >=  g / 2,
#
# so writing m_i for that minimum, the fraction of whole curves contained is
# P(m >= g/2). Setting g/2 to the (1 - interval) quantile of m makes that
# fraction equal `interval` by construction, and the band is then read off as
# ordinary pointwise quantiles at g/2 and 1 - g/2.
#
# Three properties follow, all asserted in the tests: the band is exact on the
# draws rather than asymptotic; it is asymmetric wherever the posterior is,
# because it is built from quantiles; and it always contains the pointwise
# band, since g/2 <= (1 - interval)/2. With a single depth m_i reduces to
# min(u_i, 1 - u_i) and the calibrated level is the nominal one, so the band
# collapses exactly onto the pointwise interval.
#
# Reference: Montiel Olea & Plagborg-Moller (2019), Journal of Applied
# Econometrics 34, 1-17.
# ---------------------------------------------------------------------------
.piml_supt_band <- function(pred, interval) {
  n <- nrow(pred)
  # Empirical quantile level of every draw at every depth. The 0.5 shift
  # centres a draw within its rank step, so the extreme draws are not assigned
  # levels of exactly 0 and 1.
  u <- apply(pred, 2L, function(col)
    (rank(col, ties.method = "average") - 0.5) / n)
  if (is.null(dim(u))) u <- matrix(u, nrow = n)
  m <- apply(pmin(u, 1 - u), 1L, min)
  half <- unname(stats::quantile(m, probs = 1 - interval, na.rm = TRUE,
                                 type = 1))
  # A calibrated level above the nominal one would make the band NARROWER
  # than pointwise, which this construction must never do.
  half <- min(half, (1 - interval) / 2)
  list(half_level = half,
       lower = apply(pred, 2L, stats::quantile, probs = half, na.rm = TRUE),
       upper = apply(pred, 2L, stats::quantile, probs = 1 - half, na.rm = TRUE))
}


#' Posterior predictive distribution of a Bayesian Pillar 2 fit
#'
#' Propagates the full posterior over ODE parameters through the
#' forward model to produce posterior-predictive draws of
#' \eqn{y(z)} at user-supplied depths.
#'
#' @param object An `edaphos_piml_bayes` returned by
#'   [piml_profile_fit_bayesian()].
#' @param newdepths Numeric vector of depths at which to evaluate the
#'   predictive posterior.
#' @param n_draws Integer — number of posterior draws to propagate.
#'   Defaults to `min(500, nrow(object$draws))`.
#' @param interval Optional numeric scalar in `(0, 1)`. When given,
#'   returns a tidy `data.frame` with `mean`, `sd`, `lower`, `upper`
#'   per depth (symmetric central credible interval). When `NULL`
#'   (default), returns the full `n_draws`-by-length(newdepths) matrix
#'   of predictive draws.
#' @param include_obs_noise Logical — if `TRUE`, observation noise from
#'   the family the model was fitted with (Gaussian `N(0, sigma^2)`, or
#'   mean-preserving lognormal / gamma noise with coefficient of
#'   variation `sigma`), using each draw's own `sigma`, is added to
#'   every predictive draw so the
#'   interval represents the predictive distribution of a *future
#'   observation*. If `FALSE` (default), the interval represents the
#'   uncertainty on the *mean function* \eqn{g(z; \theta)} alone.
#' @param seed Optional integer seed for the sub-sampling of draws.
#'   Every returned number is a Monte-Carlo summary over the sub-sample,
#'   so without a seed the `mean`, `sd`, `lower` and `upper` columns
#'   move between calls. Note that this seed only controls *which*
#'   posterior draws are propagated — reproducing a result end-to-end
#'   also requires seeding [piml_profile_fit_bayesian()] itself.
#' @param ... Unused; present for S3 `predict` generic compatibility.
#' @return Either a matrix (when `interval` is NULL) or a data frame with
#'   columns `depth`, `mean`, `sd`, `lower`, `upper`, `lower_sim` and
#'   `upper_sim`.
#'
#'   `lower`/`upper` are POINTWISE: each depth taken alone is covered with
#'   probability `interval`. `lower_sim`/`upper_sim` are SIMULTANEOUS -- the
#'   sup-t band of Montiel Olea and Plagborg-Moller (2019), which covers the
#'   whole curve with that probability. Over a few hundred depths the two
#'   differ substantially, and a ribbon drawn from the pointwise pair and
#'   described as a band for the profile overstates its coverage. The
#'   calibrated one-sided level behind the simultaneous pair is on
#'   `attr(out, "supt_level")`; it is at most `(1 - interval) / 2`, so the
#'   simultaneous band always contains the pointwise one.
#' @examples
#' depths <- c(5, 15, 30, 60, 100)
#' values <- c(25, 18, 12, 8, 6.5)
#' # BOTH seeds are needed for a reproducible interval: one for the 2000
#' # posterior draws, one for the 500 of them that predict() propagates.
#' fit <- piml_profile_fit_bayesian(depths, values, seed = 1)
#' predict(fit, newdepths = c(10, 20, 40, 80), interval = 0.95, seed = 1)
#'
#' # At depth 10 that prints mean 20.60 with a 95% interval of
#' # [19.21, 21.08] for the mean function. `include_obs_noise = TRUE`
#' # gives [19.32, 21.29], the interval for a single future observation
#' # rather than for the mean function: wider (1.97 against 1.86 g/kg),
#' # though not nested in the first, because the default lognormal noise
#' # is right-skewed while the mean-function posterior is left-skewed:
#' predict(fit, newdepths = 10, interval = 0.95, seed = 1,
#'         include_obs_noise = TRUE)
#' @export
predict.edaphos_piml_bayes <- function(object, newdepths,
                                          n_draws = NULL,
                                          interval = NULL,
                                          include_obs_noise = FALSE,
                                          seed = NULL, ...) {
  stopifnot(inherits(object, "edaphos_piml_bayes"),
            is.numeric(newdepths), all(newdepths >= 0))
  if (!is.null(seed)) set.seed(seed)
  total   <- nrow(object$draws)
  n_draws <- if (is.null(n_draws)) min(500L, total) else
    as.integer(min(n_draws, total))
  ix <- sample(seq_len(total), n_draws, replace = FALSE)

  pred <- matrix(NA_real_, nrow = n_draws, ncol = length(newdepths))
  for (m in seq_len(n_draws)) {
    th <- object$draws[ix[m], ]
    params <- .piml_unpack(th[seq_len(length(th) - 1L)], object$y_surface)
    yhat <- tryCatch(piml_profile_predict(params, newdepths),
                      error = function(e) rep(NA_real_, length(newdepths)))
    pred[m, ] <- yhat
  }
  if (isTRUE(include_obs_noise)) {
    # Per-draw noise scale: sigma is a sampled parameter, so its uncertainty
    # belongs in the predictive interval rather than being fixed at one value.
    # And the noise must be drawn from the family the model was FITTED with --
    # adding Gaussian noise to a gamma fit would put predictive mass below
    # zero, which is the defect the family argument exists to remove.
    sd_draw <- exp(object$draws[ix, ncol(object$draws)])
    fam <- object$family %||% "gaussian"
    if (identical(fam, "gaussian")) {
      pred <- pred + matrix(stats::rnorm(length(pred),
                                         sd = rep(sd_draw, ncol(pred))),
                            nrow = nrow(pred), ncol = ncol(pred))
    } else {
      cv <- rep(sd_draw, ncol(pred))
      pred <- if (identical(fam, "gamma")) {
        matrix(stats::rgamma(length(pred), shape = 1 / cv^2,
                             rate = 1 / (cv^2 * pmax(as.numeric(pred), 1e-12))),
               nrow(pred), ncol(pred))
      } else {
        s2 <- log1p(cv^2)
        matrix(stats::rlnorm(length(pred),
                             meanlog = log(pmax(as.numeric(pred),
                                                1e-12)) - s2 / 2,
                             sdlog = sqrt(s2)), nrow(pred), ncol(pred))
      }
    }
  }

  if (is.null(interval)) return(pred)
  stopifnot(is.numeric(interval), length(interval) == 1L,
            interval > 0, interval < 1)
  alpha <- (1 - interval) / 2
  out <- data.frame(
    depth = newdepths,
    mean  = colMeans(pred, na.rm = TRUE),
    sd    = apply(pred, 2L, stats::sd, na.rm = TRUE),
    lower = apply(pred, 2L, stats::quantile, probs = alpha,
                   na.rm = TRUE),
    upper = apply(pred, 2L, stats::quantile, probs = 1 - alpha,
                   na.rm = TRUE),
    row.names = NULL, stringsAsFactors = FALSE
  )
  # The pointwise columns above cover each depth SEPARATELY. A ribbon drawn
  # from them over a whole profile is not a band for the profile, so the
  # simultaneous version travels alongside rather than being offered as an
  # option a caller has to know to ask for.
  band <- .piml_supt_band(pred, interval)
  out$lower_sim <- band$lower
  out$upper_sim <- band$upper
  attr(out, "supt_level") <- band$half_level
  attr(out, "interval") <- interval
  out
}
