# Predictive posterior from a Neural-ODE deep ensemble

Evaluates every ensemble member at the requested depths and returns
either the raw `K × length(newdepths)` matrix of member-wise predictions
or a tidy `(mean, sd, lower, upper)` summary corresponding to a
symmetric central credible interval computed directly from the empirical
ensemble distribution.

## Usage

``` r
# S3 method for class 'edaphos_piml_neural_ode_ensemble'
predict(
  object,
  newdepths,
  interval = NULL,
  include_obs_noise = FALSE,
  seed = NULL,
  ...
)
```

## Arguments

- object:

  An `edaphos_piml_neural_ode_ensemble`.

- newdepths:

  Numeric vector of depths.

- interval:

  Optional numeric in `(0, 1)` — when supplied, returns a summary data
  frame with a symmetric central credible interval at the requested
  level. When `NULL` (default) returns the raw `K × length(newdepths)`
  matrix.

- include_obs_noise:

  Logical — when `TRUE`, adds residual Gaussian noise (with SD equal to
  the pooled member-wise training RMSE) to every predictive draw so the
  interval represents the predictive distribution of a *future
  observation* rather than the uncertainty on the *mean function* alone.
  Default `FALSE`.

- seed:

  Optional integer — RNG seed for the observation-noise draw. Only
  consulted when `include_obs_noise = TRUE`.

- ...:

  Unused.

## Value

Either a numeric matrix (when `interval` is NULL) or a data frame with
columns `depth`, `mean`, `sd`, `lower`, `upper`, `lower_sim` and
`upper_sim`. `lower`/`upper` are pointwise – each depth covered
separately – while `lower_sim`/`upper_sim` cover the whole curve at the
same nominal level. Drawing the pointwise pair as a ribbon over a
profile and calling it the band for that profile overstates its
coverage; see
[`predict.edaphos_piml_bayes()`](https://hugomachadorodrigues.github.io/edaphos/reference/predict.edaphos_piml_bayes.md).

## Examples

``` r
# \donttest{
if (requireNamespace("torch", quietly = TRUE) &&
    torch::torch_is_installed()) {
  depths <- c(5, 15, 30, 60, 100)
  values <- c(25, 18, 12, 8, 6.5)
  ens <- piml_neural_ode_fit_ensemble(depths, values, K = 2L,
                                      epochs = 10L, seed = 1L)
  predict(ens, newdepths = c(10, 40))                  # K x 2 matrix
  predict(ens, newdepths = c(10, 40), interval = 0.9)  # summary table
}
#>   depth     mean         sd    lower    upper lower_sim upper_sim
#> 1    10 22.99714 0.08382826 22.94379 23.05049  22.94379  23.05049
#> 2    40 19.27312 0.72744900 18.81017 19.73606  18.81017  19.73606
# }
```
