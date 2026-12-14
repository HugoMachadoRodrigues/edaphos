# Fit a Quantile Regression Forest for Active Learning

Fits a Quantile Regression Forest (Meinshausen 2006) on the currently
labeled soil dataset, using `ranger::ranger(..., quantreg = TRUE)`. The
resulting object carries the data, model, and an initial history entry
and is the value on which
[`al_query()`](https://hugomachadorodrigues.github.io/edaphos/reference/al_query.md),
[`al_update()`](https://hugomachadorodrigues.github.io/edaphos/reference/al_update.md)
and
[`al_loop()`](https://hugomachadorodrigues.github.io/edaphos/reference/al_loop.md)
operate.

## Usage

``` r
al_fit(labeled, target, covariates, coords = NULL, num.trees = 500L, ...)
```

## Arguments

- labeled:

  Data frame with observed target + covariates (+ optional coordinates).

- target:

  Character, name of the target column.

- covariates:

  Character vector of covariate column names.

- coords:

  Optional length-2 character vector naming the x/y coordinate columns.
  Required by the `"cost"` query strategy.

- num.trees:

  Integer, number of trees (default 500). Because the forest is fit with
  `quantreg = TRUE`, `ranger` requires every observation to be
  out-of-bag in at least 10 trees; `al_fit()` rejects a value too small
  to make that reliable for `nrow(labeled)` rows (about 88 trees for 30
  rows, rising slowly with n) rather than letting `ranger` fail on some
  random seeds.

- ...:

  Additional arguments forwarded to
  [`ranger::ranger()`](http://imbs-hl.github.io/ranger/reference/ranger.md).
  Note `seed`: `ranger` draws its own random seed when none is given, so
  without it every call grows a different forest and reports a different
  out-of-bag RMSE.

## Value

A `edaphos_al_model` object.

## References

Meinshausen N (2006). Quantile Regression Forests. *Journal of Machine
Learning Research* 7, 983-999.

## Examples

``` r
# \donttest{
  # 30 cells of the synthetic br_cerrado grid shipped with the package.
  set.seed(1)
  d <- br_cerrado[sample(nrow(br_cerrado), 30), ]

  # `seed` is forwarded to ranger::ranger(). Without it the 500-tree
  # forest -- and the "last RMSE" printed below -- differs on every
  # run; with it, repeated calls print the same number.
  m <- al_fit(
    labeled    = d,
    target     = "soc",
    covariates = c("elev", "ndvi"),
    coords     = c("x", "y"),
    seed       = 42
  )
  print(m)
#> <edaphos_al_model>
#>   target     : soc 
#>   covariates : elev, ndvi 
#>   coords     : x, y 
#>   n labeled  : 30 
#>   iterations : 0 
#>   last RMSE  : 4.791 

  # That RMSE is not evidence of a useful model: it is an out-of-bag
  # estimate from 30 points and 2 covariates. Compare it with the RMSE
  # of simply predicting the mean of the 30 labeled values.
  print(c(oob       = m$history[[1]]$rmse_oob,
          mean_only = sqrt(mean((d$soc - mean(d$soc))^2))))
#>       oob mean_only 
#>  4.790774  7.057422 
  # A model worth acting on needs hundreds of labeled sites and
  # spatially blocked validation -- run al_loop() to add points.
# }
```
