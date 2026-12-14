# Pillar 7 -- Bayesian hierarchical spatial models.
#
# Model
# -----
# For a response vector y at n geographically located sites we assume
#
#     y_i = x_i' beta + w_i + eps_i,      eps_i ~ N(0, tau^2)
#     w   ~ N_n(0, sigma^2 * R(phi))       latent spatial GP
#     R_{ij}(phi) = exp(-phi * d_ij)        exponential correlation
#
# Priors
#     beta  ~ N_p(0, prior_var_beta * I_p)
#     sigma^2, tau^2  ~ InverseGamma(a_prior, b_prior)
#     phi: fixed at a profile-likelihood estimate (empirical Bayes).
#     Treating phi as a hyperparameter via profile-MLE keeps every
#     posterior update closed-form and avoids slow Metropolis steps
#     -- the same strategy used by the "inla" family of approximations
#     (Rue, Martino and Chopin 2009) for the spatial hyperparameter.
#
# Gibbs sampler
# -------------
# Conjugate updates each iteration:
#   beta  | . ~ N( mu_beta, Sigma_beta )
#   sigma^2 | . ~ IG( a + n/2, b + (1/2) w' R^-1 w )
#   tau^2   | . ~ IG( a + n/2, b + (1/2) (y - X beta - w)' (y - X beta - w) )
#   w     | . ~ N( mu_w, Sigma_w )
#
# where mu_w = sigma^2 R * (sigma^2 R + tau^2 I)^-1 (y - X beta) and
# Sigma_w is the Woodbury-reduced form.  For scalability we use the
# profile-MLE of phi from `stats::optimise` over a user-supplied
# bracket.
#
# Posterior output is packaged as an `edaphos_bhs` S3 object with
# MCMC draws over beta, sigma^2, tau^2, plus `predict()` for Bayesian
# kriging and `as_edaphos_posterior()` for v1.6.0 integration.
#
# Alternative backends
# --------------------
#   backend = "gibbs"   : this pure-R Gibbs sampler (default).
#   backend = "rcpp"    : the same sampler with an RcppArmadillo inner
#                          loop; same draws, same fields.
#   backend = "spBayes" : dispatches to `spBayes::spLM` when the
#                          Suggests-only package is installed --
#                          the full Bayesian spatial linear model,
#                          with phi sampled rather than fixed at its
#                          profile MLE. predict() delegates to
#                          spBayes::spPredict(), so phi uncertainty
#                          reaches the predictive interval.
# (An earlier version of this list offered backend = "stan"; match.arg()
# never accepted it.)
#
# References
# ----------
# Finley, A. O., Banerjee, S. and Carlin, B. P. (2007).  spBayes: an
#   R package for univariate and multivariate hierarchical point-
#   referenced spatial models.  Journal of Statistical Software 19(4).
# Rue, H., Martino, S. and Chopin, N. (2009).  Approximate Bayesian
#   inference for latent Gaussian models using integrated nested
#   Laplace approximations.  JRSS B 71, 319-392.
# Poggio, L. et al. (2021).  SoilGrids 2.0.  SOIL 7, 217-240.

#' Fit a Bayesian hierarchical spatial linear model (Pillar 7)
#'
#' Fits a Bayesian
#' spatial linear model `y_i = x_i' beta + w_i + eps_i` with a latent
#' exponential-correlation Gaussian process on the residual field
#' and returns full posterior draws.
#'
#' @param data A data frame with the response + covariates + spatial
#'   coordinates.
#' @param formula A `response ~ covariates` formula.
#' @param coords Character length-2 (default `c("lon", "lat")`) giving
#'   the coordinate columns.
#' @param backend One of `"gibbs"` (pure-R Gibbs sampler, default, no
#'   external deps), `"rcpp"` (the same sampler with an RcppArmadillo inner
#'   loop), or `"spBayes"` (dispatches to `spBayes::spLM` when available).
#'
#'   All three support [predict.edaphos_bhs()], [as_edaphos_posterior()] and
#'   [al_query_bhs()]. They differ in how `phi` is handled: `"gibbs"` and
#'   `"rcpp"` fix it at the profile MLE (`phi_method = "profile-MLE"`), while
#'   `"spBayes"` samples it, reports its posterior median as `phi_hat`
#'   (`phi_method = "posterior median"`), and predicts through
#'   `spBayes::spPredict()` so that the uncertainty in `phi` reaches the
#'   predictive interval.
#' @param nmcmc Integer; number of MCMC iterations.  Default `2000L`.
#' @param burn Integer; burn-in to discard.  Default `nmcmc %/% 2`.
#' @param thin Integer; keep every `thin`-th post-burn draw.  Default `1L`.
#' @param prior_var_beta Numeric; Gaussian prior variance on `beta`.
#' @param prior_ig_a,prior_ig_b Shape and scale of the inverse-Gamma
#'   priors on `sigma^2` and `tau^2`.
#' @param phi_range Numeric length-2; bracket for the profile-MLE of the GP
#'   rate parameter `phi`.  Default `NULL`, meaning **derive it from the data**
#'   as `c(3 / max(dist), 3 / min(dist))`.  `phi` is a **rate**, entering the
#'   correlation as \eqn{\rho(d) = \exp(-\phi d)}, so its units are 1/distance
#'   and a fixed constant cannot suit both a 750 m grid and a 2,000 km biome --
#'   which is why the previous default of `c(0.01, 10)` decided the answer on
#'   both.
#'
#'   The derived endpoints are the two places where `phi` stops being
#'   identifiable: at the upper end the practical range `3 / phi` is shorter
#'   than the closest pair of observations, so the correlation has decayed to
#'   nothing between any two of them and the field is a nugget; at the lower
#'   end the range exceeds the domain, so the field is constant across it and
#'   confounded with the intercept.  Landing on an endpoint is then a
#'   statement about the data rather than about the bracket, and `bhs_fit()`
#'   warns and records it in `phi_railed` / `phi_rail_edge`.  Supply a bracket
#'   explicitly to override; `phi_range_source` on the returned object records
#'   which happened.
#' @param seed Optional RNG seed.
#' @param verbose Logical.
#' @return An `edaphos_bhs` S3 object. Among its fields, `phi_hat` is the
#'   profile-MLE of the rate (the posterior median for `backend =
#'   "spBayes"`; `phi_method` names which), and `phi_railed` /
#'   `phi_rail_edge` record whether that MLE landed on an endpoint of
#'   `phi_range` and which one (`NA` for `"spBayes"`, where phi is sampled
#'   and nothing is optimised).
#'   The warning alone is not enough: a downstream script that reads
#'   `phi_hat` or the spatial variance fraction needs to branch on whether
#'   the data or the bracket produced them. `spatial` carries
#'   `spatial_share`, its complement `nugget_sill_ratio`, the practical
#'   range `3 / phi`, the nearest-neighbour `min_spacing`, and
#'   `range_below_spacing` -- TRUE when the correlation has decayed to 0.05
#'   inside the closest pair of observations, in which case the latent field
#'   and the nugget are the same white noise and the share is not
#'   interpretable.
#'
#' @references
#' Banerjee, S., Carlin, B. P. and Gelfand, A. E. (2014). *Hierarchical
#' Modeling and Analysis for Spatial Data*, 2nd edition. Chapman and
#' Hall/CRC, Boca Raton. \doi{10.1201/b17115}
#'
#' Rue, H., Martino, S. and Chopin, N. (2009). Approximate Bayesian
#' inference for latent Gaussian models by using integrated nested
#' Laplace approximations. *Journal of the Royal Statistical Society:
#' Series B* **71**, 319-392. \doi{10.1111/j.1467-9868.2008.00700.x}
#'
#' Cressie, N. and Wikle, C. K. (2011). *Statistics for Spatio-Temporal
#' Data*. Wiley, Hoboken.
#' @examples
#' \donttest{
#' data(br_cerrado)
#'
#' # A contiguous 13 x 13 block of the Cerrado grid: 169 sites, 0.0080 deg
#' # apart in longitude and 0.0068 in latitude.  bhs_fit() wants the
#' # coordinates under lon / lat.
#' ux  <- sort(unique(br_cerrado$x)); uy <- sort(unique(br_cerrado$y))
#' blk <- br_cerrado[br_cerrado$x %in% ux[10:22] &
#'                   br_cerrado$y %in% uy[10:22], ]
#' names(blk)[names(blk) == "x"] <- "lon"
#' names(blk)[names(blk) == "y"] <- "lat"
#'
#' # phi is a RATE: it enters the correlation as exp(-phi * d), so 3 / phi is
#' # a practical correlation range in the units of `coords` -- degrees here.
#' #
#' # The likelihood on this block keeps improving as the range shrinks, so
#' # whatever you cap phi at is what you get back. That is why a CONSTANT
#' # bracket cannot be a sensible default: it decides the answer. The default
#' # is now derived from the data, and its upper end is the closest pair of
#' # observations -- the point past which the correlation has decayed to
#' # nothing between any two of them, so there is nothing left to estimate.
#' fit_auto  <- bhs_fit(blk, soc ~ elev + slope, nmcmc = 600L, seed = 1L)
#' fit_wide  <- bhs_fit(blk, soc ~ elev + slope, nmcmc = 600L, seed = 1L,
#'                      phi_range = c(0.1, 2000))
#' fit_huge  <- bhs_fit(blk, soc ~ elev + slope, nmcmc = 600L, seed = 1L,
#'                      phi_range = c(0.1, 1e5))
#' fit_auto
#'
#' # That is not a cosmetic complaint.  Under the two hand-picked brackets the
#' # spatial share of the residual variance, sigma^2 / (sigma^2 + tau^2),
#' # comes out around 0.89 -- the same data and formula reporting a strong
#' # latent field, on a correlation range far shorter than the grid spacing.
#' # The derived bracket stops at the spacing and the share falls to about
#' # 0.04, which is the honest reading: this block is nearly all nugget.
#' round(c(phi_auto = fit_auto$phi_hat, phi_wide = fit_wide$phi_hat,
#'         phi_huge = fit_huge$phi_hat,
#'         share_auto = fit_auto$spatial$spatial_share,
#'         share_wide = fit_wide$spatial$spatial_share,
#'         share_huge = fit_huge$spatial$spatial_share), 4)
#'
#' # All three still rail, and that is now informative rather than arbitrary:
#' # `$phi_range_source` says whether the bracket was derived or supplied, and
#' # `$range_below_spacing` says whether the fitted range survived to the
#' # closest pair. Only the hand-picked ones fail that test.
#' vapply(list(fit_auto, fit_wide, fit_huge),
#'        function(f) f$spatial$range_below_spacing, logical(1))
#'
#' # The tie-breaker is not the likelihood, it is the geometry.  At
#' # phi = 2000 the correlation between the two CLOSEST sites in the block
#' # is 1e-06: exp(-phi * d) has decayed to nothing well inside one grid
#' # cell, so w and eps are the same white noise and their split is
#' # arbitrary.  An "89% spatial" fit whose practical range (3 / phi, where
#' # the correlation has fallen to 0.05) is 0.0015 degrees -- about 165 m --
#' # on a 750 m grid is reporting a nugget under another name.
#' d <- as.matrix(dist(as.matrix(blk[, c("lon", "lat")])))
#' round(c(practical_range_deg = 3 / fit_wide$phi_hat,
#'         min_spacing = min(d[d > 0]),
#'         corr_at_min_spacing = exp(-fit_wide$phi_hat * min(d[d > 0]))), 6)
#'
#' # Which is also why the beta posterior sits on top of OLS: with the
#' # correlation matrix effectively the identity, generalised least squares
#' # has nothing to weight.  Both slopes agree to well under a third of a
#' # posterior sd.
#' o <- lm(soc ~ elev + slope, data = blk)
#' round(rbind(bhs = colMeans(fit_wide$beta_draws), ols = coef(o),
#'             post_sd = apply(fit_wide$beta_draws, 2L, sd)), 4)
#'
#' # `nmcmc` is the raw chain; `burn` (half of it by default) and `thin`
#' # decide how much survives, and every downstream interval -- including
#' # predict()'s -- is built from those kept draws alone.
#' c(nmcmc = fit_wide$nmcmc, burn = fit_wide$burn,
#'   kept = nrow(fit_wide$beta_draws))
#' }
#' @export
bhs_fit <- function(data, formula, coords = c("lon", "lat"),
                      backend = c("gibbs", "rcpp", "spBayes"),
                      nmcmc = 2000L, burn = NULL, thin = 1L,
                      prior_var_beta = 1e3,
                      prior_ig_a = 2, prior_ig_b = 1,
                      phi_range = NULL,
                      seed = NULL, verbose = FALSE) {
  backend <- match.arg(backend)
  # `phi_range` is derived from the data geometry unless the caller names one.
  # A fixed constant bracket cannot be right for both a 750 m demonstration
  # grid and a 2,000 km biome, and when the profile-MLE lands on an endpoint
  # it is the constant, not the data, that produced the answer. Deriving it
  # makes the endpoints mean something:
  #
  #   upper end  phi = 3 / (closest pair)  -- a practical range shorter than
  #              the smallest separation has decayed to nothing between any
  #              two observations, so the field is a nugget;
  #   lower end  phi = 3 / (domain diameter) -- a range longer than the domain
  #              is constant across it, so the field is confounded with the
  #              intercept.
  #
  # Railing at either end is then a statement about the data rather than about
  # the bracket, and `phi_railed` says which.
  .phi_range_from_data <- function(S) {
    d <- stats::dist(S)
    d <- d[d > 0]
    if (!length(d)) return(c(0.01, 10))
    c(3 / max(d), 3 / min(d))
  }
  .assert_type(is.data.frame(data), "data", "a data frame",
                  paste0("an object of class '", class(data)[1L], "'"),
                  hint = "Convert with `as.data.frame(your_object)`.")
  .assert_type(inherits(formula, "formula"), "formula",
                  "a formula", class(formula)[1L],
                  hint = "Use the standard `response ~ x1 + x2 + ...` form.")
  .assert_type(is.character(coords) && length(coords) == 2L,
                  "coords", "a length-2 character vector",
                  paste0(class(coords)[1L], " of length ", length(coords)),
                  hint = paste0("e.g. `c(\"lon\", \"lat\")` matching column",
                                " names in `data`."))
  .assert_coords(data, coords)
  if (is.null(burn)) burn <- nmcmc %/% 2L
  if (!(burn >= 0L && burn < nmcmc && thin >= 1L)) {
    .stopf("MCMC schedule invalid: burn=%d, nmcmc=%d, thin=%d.",
            burn, nmcmc, thin,
            hint = "Need 0 <= burn < nmcmc and thin >= 1.")
  }

  # Build the model matrix and coordinate matrix.  Use an internal
  # integer row-id column to avoid the frequent dplyr-style rowname
  # reset bug that breaks `data[as.integer(rownames(mf)), ]`.
  data_ <- data
  data_$.row_id <- seq_len(nrow(data_))
  mf <- stats::model.frame(stats::update(formula, ~ . + .row_id),
                             data_, na.action = stats::na.omit)
  # Additionally require coord columns to be present and finite.
  coord_df <- data_[mf$.row_id, coords, drop = FALSE]
  keep_coord <- stats::complete.cases(coord_df) &
                  apply(coord_df, 1L, function(r) all(is.finite(r)))
  mf       <- mf[keep_coord, , drop = FALSE]
  coord_df <- coord_df[keep_coord, , drop = FALSE]
  if (nrow(mf) < nrow(data_)) {
    message("[bhs_fit] dropped ", nrow(data_) - nrow(mf),
             " rows with NAs in the model frame / coords.")
  }
  # Rows of `data` that survived both filters. The spBayes branch hands
  # `data` back to spLM(), which re-evaluates the formula on whatever it is
  # given, so it must get exactly these rows -- the same ones `S` describes.
  rows_kept <- mf$.row_id
  mf$.row_id <- NULL
  y <- stats::model.response(mf)
  X <- stats::model.matrix(formula, mf)
  S <- as.matrix(coord_df)
  n  <- length(y); p <- ncol(X)
  # The data checks come FIRST. Deriving the bracket before them meant that on
  # a degenerate input -- too few rows, or coincident coordinates, where
  # max(dist) == min(dist) -- the bracket came out empty and its stopifnot
  # fired instead of the specific error the caller needed to see.
  if (n < p + 5L) stop("Too few complete rows for BHS.", call. = FALSE)
  phi_range_source <- if (is.null(phi_range)) "derived from the data" else "supplied"
  if (is.null(phi_range)) phi_range <- .phi_range_from_data(S)
  if (!is.numeric(phi_range) || length(phi_range) != 2L ||
      !all(is.finite(phi_range)) || phi_range[1L] <= 0 ||
      phi_range[2L] <= phi_range[1L])
    stop("`phi_range` must be two increasing positive numbers. ",
         if (identical(phi_range_source, "derived from the data"))
           paste0("The bracket derived from the coordinates was degenerate, ",
                  "which happens when every pair of sites is the same ",
                  "distance apart (or there is only one distinct pair): ",
                  "there is then no range of correlation scales for the data ",
                  "to distinguish. Supply `phi_range` explicitly to override.")
         else "", call. = FALSE)

  # Reject a rank-deficient design before the sampler starts.
  #
  # The Gibbs chain seeds beta from stats::lm.fit(), which returns NA for
  # aliased columns.  That NA reaches the inverse-gamma rate parameters, so
  # rgamma() warns "NAs produced" and returns NaN, and the next iteration dies
  # inside chol() with "the leading minor of order 1 is not positive" -- a
  # message that tells the caller nothing about the actual problem, which is a
  # constant or collinear covariate.  Name the offending columns instead.
  qr_X <- qr(X)
  if (qr_X$rank < p) {
    aliased <- colnames(X)[is.na(stats::lm.fit(X, y)$coefficients)]
    if (!length(aliased))
      aliased <- setdiff(colnames(X),
                         colnames(X)[qr_X$pivot[seq_len(qr_X$rank)]])
    .stopf(paste("design matrix is rank-deficient: rank %d for %d columns.",
                 "Aliased column(s): %s."),
           qr_X$rank, p, toString(aliased),
           hint = paste("A covariate is constant or an exact linear",
                        "combination of the others. Drop it, or check for a",
                        "factor level that no retained row uses."))
  }

  if (!is.null(seed)) set.seed(seed)

  if (backend == "spBayes") {
    if (!requireNamespace("spBayes", quietly = TRUE))
      stop("Install `spBayes` to use backend = 'spBayes'.", call. = FALSE)
    # Dispatch to spBayes::spLM
    # `data` filtered to the rows kept above. Passing the unfiltered frame
    # with the filtered `coords` gave spLM() a response and a coordinate
    # matrix of different lengths whenever a row had been dropped.
    fit <- spBayes::spLM(
      formula = formula, data = data[rows_kept, , drop = FALSE], coords = S,
      starting = list(beta = rep(0, p), phi = mean(phi_range),
                       sigma.sq = 1, tau.sq = 0.5),
      tuning   = list(phi = 0.1, sigma.sq = 0.1, tau.sq = 0.1),
      priors   = list(
        beta.Norm       = list(rep(0, p), diag(prior_var_beta, p)),
        phi.Unif        = phi_range,
        sigma.sq.IG     = c(prior_ig_a, prior_ig_b),
        tau.sq.IG       = c(prior_ig_a, prior_ig_b)
      ),
      cov.model = "exponential",
      n.samples = nmcmc, verbose = verbose
    )
    fit_sp <- spBayes::spRecover(fit, start = burn + 1L, thin = thin,
                                 verbose = FALSE)
    beta_draws  <- as.matrix(fit_sp$p.beta.recover.samples)
    colnames(beta_draws) <- colnames(X)
    theta_draws <- as.matrix(fit_sp$p.theta.recover.samples)
    sigma2_d <- as.numeric(theta_draws[, "sigma.sq"])
    tau2_d   <- as.numeric(theta_draws[, "tau.sq"])
    phi_d    <- as.numeric(theta_draws[, "phi"])

    # THE SAME FIELDS AS THE OTHER BACKENDS, SO THE SAME METHODS WORK.
    #
    # This branch used to return draws and nothing else: no w_post_mean, no
    # phi_hat, no nmcmc/burn/thin. predict() refused it, al_query_bhs()
    # refused it, and as_edaphos_posterior() crashed inside sweep() on a NULL
    # w_post_mean with a message naming none of that -- while README, NEWS and
    # ?bhs_fit presented spBayes as an equal peer. The draws needed were here
    # all along: spRecover() returns the latent field per draw, and phi is
    # sampled rather than fixed.
    #
    # phi_hat is the POSTERIOR MEDIAN of phi on this backend, not the profile
    # MLE the gibbs and rcpp backends condition on, and phi_method says so.
    # phi is sampled here, so "railed" against the bracket -- a property of an
    # optimiser -- does not apply; phi_railed is NA rather than FALSE.
    phi_hat <- stats::median(phi_d)
    out <- structure(list(
      backend      = "spBayes",
      beta_draws   = beta_draws,
      sigma2_draws = sigma2_d,
      tau2_draws   = tau2_d,
      phi_draws    = phi_d,
      phi_hat      = phi_hat,
      phi_method   = "posterior median",
      spatial      = .bhs_spatial_summary(sigma2_d, tau2_d, phi_hat, S),
      phi_range    = phi_range,
      phi_range_source = phi_range_source,
      phi_railed   = NA,
      phi_rail_edge = NA_character_,
      w_post_mean  = rowMeans(fit_sp$p.w.recover.samples),
      X = X, y = y, coords = S,
      formula = formula,
      nmcmc = nmcmc, burn = burn, thin = thin,
      prior_var_beta = prior_var_beta,
      prior_ig_a = prior_ig_a, prior_ig_b = prior_ig_b,
      raw = fit_sp
    ), class = "edaphos_bhs")
    return(out)
  }

  # ---- Pure-R Gibbs sampler -------------------------------------------
  # Pre-compute distance matrix
  D <- as.matrix(stats::dist(S))

  # Profile log-likelihood for phi (integrating beta, sigma^2 out
  # analytically under flat priors).
  neg_loglik_phi <- function(phi) {
    R <- exp(-phi * D)
    diag(R) <- diag(R) + 1e-8  # nugget for numerical stability
    Rinv <- tryCatch(solve(R), error = function(e) return(NULL))
    if (is.null(Rinv)) return(1e10)
    XtRinvX <- crossprod(X, Rinv %*% X)
    XtRinvy <- crossprod(X, Rinv %*% y)
    beta_hat <- solve(XtRinvX, XtRinvy)
    resid <- as.numeric(y - X %*% beta_hat)
    RSS  <- as.numeric(crossprod(resid, Rinv %*% resid))
    sigma2_hat <- RSS / (n - p)
    ldet <- determinant(R, logarithm = TRUE)$modulus
    as.numeric(
      0.5 * ldet + 0.5 * (n - p) * log(sigma2_hat) +
        0.5 * determinant(XtRinvX, logarithm = TRUE)$modulus
    )
  }
  phi_hat <- tryCatch(
    stats::optimise(neg_loglik_phi,
                      interval = phi_range)$minimum,
    error = function(e) mean(phi_range)
  )
  # The profile MLE is only meaningful if it is interior to the
  # bracket.  When it lands on an endpoint the likelihood is still
  # climbing and `phi_range` -- not the data -- is what determined the
  # answer.  This is not cosmetic: on a bracket that is too narrow the
  # implied sigma^2 / (sigma^2 + tau^2) can differ by an order of
  # magnitude from its value at the true optimum, which silently
  # reverses the conclusion about whether any spatial structure is
  # present.  phi is a *rate* with units of 1/distance, so the usable
  # bracket depends on the units of `coords` (degrees, metres, km).
  # The tolerance is RELATIVE to the bracket width, floored at twice the
  # absolute tolerance stats::optimise() works to (its default,
  # .Machine$double.eps^0.25): a boundary optimum comes back up to about
  # two-thirds of that from the endpoint, so nothing finer can be resolved.
  # It used to be 1e-3 * max(1, width), i.e. an absolute 1e-3 for any bracket
  # narrower than 1 -- which, for coordinates in metres (phi ~ 1e-3), covered
  # most of the bracket and flagged an interior optimum as railed. Brackets
  # of width >= 1 get the same tolerance as before.
  tol <- max(1e-3 * diff(range(phi_range)), 2 * .Machine$double.eps^0.25)
  # Recorded on the object, not only warned about: a caller that reads
  # `phi_hat` or the spatial variance fraction needs to know programmatically
  # whether the data or the bracket produced it, and a warning is not
  # something a downstream script can branch on.
  phi_railed <- isTRUE(abs(phi_hat - phi_range[1L]) < tol) ||
                isTRUE(abs(phi_hat - phi_range[2L]) < tol)
  phi_rail_edge <- if (!phi_railed) NA_character_ else
    if (abs(phi_hat - phi_range[1L]) < tol) "lower" else "upper"
  if (phi_railed) {
    edge <- phi_rail_edge
    # What railing MEANS depends on where the bracket came from. Against a
    # supplied bracket it is an artefact and widening is the fix. Against the
    # derived one the endpoints are the limits of identifiability, so widening
    # is meaningless -- past the closest pair there is nothing left to
    # estimate, and past the domain diameter the field is a constant.
    advice <- if (identical(phi_range_source, "supplied")) {
      paste0("Widen phi_range and refit; the spatial variance fraction is not",
             " trustworthy until phi is interior.")
    } else if (identical(edge, "upper")) {
      paste("The bracket is derived from the data, and its upper end is the",
            "closest pair of sites: a practical range shorter than that has",
            "decayed to nothing between any two observations, so this survey",
            "cannot distinguish the field from a nugget. Widening the bracket",
            "would not help; a denser survey would.")
    } else {
      paste("The bracket is derived from the data, and its lower end is the",
            "domain diameter: a range longer than that is constant across the",
            "study area and confounded with the intercept. Widening the",
            "bracket would not help; the spatial term is not separately",
            "identified on this extent.")
    }
    warning(sprintf(paste(
      "bhs_fit(): the profile-MLE of phi (%.4g) is at the %s end of",
      "phi_range = c(%.4g, %.4g), %s. %s",
      "phi is a rate (1/distance) in the units of `coords`."),
      phi_hat, edge, phi_range[1L], phi_range[2L], phi_range_source, advice),
      call. = FALSE)
  }
  if (verbose) message(sprintf("[bhs_fit] profile-MLE phi = %.4f", phi_hat))

  # Gibbs sampler conditional on phi_hat
  R <- exp(-phi_hat * D)
  diag(R) <- diag(R) + 1e-8
  Rinv <- solve(R)

  # RcppArmadillo fast path -- a self-contained C++ Gibbs sweep. Under one
  # seed it reproduces the triangular-solve R path draw for draw (measured
  # agreement ~1e-15; tests/testthat/test-pillar7-bhs-rcpp.R holds it to
  # 1e-8), so the backends differ in wall time only.
  if (backend == "rcpp") {
    out_rcpp <- bhs_gibbs_rcpp(
      y, X, Rinv, as.integer(nmcmc), as.integer(burn),
      as.integer(thin), prior_var_beta, prior_ig_a, prior_ig_b,
      seed_ = if (is.null(seed)) NULL else as.numeric(seed)
    )
    beta_kept <- out_rcpp$beta_draws
    colnames(beta_kept) <- colnames(X)
    out <- structure(list(
      backend      = "rcpp",
      beta_draws   = beta_kept,
      sigma2_draws = as.numeric(out_rcpp$sigma2_draws),
      tau2_draws   = as.numeric(out_rcpp$tau2_draws),
      phi_hat      = phi_hat,
      phi_method   = "profile-MLE",
      spatial      = .bhs_spatial_summary(out_rcpp$sigma2_draws,
                                          out_rcpp$tau2_draws, phi_hat, S),
      phi_range    = phi_range,
      phi_range_source = phi_range_source,
      phi_railed   = phi_railed,
      phi_rail_edge = phi_rail_edge,
      w_post_mean  = as.numeric(out_rcpp$w_post_mean),
      X = X, y = y, coords = S,
      formula = formula,
      nmcmc = nmcmc, burn = burn, thin = thin,
      prior_var_beta = prior_var_beta,
      prior_ig_a = prior_ig_a, prior_ig_b = prior_ig_b
    ), class = "edaphos_bhs")
    return(out)
  }

  beta_draws <- matrix(NA_real_, nmcmc, p,
                        dimnames = list(NULL, colnames(X)))
  sigma2_draws <- numeric(nmcmc)
  tau2_draws   <- numeric(nmcmc)
  w_mean       <- numeric(n)   # running mean of latent w for predictions

  # Initial values
  beta <- as.numeric(stats::lm.fit(X, y)$coefficients)
  sigma2 <- stats::var(y) / 2
  tau2   <- stats::var(y) / 2
  w_cur  <- rep(0, n)

  prior_prec <- 1 / prior_var_beta

  # Robust Cholesky with jitter
  .chol_jitter <- function(M, tries = 8L) {
    jit <- 0
    for (k in seq_len(tries)) {
      L <- tryCatch(chol(M + diag(jit, nrow(M))),
                     error = function(e) NULL)
      if (!is.null(L)) return(L)
      jit <- if (jit == 0) 1e-8 else jit * 10
    }
    # Final fallback: ridge-regularise heavily
    chol(M + diag(1e-2 * mean(diag(M)), nrow(M)))
  }

  # Triangular-solve fast path: avoid `chol2inv(...)` entirely by drawing from
  # N(mu, V) via a single upper-triangular Cholesky of the PRECISION
  # matrix and two `backsolve` calls.  With `L = chol(P)` (upper
  # triangular) and `z ~ N(0, I)`, the sample
  #
  #     x = mu + backsolve(L, z)
  #
  # has covariance  solve(L) %*% solve(L)^T = (L^T L)^-1 = P^-1 = V,
  # without ever forming V explicitly.  The mean is also recovered
  # from two triangular solves instead of a dense matrix-vector
  # multiply with V.  This replaces 3 (dense inverse + extra Cholesky)
  # calls per iteration with 1 Cholesky + 3 triangular solves.
  # Correctness rests on the identity just derived, not on a comparison
  # with the dense-inverse path it replaced: that path is no longer in the
  # code. What tests/testthat/test-pillar7-bhs-fastpath.R checks is that
  # the sampler recovers a known beta within 5 posterior SDs, keeps the
  # variance components positive and gives finite predictions.
  pre_Ip <- diag(p)  # hoist prior precision
  Rinv_sigma_scaled_cached <- NULL
  last_sigma <- NA_real_
  for (iter in seq_len(nmcmc)) {
    # Update w | beta, sigma2, tau2
    # w ~ N(mu_w, V_w) where   V_w = (Rinv/sigma2 + I/tau2)^-1
    # Precision matrix: P_w = Rinv/sigma2 + (1/tau2)*I
    prec_w <- Rinv * (1 / sigma2)
    diag(prec_w) <- diag(prec_w) + (1 / tau2)
    L_w <- .chol_jitter(prec_w)                     # upper triangular
    rhs_w <- (y - as.numeric(X %*% beta)) / tau2
    # mu_w = solve(P_w, rhs_w) via two triangular solves
    tmp   <- backsolve(L_w, rhs_w, transpose = TRUE)
    mu_w  <- backsolve(L_w, tmp)
    z_w   <- stats::rnorm(n)
    w_cur <- as.numeric(mu_w + backsolve(L_w, z_w))

    # Update beta | w, tau2.  P_b = X'X / tau2 + prior_prec * I
    prec_beta <- crossprod(X) * (1 / tau2)
    diag(prec_beta) <- diag(prec_beta) + prior_prec
    L_b    <- .chol_jitter(prec_beta)
    rhs_b  <- crossprod(X, y - w_cur) / tau2        # column matrix
    tmp_b  <- backsolve(L_b, rhs_b, transpose = TRUE)
    mu_b   <- as.numeric(backsolve(L_b, tmp_b))
    z_b    <- stats::rnorm(p)
    beta   <- as.numeric(mu_b + backsolve(L_b, z_b))

    # Update sigma^2 | w
    shape_s <- prior_ig_a + n / 2
    rate_s  <- prior_ig_b + 0.5 * as.numeric(crossprod(w_cur, Rinv %*% w_cur))
    sigma2  <- 1 / stats::rgamma(1, shape = shape_s, rate = rate_s)

    # Update tau^2 | beta, w
    resid <- y - as.numeric(X %*% beta) - w_cur
    shape_t <- prior_ig_a + n / 2
    rate_t  <- prior_ig_b + 0.5 * sum(resid^2)
    tau2    <- 1 / stats::rgamma(1, shape = shape_t, rate = rate_t)

    beta_draws[iter, ]  <- beta
    sigma2_draws[iter]  <- sigma2
    tau2_draws[iter]    <- tau2
    if (iter > burn) w_mean <- w_mean + w_cur / (nmcmc - burn)
  }

  # Thin post-burn
  keep <- seq(burn + 1L, nmcmc, by = thin)
  out <- structure(list(
    backend      = "gibbs",
    beta_draws   = beta_draws[keep, , drop = FALSE],
    sigma2_draws = sigma2_draws[keep],
    tau2_draws   = tau2_draws[keep],
    phi_hat      = phi_hat,
    phi_method   = "profile-MLE",
    spatial      = .bhs_spatial_summary(sigma2_draws[keep], tau2_draws[keep],
                                        phi_hat, S),
    phi_range    = phi_range,
    phi_range_source = phi_range_source,
    phi_railed   = phi_railed,
    phi_rail_edge = phi_rail_edge,
    w_post_mean  = w_mean,
    X = X, y = y, coords = S,
    formula = formula,
    nmcmc = nmcmc, burn = burn, thin = thin,
    prior_var_beta = prior_var_beta,
    prior_ig_a = prior_ig_a, prior_ig_b = prior_ig_b
  ), class = "edaphos_bhs")
  out
}

#' Predict at new sites from a fitted Bayesian hierarchical spatial model
#'
#' Bayesian kriging: for each posterior draw of `(beta, sigma^2,
#' tau^2)` we sample the latent GP at new locations conditional on
#' the observed latent field, then add iid noise.  Returns posterior
#' mean and quantiles at each `newdata` row.
#'
#' @param object An `edaphos_bhs` fit.
#' @param newdata A data frame with covariates + coordinates matching
#'   the training schema.
#' @param quantiles Quantile levels to return.  Default
#'   `c(0.025, 0.5, 0.975)`.
#' @param n_draws Integer; how many posterior samples to use (capped
#'   by the actual number available in the fit).  Default `500L`.
#' @param draws Logical; when `TRUE`, attach the predictive draws themselves
#'   as `attr(result, "draws")`, an `n_draws x nrow(newdata)` matrix. The
#'   summaries are a lossy view of them: the predictive is a scale mixture of
#'   normals, one component per posterior draw of \eqn{(\beta, \sigma^2,
#'   \tau^2)}, and a caller that rebuilds `rnorm(n, mean, sd)` from the
#'   summary is scoring a Gaussian rather than this model. The package's own
#'   cross-pillar benchmark did exactly that until the draws were exposed
#'   here; on the WoSIS Cerrado archive the substitution moved PICP90 by
#'   0.6 percentage points. Default `FALSE`, so no existing caller sees a
#'   different object.
#' @param ... Unused.
#' @return A data frame with one row per `newdata` row and columns `mean`,
#'   `sd`, and one column per quantile; with `draws = TRUE`, additionally
#'   carrying the draws matrix in the `"draws"` attribute. Rows of `newdata`
#'   with a missing covariate or coordinate get `NA` throughout (and an `NA`
#'   column in the draws matrix) rather than being dropped, so the result
#'   stays aligned with `newdata`.
#' @examples
#' data(br_cerrado)
#'
#' # A contiguous 13 x 13 block of the Cerrado grid, 40 cells held out.
#' ux  <- sort(unique(br_cerrado$x)); uy <- sort(unique(br_cerrado$y))
#' blk <- br_cerrado[br_cerrado$x %in% ux[10:22] &
#'                   br_cerrado$y %in% uy[10:22], ]
#' names(blk)[names(blk) == "x"] <- "lon"
#' names(blk)[names(blk) == "y"] <- "lat"
#' set.seed(7)
#' ho    <- sample(nrow(blk), 40L)
#' train <- blk[-ho, ]; test <- blk[ho, ]
#'
#' fit <- bhs_fit(train, soc ~ elev + slope + twi + map_mm + ndvi,
#'                nmcmc = 800L, phi_range = c(0.1, 2000), seed = 1L)
#'
#' # Every posterior draw is used twice -- once for x0'beta, once for the
#' # kriging correction -- and observation noise is added on top, so
#' # predict() is random.  Seed it, or the number you quote moves.
#' set.seed(11)
#' pred <- predict(fit, test, n_draws = 300L)
#' head(pred, 3)
#'
#' # Quantile columns are named from the requested probabilities scaled by
#' # 1000: 0.025 -> q025, 0.5 -> q500, 0.95 -> q950.
#' names(predict(fit, test[1:3, ], quantiles = c(0.05, 0.5, 0.95),
#'               n_draws = 50L))
#'
#' # Held-out accuracy against the training mean and against OLS on the
#' # same covariates, with the coverage of the nominal 95% band.
#' round(c(bhs  = sqrt(mean((pred$mean - test$soc)^2)),
#'         null = sqrt(mean((mean(train$soc) - test$soc)^2)),
#'         ols  = sqrt(mean((predict(lm(soc ~ elev + slope + twi + map_mm +
#'                                      ndvi, data = train),
#'                                   test) - test$soc)^2)),
#'         picp95 = mean(test$soc >= pred$q025 & test$soc <= pred$q975)), 3)
#'
#' # The kriging correction is the only reason to prefer this over lm(), so
#' # check it is doing something.  phi came back interior to its bracket
#' # here -- 804, no warning -- and that is necessary, not sufficient: the
#' # implied practical range (3 / phi) is 0.0037 degrees, about half the
#' # distance to the nearest other profile, so the "spatial" field handed
#' # 94% of the residual variance correlates 0.004 with the closest site.
#' d <- as.matrix(dist(as.matrix(train[, c("lon", "lat")])))
#' s2 <- mean(fit$sigma2_draws); t2 <- mean(fit$tau2_draws)
#' round(c(phi = fit$phi_hat, practical_range_deg = 3 / fit$phi_hat,
#'         min_spacing = min(d[d > 0]),
#'         corr_at_min_spacing = exp(-fit$phi_hat * min(d[d > 0])),
#'         spatial_share = s2 / (s2 + t2)), 4)
#'
#' # What that costs shows up in the predictive sd.  Ask for a prediction
#' # AT five training coordinates and it is 1.33, because r0 = 1 there and
#' # the model is recalling those profiles' own measurements.  Move half a
#' # grid cell -- 0.004 deg, about 440 m -- and it is 4.02, the same as
#' # three degrees outside the block and the same as the marginal
#' # sqrt(sigma^2 + tau^2).
#' half <- train[1:5, ]; half$lon <- half$lon + 0.004
#' far  <- train[1:5, ]; far$lon  <- far$lon  + 3
#' set.seed(3); p_at   <- predict(fit, train[1:5, ], n_draws = 300L)
#' set.seed(3); p_half <- predict(fit, half, n_draws = 300L)
#' set.seed(3); p_far  <- predict(fit, far,  n_draws = 300L)
#' round(c(sd_at_site = mean(p_at$sd), sd_half_cell = mean(p_half$sd),
#'         sd_3deg = mean(p_far$sd), marginal = sqrt(s2 + t2)), 4)
#'
#' # The narrow band at a training site is recall, not skill, and a map is
#' # made between the nodes.  Quote the second number, and read it next to
#' # the held-out picp95 above.
#'
#' # `n_draws` is capped at the draws the fit kept, and it buys precision
#' # in the summaries rather than width: at 300 draws a site's posterior
#' # mean moves by up to 0.66 g/kg between two calls, at 50 draws by 1.69.
#' mc_gap <- function(nd) {
#'   set.seed(1); a <- predict(fit, test[1:10, ], n_draws = nd)
#'   set.seed(2); b <- predict(fit, test[1:10, ], n_draws = nd)
#'   max(abs(a$mean - b$mean))
#' }
#' round(c(kept = nrow(fit$beta_draws), gap_300 = mc_gap(300L),
#'         gap_50 = mc_gap(50L)), 3)
#'
#' # `newdata` must carry the coordinate columns under their training
#' # names as well as every covariate; the error names what is missing.
#' try(predict(fit, test[, c("elev", "slope", "twi", "map_mm", "ndvi")]))
#'
#' # A row with a missing covariate is predicted as NA, in place, so the
#' # result stays aligned with `newdata`.
#' gap <- test[1:3, ]; gap$ndvi[2] <- NA
#' predict(fit, gap, n_draws = 50L)$mean
#' @export
predict.edaphos_bhs <- function(object, newdata,
                                quantiles = c(0.025, 0.5, 0.975),
                                  n_draws = 500L, draws = FALSE, ...) {
  nd <- .bhs_newdata(object, newdata)
  if (!any(nd$ok)) {
    stop("no row of `newdata` has complete covariates and coordinates.",
         call. = FALSE)
  }
  if (identical(object$backend, "spBayes")) {
    res <- .bhs_predict_spbayes(object, nd$X[nd$ok, , drop = FALSE],
                                nd$S[nd$ok, , drop = FALSE],
                                quantiles, n_draws, draws)
    return(.bhs_expand_rows(res, nd$ok))
  }
  X_new <- nd$X[nd$ok, , drop = FALSE]
  S_new <- nd$S[nd$ok, , drop = FALSE]

  # Cross-distance + new-new distance
  n_tr  <- nrow(object$coords); n_te <- nrow(S_new)
  D_tr  <- as.matrix(stats::dist(object$coords))
  phi   <- object$phi_hat %||% stats::median(object$phi_draws)
  R_tr  <- exp(-phi * D_tr);  diag(R_tr) <- diag(R_tr) + 1e-8

  D_cross <- as.matrix(stats::dist(rbind(object$coords,
                                            S_new)))[
    seq_len(n_tr),
    seq(n_tr + 1L, n_tr + n_te), drop = FALSE]
  R_cross <- exp(-phi * D_cross)

  # Exact conditional predictive, per posterior draw.
  #
  # Marginalising the latent field out of the hierarchy leaves
  #   y  ~ N(X beta, Sigma),  Sigma = sigma^2 R + tau^2 I
  # and, for a new site s0 with cross-correlation vector r0,
  #   cov(y0, y) = sigma^2 r0,   var(y0) = sigma^2 + tau^2.
  # The Gaussian conditional is therefore
  #   E[y0 | y] = x0' beta + sigma^2 r0' Sigma^{-1} (y - X beta)
  #   V[y0 | y] = sigma^2 + tau^2 - sigma^4 r0' Sigma^{-1} r0.
  #
  # The second term of the variance is the kriging variance.  It
  # vanishes only when s0 coincides with a training site; as s0 moves
  # away r0 -> 0 and the predictive variance correctly relaxes to the
  # full marginal sigma^2 + tau^2.  Omitting it -- i.e. adding only the
  # nugget -- makes every interval too narrow by exactly the share of
  # residual variance that is spatially structured, which is severe
  # precisely when the spatial model is doing the most work.
  #
  # One symmetric eigendecomposition of R serves every draw:
  #   Sigma^{-1} = U diag(1 / (sigma^2 lambda + tau^2)) U'
  # so each draw costs O(n_tr * n_te) instead of an O(n_tr^3) solve.
  eg   <- eigen(R_tr, symmetric = TRUE)
  U    <- eg$vectors
  lam  <- pmax(eg$values, 0)
  Ut_y <- crossprod(U, object$y)
  Ut_X <- crossprod(U, object$X)
  Ut_r <- crossprod(U, R_cross)          # n_tr x n_te, draw-independent
  Ut_r2 <- Ut_r^2

  idx <- sample.int(nrow(object$beta_draws),
                     min(n_draws, nrow(object$beta_draws)))
  draws_mat <- matrix(NA_real_, length(idx), n_te)
  for (i in seq_along(idx)) {
    b  <- object$beta_draws[idx[i], ]
    s2 <- object$sigma2_draws[idx[i]]
    t2 <- object$tau2_draws[idx[i]]

    dinv  <- 1 / (s2 * lam + t2)
    Ut_e  <- Ut_y - Ut_X %*% b           # U' (y - X beta)

    mu_new <- as.numeric(X_new %*% b) +
      s2 * as.numeric(crossprod(Ut_r, dinv * Ut_e))
    v_new  <- s2 + t2 - s2^2 * as.numeric(colSums(dinv * Ut_r2))
    v_new  <- pmax(v_new, .Machine$double.eps)

    draws_mat[i, ] <- mu_new + stats::rnorm(n_te, 0, sqrt(v_new))
  }
  mu  <- colMeans(draws_mat)
  sd_ <- apply(draws_mat, 2L, stats::sd)
  qmat <- apply(draws_mat, 2L, stats::quantile, probs = quantiles,
                 names = FALSE)
  res <- data.frame(mean = mu, sd = sd_)
  for (i in seq_along(quantiles)) {
    qn <- sprintf("q%03.0f",  round(quantiles[i] * 1000))
    res[[qn]] <- qmat[i, ]
  }
  # THE DRAWS THEMSELVES, ON REQUEST.
  #
  # This function built `draws` -- one exact conditional predictive sample per
  # posterior draw of (beta, sigma^2, tau^2) -- and then discarded it, handing
  # back only mean, sd and quantiles. Every caller that needed a predictive
  # DISTRIBUTION had to invent one, and the cross-pillar benchmark did exactly
  # that: `samps[, j] <- rnorm(200, pr$mean[j], pr$sd[j])`.
  #
  # That substitution is not innocuous. The predictive here is a scale mixture
  # of normals -- each draw contributes a Gaussian with its own variance -- and
  # a mixture of Gaussians with differing variances is not Gaussian. It is
  # leptokurtic: heavier in the tails than the single N(mean, sd) that matches
  # its first two moments. Scoring CRPS or PICP against the moment-matched
  # Gaussian therefore measures the approximation rather than the sampler, and
  # gets the tails wrong in the direction that matters for coverage.
  #
  # Returned as an attribute rather than a changed return type, so no existing
  # caller sees a different object.
  if (isTRUE(draws)) attr(res, "draws") <- draws_mat
  .bhs_expand_rows(res, nd$ok)
}

# Design matrix and coordinates for `newdata`, one row per row of `newdata`.
#
# model.matrix() under the default na.action DROPS rows with a missing
# covariate, while the coordinate matrix kept them, so the two disagreed in
# length and the kriging step recycled the shorter one silently: every
# prediction after the first incomplete row belonged to another site. The
# frame is now built with na.pass and incomplete rows are reported in `ok`;
# the caller predicts the complete ones and returns NA for the rest.
.bhs_newdata <- function(object, newdata) {
  if (!is.data.frame(newdata))
    stop("`newdata` must be a data frame.", call. = FALSE)
  rhs_terms <- stats::delete.response(stats::terms(object$formula))
  coord_cols <- colnames(object$coords)
  need <- c(all.vars(rhs_terms), coord_cols)
  miss <- setdiff(need, names(newdata))
  if (length(miss))
    stop(sprintf("`newdata` lacks column(s) the fit needs: %s.",
                 toString(miss)), call. = FALSE)
  mf_new <- stats::model.frame(rhs_terms, newdata, na.action = stats::na.pass)
  X_new <- stats::model.matrix(rhs_terms, mf_new)
  # Every TRAINING column must be present in the new design. (The test used
  # to run the other way round, so a factor level absent from `newdata` got
  # past it and failed later as a bare "subscript out of bounds".)
  if (!all(colnames(object$X) %in% colnames(X_new)))
    stop("newdata matrix does not match training columns: missing ",
         toString(setdiff(colnames(object$X), colnames(X_new))),
         ".", call. = FALSE)
  X_new <- X_new[, colnames(object$X), drop = FALSE]
  S_new <- as.matrix(newdata[, coord_cols, drop = FALSE])
  storage.mode(S_new) <- "double"
  ok <- rowSums(!is.finite(X_new)) == 0L & rowSums(!is.finite(S_new)) == 0L
  list(X = X_new, S = S_new, ok = ok)
}

# Spread predictions made on the complete rows back over every row of
# `newdata`, with NA where a row could not be predicted.
.bhs_expand_rows <- function(res, ok) {
  if (all(ok)) return(res)
  full <- as.data.frame(lapply(res, function(col) {
    v <- rep(NA_real_, length(ok)); v[ok] <- col; v
  }))
  dr <- attr(res, "draws")
  if (!is.null(dr)) {
    m <- matrix(NA_real_, nrow(dr), length(ok))
    m[, ok] <- dr
    attr(full, "draws") <- m
  }
  full
}

# predict() for backend = "spBayes", delegated to spBayes::spPredict().
#
# The gibbs and rcpp paths condition every draw on one phi (the profile
# MLE). spBayes samples phi, so its own predictor is the exact one: each
# predictive draw uses that iteration's (beta, sigma^2, tau^2, phi) jointly,
# and phi uncertainty propagates into the interval. Measured on a 120-site
# synthetic field: predictions correlate 1.000 with the gibbs backend's, RMSE
# against the truth 0.561 vs 0.565. The return value has the same shape as
# the other backends', including the draws attribute on request.
.bhs_predict_spbayes <- function(object, X_new, S_new, quantiles, n_draws,
                                 draws) {
  if (!requireNamespace("spBayes", quietly = TRUE))
    stop("Install `spBayes` to predict from a backend = 'spBayes' fit.",
         call. = FALSE)
  if (is.null(object$raw))
    stop("this spBayes fit carries no `raw` spLM object to predict from.",
         call. = FALSE)

  n_avail <- nrow(object$beta_draws)
  thin    <- max(1L, floor(n_avail / max(1L, n_draws)))
  pr <- spBayes::spPredict(object$raw, pred.coords = S_new,
                           pred.covars = X_new, start = 1, thin = thin,
                           verbose = FALSE)
  draws_mat <- t(pr$p.y.predictive.samples)        # draws x sites
  res <- data.frame(mean = colMeans(draws_mat),
                    sd   = apply(draws_mat, 2L, stats::sd))
  qmat <- apply(draws_mat, 2L, stats::quantile, probs = quantiles,
                names = FALSE)
  qmat <- matrix(qmat, nrow = length(quantiles))
  for (i in seq_along(quantiles)) {
    qn <- sprintf("q%03.0f", round(quantiles[i] * 1000))
    res[[qn]] <- qmat[i, ]
  }
  if (isTRUE(draws)) attr(res, "draws") <- draws_mat
  res
}

#' @export
as_edaphos_posterior.edaphos_bhs <- function(x, units = NULL, ...) {
  # Return a posterior over the prediction at an implicit grid:
  # we expose the MARGINAL posterior over the first fitted value
  # (useful for passing to uncertainty_calibrate).  For a full
  # grid posterior use `predict()` directly.
  if (is.null(x$w_post_mean))
    stop("this edaphos_bhs object carries no latent-field estimate ",
         "(w_post_mean), so a posterior over fitted values cannot be built. ",
         "Refit it with the current version of bhs_fit().", call. = FALSE)
  n_draws <- nrow(x$beta_draws)
  # Fitted values per draw
  fitted_mat <- x$beta_draws %*% t(x$X)
  fitted_mat <- sweep(fitted_mat, 2L, x$w_post_mean, "+")
  edaphos_posterior(
    samples    = fitted_mat,
    method     = "bayesian",
    query_type = "map",
    units      = units,
    metadata   = list(
      backend = x$backend, nmcmc = x$nmcmc, burn = x$burn,
      thin = x$thin, phi_hat = x$phi_hat
    )
  )
}


# ---------------------------------------------------------------------------
# The two numbers that decide whether a fitted "spatial" field is spatial.
#
# Every consumer in this package -- two roxygen examples, two vignette chunks, a
# figure script and a test -- recomputed mean(sigma2)/(mean(sigma2)+mean(tau2))
# by hand, and none of them compared the fitted correlation range against the
# spacing of the data. Both belong on the object.
#
# spatial_share is the fraction of residual variance the latent field carries;
# it is the complement of the nugget-to-sill ratio of Cambardella et al. (1994).
# On its own it is not enough: an exponential correlation whose practical range
# (3/phi, where rho has decayed to 0.05) is shorter than the nearest-neighbour
# spacing has decayed to nothing between any two observations, so the field and
# the nugget are the same white noise and their split is arbitrary. A fit can
# report an 89% spatial share on a practical range of about 165 m over a 750 m
# grid;
# that is a nugget under another name, and `range_below_spacing` says so.
# ---------------------------------------------------------------------------
.bhs_spatial_summary <- function(sigma2_draws, tau2_draws, phi_hat, coords) {
  s2 <- mean(sigma2_draws); t2 <- mean(tau2_draws)
  share <- if (is.finite(s2 + t2) && (s2 + t2) > 0) s2 / (s2 + t2) else NA_real_
  rng <- if (is.finite(phi_hat) && phi_hat > 0) 3 / phi_hat else NA_real_
  d <- stats::dist(coords)
  spacing <- if (length(d)) min(d[d > 0]) else NA_real_
  list(spatial_share = share,
       nugget_sill_ratio = if (is.na(share)) NA_real_ else 1 - share,
       practical_range = rng,
       min_spacing = spacing,
       range_below_spacing = isTRUE(rng < spacing))
}

#' @export
print.edaphos_bhs <- function(x, ...) {
  cat("<edaphos_bhs>  (Pillar 7 -- Bayesian Hierarchical Spatial)\n")
  cat(sprintf("  backend : %s\n", x$backend))
  cat(sprintf("  n_obs   : %d\n", length(x$y)))
  cat(sprintf("  p (covariates + intercept) : %d\n", ncol(x$X)))
  cat(sprintf("  MCMC draws kept : %d\n", nrow(x$beta_draws)))
  if (!is.null(x$phi_hat))
    cat(sprintf("  phi (%s) : %.4f\n", x$phi_method %||% "profile-MLE",
                x$phi_hat))
  # Posterior summaries
  beta_mean <- colMeans(x$beta_draws)
  beta_sd   <- apply(x$beta_draws, 2L, stats::sd)
  cat("  beta posterior means:\n")
  for (i in seq_along(beta_mean)) {
    cat(sprintf("    %-20s %.4f (sd %.4f)\n",
                 names(beta_mean)[i] %||% paste0("beta", i - 1L),
                 beta_mean[i], beta_sd[i]))
  }
  cat(sprintf("  sigma^2 posterior mean : %.4f\n",
               mean(x$sigma2_draws)))
  cat(sprintf("  tau^2   posterior mean : %.4f\n",
               mean(x$tau2_draws)))
  sp <- x$spatial
  if (!is.null(sp)) {
    cat(sprintf("  spatial share sigma^2/(sigma^2 + tau^2) : %.3f\n",
                 sp$spatial_share))
    cat(sprintf(
        paste0("  practical range 3/phi : %.4g (nearest-neighbour spacing",
               " %.4g, same units as coords)\n"),
                 sp$practical_range, sp$min_spacing))
    if (isTRUE(sp$range_below_spacing))
      cat(
          paste0("  <-- the correlation has decayed to 0.05 BELOW the closest",
                 " pair of\n"),
          paste0("      observations, so the latent field and the nugget are",
                 " the same\n"),
          "      white noise and the spatial share above is not interpretable\n")
    if (isTRUE(x$phi_railed))
      cat(sprintf(
          paste0("  <-- phi railed at the %s end of its bracket; the bracket,",
                 " not\n      the data, set the correlation rate\n"),
                   x$phi_rail_edge))
  }
  invisible(x)
}
