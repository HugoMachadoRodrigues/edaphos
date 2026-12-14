# Pillar 1 x Pillar 5 bridge -- Causal Active Learning.
#
# Classical AL (Pillar 5) asks: "where is my outcome Y most uncertain?"
# and picks the next sample that maximally reduces predictive MSE.  In
# causal DSM we frequently care about a DIFFERENT quantity: the
# backdoor-adjusted direct effect beta(X->Y), whose CI width is what
# matters for decision-making (e.g. "does MAP really drive SOC?").
#
# `al_query_causal()` answers: "where is the next sample that most
# reduces Var(beta_hat) for the exposure coefficient?".
#
# Formal setup
# ------------
# Given a labelled pool D = {(X_i, Y_i, Z_i)}_{i=1}^n and a DAG G with
# exposure X and outcome Y, the backdoor-adjusted effect is
#
#   beta_hat = argmin_beta  sum_i ( Y_i - beta X_i - theta' Z_i )^2
#
# With design matrix X = [1, x, Z] and A = (X'X)^{-1}, the OLS variance
# of the exposure coefficient is Var(beta_hat) = sigma^2 A_xx.  Adding a
# candidate row d = (1, x*, z*) is a rank-1 update (Sherman-Morrison):
#
#   A_new = A - (A d)(A d)' / (1 + h),    h = d' A d  (the leverage),
#
# so the exposure variance falls by the factor
#
#   (A_new)_xx / A_xx = 1 - (A d)_x^2 / ((1 + h) A_xx).
#
# The leverage h alone measures how much the candidate informs the WHOLE
# coefficient vector (intercept and adjustment covariates included); a
# point can have high leverage purely through its Z values and still
# barely move Var(beta_hat).  Candidates are therefore ranked by the
# exposure-specific reduction above; h is reported alongside.

#' Causal Active Learning: query the next sample(s) that most reduce
#' the uncertainty of a targeted causal effect
#'
#' Closes the loop between Pillar 1 (causal identification via
#' backdoor adjustment) and Pillar 5 (autonomous active learning):
#' instead of choosing candidates by marginal-Y uncertainty (classical
#' AL), we choose by expected shrinkage of `Var(beta_hat_{X->Y})`.
#'
#' @param data Data frame with the exposure, outcome and adjustment
#'   columns (the current labelled set).
#' @param pool Data frame with the same columns as `data`; the
#'   unlabelled candidate pool to query.
#' @param dag A `dagitty` DAG.
#' @param exposure,outcome Character; column names of the causal query.
#' @param adjustment Optional character vector of adjustment-set
#'   columns.  Inferred from `dag` via [`causal_adjustment_set()`]
#'   when `NULL`.
#' @param n_select Integer; how many top candidates `print()` shows as
#'   the recommended next samples.  Default `5L`.  The returned frame
#'   always ranks the whole pool.
#' @param strategy One of `"leverage"` (closed-form Sherman-Morrison
#'   update of the OLS variance of the exposure coefficient; fast,
#'   deterministic) or `"bootstrap"` (re-bootstrap `Var(beta_hat)` once
#'   per candidate). The bootstrap adds each candidate with its outcome
#'   set to the current OLS prediction, because the true outcome of an
#'   unsampled site is unknown; any outcome values in `pool` are
#'   ignored. `"bootstrap"` costs `B * (|pool| + 1)` OLS fits and its
#'   ranking is a Monte-Carlo estimate, so raise `B` until the ordering
#'   stabilises before reading anything into it.
#' @param B Bootstrap replications when `strategy = "bootstrap"`.
#' @param seed RNG seed for bootstrap reproducibility.
#' @return A data frame with one row per candidate, columns
#'   `pool_index`, `leverage` (hat value \eqn{h} of the candidate under
#'   the current design) and `expected_var_reduction` (the expected
#'   relative reduction of `Var(beta_hat)` for the exposure, in
#'   `[0, 1)`), sorted by descending expected reduction.  The
#'   top-`n_select` rows are the recommended next samples.
#'
#' @examples
#' \donttest{
#' if (requireNamespace("dagitty", quietly = TRUE)) {
#'   # 80 labelled sites, 200 unlabelled candidates. The question is not
#'   # "where is SOC uncertain?" but "how hard does rainfall push SOC?".
#'   set.seed(11)
#'   i_d  <- sample(nrow(br_cerrado), 80)
#'   cols <- c("map_mm", "elev", "twi", "ndvi", "soc")
#'   dat  <- br_cerrado[i_d, cols]
#'   pool <- br_cerrado[-i_d, cols][1:200, ]
#'
#'   # On 80 sites the effect is not distinguishable from zero (t = 0.79).
#'   # That is the situation this bridge exists for. (Inside a guarded
#'   # block nothing auto-prints, hence the explicit print() calls.)
#'   cf <- summary(stats::lm(soc ~ map_mm + elev + ndvi, dat))$coefficients
#'   print(round(cf["map_mm", c("Estimate", "Std. Error", "t value")], 5))
#'
#'   dag <- dagitty::dagitty(
#'     "dag { elev -> map_mm ; elev -> soc ; twi -> soc ;
#'            map_mm -> ndvi ; map_mm -> soc ; ndvi -> soc }")
#'   q <- al_query_causal(dat, pool, dag, exposure = "map_mm",
#'                        outcome = "soc", n_select = 5L)
#'   print(q)
#'
#'   # The set is inferred for the DIRECT effect, so the mediator ndvi is
#'   # in it while twi, which opens no backdoor path, is not.
#'   print(attr(q, "adjustment"))
#'
#'   # Row names are inherited from `pool`, `pool_index` is the position
#'   # in it. Use the column; as.integer(rownames(q)) is a different row.
#'   print(c(rowname     = rownames(q)[1],
#'           pool_index  = q$pool_index[1],
#'           resolves_to = rownames(pool)[q$pool_index[1]]))
#'
#'   # The ranking is a property of the design matrix alone: blank out
#'   # every outcome in the pool and it does not move one place.
#'   pool_na <- pool; pool_na$soc <- NA_real_
#'   print(identical(q$pool_index,
#'                   al_query_causal(dat, pool_na, dag, exposure = "map_mm",
#'                                   outcome = "soc")$pool_index))   # TRUE
#'
#'   # The criterion rewards exposure values the adjustment set does not
#'   # already explain: four of the top five sit at the 94th-100th
#'   # percentile of map_mm, and row 171 at its minimum.
#'   top <- utils::head(q$pool_index, 5)
#'   pct <- function(cc, i) round(100 * mean(pool[[cc]] <= pool[[cc]][i]))
#'   print(t(sapply(top, function(i)
#'     c(row = i, map_mm = pct("map_mm", i), elev = pct("elev", i),
#'       ndvi = pct("ndvi", i)))))
#'
#'   # Classical Pillar 5 asks a different question of the same pool and
#'   # gets a disjoint answer: 0 of its 5 picks are in the causal top 5.
#'   set.seed(3)
#'   m <- al_fit(dat, target = "soc",
#'               covariates = c("map_mm", "elev", "twi", "ndvi"), seed = 3)
#'   print(length(intersect(top, al_query(m, pool, n = 5,
#'                                        strategy = "uncertainty"))))
#'
#'   # `leverage` is the hat value h, which counts information about EVERY
#'   # coefficient (intercept and adjustment set included). It is not the
#'   # ranking criterion: its rank correlation with the exposure-specific
#'   # `expected_var_reduction` is 0.19 here, and the two top fives share
#'   # a single site.
#'   print(stats::cor(rank(q$leverage), rank(q$expected_var_reduction)))
#'   print(length(intersect(top,
#'                          utils::head(q$pool_index[order(-q$leverage)], 5))))
#'
#'   # strategy = "bootstrap" re-bootstraps Var(beta_hat) once per
#'   # candidate, adding it at its predicted outcome (its true value is
#'   # unknown before sampling). At B = 100 the answer is Monte-Carlo
#'   # noise: three seeds give three orderings of the same five
#'   # candidates, none of them the closed-form one. Raise B until the
#'   # ordering stops moving.
#'   ord <- function(s) al_query_causal(dat, pool[1:5, ], dag,
#'                                      exposure = "map_mm",
#'                                      outcome  = "soc",
#'                                      strategy = "bootstrap",
#'                                      B = 100L, seed = s)$pool_index
#'   print(rbind(seed1 = ord(1), seed2 = ord(2), seed3 = ord(3),
#'               leverage = al_query_causal(dat, pool[1:5, ], dag,
#'                                          exposure = "map_mm",
#'                                          outcome  = "soc")$pool_index))
#' }
#' }
#' @export
al_query_causal <- function(data, pool, dag,
                              exposure, outcome,
                              adjustment = NULL,
                              n_select = 5L,
                              strategy = c("leverage", "bootstrap"),
                              B = 200L, seed = NULL) {
  strategy <- match.arg(strategy)
  stopifnot(is.data.frame(data), is.data.frame(pool),
            is.character(exposure), length(exposure) == 1L,
            is.character(outcome),  length(outcome)  == 1L)
  if (is.null(adjustment)) {
    adjustment <- causal_adjustment_set(dag, exposure, outcome,
                                           effect = "direct")
    if (is.null(adjustment)) {
      stop("Effect is not identifiable from the supplied DAG.",
            call. = FALSE)
    }
  }

  feat_cols <- unique(c(exposure, adjustment))
  X_train <- as.matrix(data[, feat_cols, drop = FALSE])
  X_train <- cbind(intercept = 1, X_train)
  X_pool  <- as.matrix(pool[, feat_cols, drop = FALSE])
  X_pool  <- cbind(intercept = 1, X_pool)

  XtX    <- crossprod(X_train)
  XtX_inv <- .safe_inverse(XtX, "training design X'X")
  # Leverage of each pool candidate under the CURRENT design
  # (h_i = d_i' (X'X)^{-1} d_i), and the exposure component of
  # (X'X)^{-1} d_i.
  AD  <- X_pool %*% XtX_inv            # row i = (A d_i)'  (A symmetric)
  lev <- rowSums(AD * X_pool)
  j   <- match(exposure, colnames(X_train))
  # Exact relative reduction of Var(beta_hat_exposure) after adding
  # candidate i (Sherman-Morrison); see the file header.
  expected_red <- AD[, j]^2 / ((1 + lev) * XtX_inv[j, j])

  if (strategy == "bootstrap") {
    # O(B*|pool|) bootstrap: refit for each candidate, measure shrinkage
    # of Var(beta).  Used only when `n_select` is small and the leverage
    # approximation needs audit.
    #
    # `causal_effect_bootstrap()` always resamples clusters and validates
    # `cluster` with is.character(), so passing NULL for un-clustered data
    # aborted with "is.character(cluster) is not TRUE".  When the caller
    # has not clustered the data, every row is its own cluster, which is
    # exactly the ordinary nonparametric bootstrap.
    clus      <- "kmeans_cluster"
    boot_data <- data
    boot_pool <- pool
    # The candidate's outcome is not known before it is sampled, so add
    # it at its expected value under the current adjusted OLS fit.
    # Reading pool[[outcome]] used information an active learner cannot
    # have (and failed outright when the pool's outcome was NA).
    fit0 <- stats::lm(stats::reformulate(feat_cols, response = outcome),
                      data = data)
    boot_pool[[outcome]] <- as.numeric(
      stats::predict(fit0, newdata = pool[, feat_cols, drop = FALSE]))
    if (!clus %in% names(boot_data)) {
      boot_data[[clus]] <- seq_len(nrow(boot_data))
      boot_pool[[clus]] <- nrow(boot_data) + seq_len(nrow(boot_pool))
    }
    if (!is.null(seed)) set.seed(seed)
    var_base <- stats::var(
      causal_effect_bootstrap(
        data = boot_data, dag = dag,
        exposure = exposure, outcome = outcome,
        adjustment = adjustment,
        cluster = clus,
        B = B
      )
    )
    var_new <- numeric(nrow(pool))
    for (i in seq_len(nrow(pool))) {
      d_plus <- rbind(boot_data,
                       boot_pool[i, names(boot_data), drop = FALSE])
      var_new[i] <- stats::var(
        causal_effect_bootstrap(
          data = d_plus, dag = dag,
          exposure = exposure, outcome = outcome,
          adjustment = adjustment,
          cluster = clus,
          B = B
        )
      )
    }
    expected_red <- pmax(var_base - var_new, 0) / var_base
  }

  out <- data.frame(
    pool_index             = seq_len(nrow(pool)),
    leverage               = lev,
    expected_var_reduction = expected_red,
    stringsAsFactors = FALSE
  )
  out <- out[order(-out$expected_var_reduction), ]
  attr(out, "exposure")   <- exposure
  attr(out, "outcome")    <- outcome
  attr(out, "adjustment") <- adjustment
  attr(out, "strategy")   <- strategy
  attr(out, "n_select")   <- n_select
  structure(out, class = c("edaphos_causal_al_query", "data.frame"))
}

#' @export
print.edaphos_causal_al_query <- function(x, ...) {
  cat("<edaphos_causal_al_query>  (Pillar 1 x Pillar 5 bridge)\n")
  cat(sprintf("  target effect : %s -> %s\n",
               attr(x, "exposure"), attr(x, "outcome")))
  cat(sprintf("  adjustment    : %s\n",
               toString(attr(x, "adjustment"))))
  cat(sprintf("  strategy      : %s\n", attr(x, "strategy")))
  cat(sprintf("  n_select      : %d\n", attr(x, "n_select")))
  cat(sprintf("  top-%d candidates:\n", attr(x, "n_select")))
  print(as.data.frame(utils::head(x, attr(x, "n_select"))))
  invisible(x)
}
