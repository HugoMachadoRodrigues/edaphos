# Coefficient of determination (Nash-Sutcliffe efficiency)

\\R^2 = 1 - \frac{\sum (y - \hat y)^2}{\sum (y - \bar y)^2}\\, where
\\\bar y\\ is the mean of `observed` itself – the values being scored.
Ranges from \\-\infty\\ to 1; negative values mean the predictor is
worse than that constant. On a held-out set \\\bar y\\ is the mean of
the test values, which no deployed map knows in advance, so this is
skill against an oracle constant; use
[`edaphos_nse()`](https://hugomachadorodrigues.github.io/edaphos/reference/edaphos_nse.md)
with the training-fold mean to score against a null a map could actually
use. Pairs where either value is missing or non-finite are dropped.

## Usage

``` r
edaphos_r2(observed, predicted)
```

## Arguments

- observed, predicted:

  Numeric vectors of equal length.

## Value

Numeric scalar, or `NA` with fewer than two complete pairs or when
`observed` is constant.

## See also

[`edaphos_nse()`](https://hugomachadorodrigues.github.io/edaphos/reference/edaphos_nse.md),
which takes the null as an argument so the choice cannot be made
silently.

## Examples

``` r
obs  <- c(12.1, 18.4,  9.7, 22.0, 15.3)
pred <- c(11.5, 19.2, 10.4, 20.8, 15.9)

edaphos_r2(obs, pred)
#> [1] 0.9656934

# Negative R2 is not a bug: it means the model is worse than
# predicting the mean of `observed`.
edaphos_r2(obs, rep(30, length(obs)))
#> [1] -10.96194

# When scoring a held-out set, the denominator should be built from
# the TRAINING mean -- an achievable null -- not from mean(obs),
# which is an oracle no deployed map has access to.
train_mean <- 14.8
1 - sum((obs - pred)^2) / sum((obs - train_mean)^2)
#> [1] 0.966548
```
