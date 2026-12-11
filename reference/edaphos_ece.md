# Expected calibration error (ECE) for predictive quantiles

Quantile-calibration error of a set of predictive quantiles: for each
nominal level \\\tau_k\\ in `quantile_levels`, the fraction of test
points whose observed value lies at or below the predicted
\\\tau_k\\-quantile is compared with \\\tau_k\\, and the absolute gaps
are averaged with equal weight over the levels: \$\$\mathrm{ECE} =
\frac{1}{K} \sum\_{k=1}^{K} \left\| \frac{1}{n} \sum_i \mathbb 1\\y_i
\le \hat q\_{i,\tau_k}\\ - \tau_k \right\|.\$\$ No binning of
predictions is involved; the levels can be any values in (0, 1). Lower
is better; 0 = perfect calibration at every level. Rows with a missing
observation or any missing quantile are dropped.

## Usage

``` r
edaphos_ece(observed, predicted_quantiles, quantile_levels)
```

## Arguments

- observed:

  Numeric vector.

- predicted_quantiles:

  A numeric matrix with one column per nominal quantile level in
  `quantile_levels`.

- quantile_levels:

  Numeric vector in `(0, 1)` giving the nominal level of each column of
  `predicted_quantiles`.

## Value

Numeric scalar (mean of per-level absolute calibration errors), or `NA`
when no complete row remains.

## Examples

``` r
set.seed(1)
n     <- 400
obs   <- stats::rnorm(n, mean = 20, sd = 3)
levels <- c(0.1, 0.25, 0.5, 0.75, 0.9)

# Quantiles from the true predictive distribution: near-zero ECE.
q_true <- matrix(stats::qnorm(rep(levels, each = n), 20, 3), n)
edaphos_ece(obs, q_true, levels)
#> [1] 0.017

# Quantiles from an over-confident distribution: the empirical
# coverage of each nominal level drifts, and ECE rises.
q_tight <- matrix(stats::qnorm(rep(levels, each = n), 20, 1), n)
edaphos_ece(obs, q_tight, levels)
#> [1] 0.1515
```
