# Mean bias (observed minus predicted)

\\\frac{1}{n} \sum_i (y_i - \hat y_i)\\, in the units of the response.
Positive = prediction under-estimates the target; negative =
over-estimate. Errors of opposite sign cancel, so read it next to
[`edaphos_rmse()`](https://hugomachadorodrigues.github.io/edaphos/reference/edaphos_rmse.md).
Pairs where either value is missing or non-finite are dropped; the two
vectors must have the same length.

## Usage

``` r
edaphos_bias(observed, predicted)
```

## Arguments

- observed, predicted:

  Numeric vectors of equal length.

## Value

Numeric scalar, or `NA` when no complete pair remains.

## Examples

``` r
obs  <- c(12.1, 18.4,  9.7, 22.0, 15.3)

# A model that is systematically 2 units low.
edaphos_bias(obs, obs - 2)
#> [1] 2

# Bias cancels, so it cannot see scatter: these two predictors have
# the same bias and very different accuracy.
noisy <- obs + c(-6, 6, -6, 6, 0)
c(bias_noisy = edaphos_bias(obs, noisy),
  bias_exact = edaphos_bias(obs, obs),
  rmse_noisy = edaphos_rmse(obs, noisy))
#> bias_noisy bias_exact rmse_noisy 
#>   0.000000   0.000000   5.366563 
```
