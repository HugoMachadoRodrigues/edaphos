# GP-equivalent posterior for a Quantum Kernel Ridge Regression fit

Given a fitted
[`quantum_krr_fit()`](https://hugomachadorodrigues.github.io/edaphos/reference/quantum_krr_fit.md)
model, returns the predictive posterior at new inputs as an
[`edaphos_posterior()`](https://hugomachadorodrigues.github.io/edaphos/reference/edaphos_posterior.md).
Using the well-known equivalence between Kernel Ridge Regression and
Gaussian-process regression (Rasmussen & Williams 2006, §2.3), the
predictive variance is derived analytically from the same gram matrix
`K + lambda I` that produces the point prediction. Aleatoric noise is
estimated from leave-one-out residuals.

## Usage

``` r
quantum_krr_posterior(object, newdata, n_samples = 500L, units = NULL)
```

## Arguments

- object:

  An `edaphos_quantum_krr`.

- newdata:

  A matrix (or data frame) with `ncol(newdata) == object$n_qubits`.

- n_samples:

  Integer; the Gaussian posterior is analytic, so sampling is only
  needed for the `edaphos_posterior` machinery (CRPS estimation etc.).
  Defaults to `500L`.

- units:

  Optional free-text units tag.

## Value

An `edaphos_posterior` with `method = "analytic"` and
`query_type = "sample"`. The epistemic/aleatoric decomposition is
carried through `post$epistemic_sd` and `post$aleatoric_sd`.

## References

Rasmussen, C. E. and Williams, C. K. I. (2006). *Gaussian Processes for
Machine Learning*. MIT Press, §2.3.

## Examples

``` r
## Soil organic carbon (g/kg) from three covariates: 60 calibration
## sites, 30 held out.
set.seed(11)
n    <- 90
clay <- runif(n,   8,  62)
ph   <- runif(n, 4.5, 7.5)
elev <- runif(n,  60, 340)
soc  <- 24 + 0.10 * (clay - 35) + 2.2 * (ph - 6) -
        0.010 * (elev - 200) + rnorm(n, 0, 1.5)
X    <- quantum_scale(cbind(clay, ph, elev))  # ZZFeatureMap wants [0, pi]
tr <- 1:60; te <- 61:90

fit  <- quantum_krr_fit(X[tr, ], soc[tr], reps = 2L, lambda = 0.1)
set.seed(11)          # edaphos_posterior() synthesises Gaussian draws
post <- quantum_krr_posterior(fit, X[te, ], units = "g/kg")
post
#> <edaphos_posterior>
#>   method      : analytic
#>   query_type  : sample
#>   units       : g/kg
#>   n_samples   : 500
#>   query shape : 30
#>   mean range  : [+20.7711, +27.0098]  mean = +24.0032
#>   sd   range  : [+3.4170, +3.4600]  mean = +3.4373
#>   epistemic sd: [+0.2940, +0.6184]  mean = +0.4669
#>   aleatoric sd: [+3.4043, +3.4043]  mean = +3.4043

## quantum_krr_fit() centres the response and carries mean(y) as an
## intercept; the posterior mean adds it back, so it is on the scale
## of `y` (g/kg) and equals predict(). (Earlier versions did not, and a
## posterior in g/kg came out centred near zero.)
pred <- predict(fit, X[te, ])
all.equal(post$mean, pred)                   # TRUE
#> [1] TRUE

lo <- post$mean - 1.96 * post$sd
up <- post$mean + 1.96 * post$sd
round(edaphos_picp(soc[te], lo, up), 3)      # 0.933
#> [1] 0.933

## 0.933 against a nominal 0.95 reads like a calibrated model. It is
## not one: on this split the point predictions are WORSE than the
## training mean (negative R2), while an ordinary linear fit on the
## same three covariates is not.
d   <- data.frame(soc, clay, ph, elev)
lin <- lm(soc ~ clay + ph + elev, data = d[tr, ])
round(c(qkrr   = edaphos_r2(soc[te], pred),
        linear = edaphos_r2(soc[te], predict(lin, d[te, ]))), 3)
#>   qkrr linear 
#>  -0.37   0.72 
#  -0.37 and 0.72

## PICP cannot see that; the interval score can. A constant band
## around the training mean -- no model at all -- is both narrower
## and better scored.
nl <- rep(fit$y_mean - 1.96 * sd(soc[tr]), length(te))
nu <- rep(fit$y_mean + 1.96 * sd(soc[tr]), length(te))
round(c(is_qkrr = edaphos_interval_score(soc[te], lo, up),   # 16.90
        is_null = edaphos_interval_score(soc[te], nl, nu),   # 11.82
        w_qkrr  = mean(up - lo),                             # 13.47
        w_null  = mean(nu - nl)), 2)                         # 10.59
#> is_qkrr is_null  w_qkrr  w_null 
#>   16.90   11.82   13.47   10.59 

## Which half of the decomposition earned the coverage? The aleatoric
## one: it is a leave-one-out estimate, and it lands on the held-out
## residual sd while the training RMSE is 3.7x optimistic.
round(c(aleatoric  = post$aleatoric_sd[1L],   # 3.404
        heldout_sd = sd(soc[te] - pred),      # 3.351
        train_rmse = fit$rmse), 3)            # 0.899
#>  aleatoric heldout_sd train_rmse 
#>      3.404      3.351      0.899 

## The epistemic half is decoration here. k(x*, x*) = 1 for any
## normalised state, so the implied GP prior sd is 1 g/kg by
## construction and not from the data, and `lambda` stands in for a
## noise variance the same residuals put two orders of magnitude
## higher. Delete the epistemic term and nothing moves:
a <- post$aleatoric_sd[1L]
round(c(sigma_n2  = a^2, lambda = fit$lambda,          # 11.589, 0.100
        picp_full = edaphos_picp(soc[te], lo, up),     # 0.933
        picp_ale  = edaphos_picp(soc[te], pred - 1.96 * a,
                                 pred + 1.96 * a),     # 0.933
        is_full   = edaphos_interval_score(soc[te], lo, up),   # 16.905
        is_ale    = edaphos_interval_score(soc[te], pred - 1.96 * a,
                                           pred + 1.96 * a)), 3)  # 17.010
#>  sigma_n2    lambda picp_full  picp_ale   is_full    is_ale 
#>    11.589     0.100     0.933     0.933    16.905    17.010 

## Nor does it flag extrapolation, the one job an epistemic term is
## usually hired for: the corners of the encoding cube, far from any
## calibration site, sit inside the range seen at the held-out sites.
far <- X[te, ]; far[1L, ] <- 0; far[2L, ] <- pi
set.seed(11)
pf <- quantum_krr_posterior(fit, far)
round(c(corner_0     = pf$epistemic_sd[1L],
        corner_pi    = pf$epistemic_sd[2L],
        interior_min = min(pf$epistemic_sd[-(1:2)]),
        interior_max = max(pf$epistemic_sd[-(1:2)])), 3)
#>     corner_0    corner_pi interior_min interior_max 
#>        0.488        0.467        0.294        0.618 
#  0.488, 0.467, 0.294, 0.618 -- the corners are not the extremes
```
