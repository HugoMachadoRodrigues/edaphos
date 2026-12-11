# Mean absolute error

\\\mathrm{MAE} = \frac{1}{n} \sum_i \|y_i - \hat y_i\|\\, in the units
of the response. Less sensitive than
[`edaphos_rmse()`](https://hugomachadorodrigues.github.io/edaphos/reference/edaphos_rmse.md)
to a few large errors. Pairs where either value is missing or non-finite
are dropped; the two vectors must have the same length.

## Usage

``` r
edaphos_mae(observed, predicted)
```

## Arguments

- observed, predicted:

  Numeric vectors of equal length.

## Value

Non-negative numeric scalar, or `NA` when no complete pair remains.

## Examples

``` r
obs  <- c(12.1, 18.4,  9.7, 22.0, 15.3)
pred <- c(11.5, 19.2, 10.4, 20.8, 15.9)

edaphos_mae(obs, pred)
#> [1] 0.78

# Report MAE alongside RMSE: MAE >> RMSE is impossible, while
# RMSE >> MAE tells you the error is concentrated in a few sites.
c(mae = edaphos_mae(obs, pred), rmse = edaphos_rmse(obs, pred))
#>      mae     rmse 
#> 0.780000 0.811172 
```
