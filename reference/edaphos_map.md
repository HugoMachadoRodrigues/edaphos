# Map a fitted model over a covariate raster, with its uncertainty

The step from a fitted model to a soil map. `edaphos_map()` takes a
fitted model and the covariates at the places to be mapped, predicts at
every place, and returns the prediction together with its uncertainty in
the same form it was given: a raster in, a raster out; points in, points
out.

## Usage

``` r
edaphos_map(
  fit,
  covariates,
  probs = c(0.05, 0.5, 0.95),
  coords = NULL,
  n_draws = 500L,
  chunk_size = 50000L,
  ...
)
```

## Arguments

- fit:

  A fitted model; see *Supported models*.

- covariates:

  Where to predict. One of

  - a
    [`terra::SpatRaster`](https://rspatial.github.io/terra/reference/SpatRaster-class.html)
    whose layer names match the model's covariates,

  - an `sf` object of points, or

  - a data frame carrying the covariates (and the coordinates, for a
    model that uses them).

- probs:

  Quantile levels to report, each strictly between 0 and 1.

- coords:

  Names of the two coordinate columns (x, then y). Defaults to the names
  the fit recorded, else `c("x", "y")`.

- n_draws:

  Posterior draws per location, for
  [`bhs_fit()`](https://hugomachadorodrigues.github.io/edaphos/reference/bhs_fit.md)
  models.

- chunk_size:

  Locations predicted per batch. Lower it if memory runs short on a
  large raster.

- ...:

  Passed to the model's
  [`predict()`](https://rdrr.io/r/stats/predict.html) method.

## Value

The same kind of object as `covariates`:

- a `SpatRaster` with layers `mean`, `sd` and one `q<level>` per
  probability (`q5`, `q50`, `q95` by default),

- an `sf` object, or a data frame, with those columns appended.

Locations where any covariate is missing get `NA`. The attribute
`"edaphos_map"` records the model class, where the uncertainty comes
from, and how many locations were predicted.

## Supported models

Each model reports the uncertainty it actually has. Nothing is filled
in.

|  |  |
|----|----|
| Model | `sd` and quantiles come from |
| [`bhs_fit()`](https://hugomachadorodrigues.github.io/edaphos/reference/bhs_fit.md) (Pillar 7) | exact conditional predictive draws, kriging variance included |
| [`al_fit()`](https://hugomachadorodrigues.github.io/edaphos/reference/al_fit.md) (Pillar 5) | the quantile regression forest's conditional quantiles |
| [`stats::lm()`](https://rdrr.io/r/stats/lm.html) | the prediction interval (t distribution, residual variance included) |
| [`ranger::ranger()`](http://imbs-hl.github.io/ranger/reference/ranger.md) with `quantreg = TRUE` | its conditional quantiles |
| [`stats::glm()`](https://rdrr.io/r/stats/glm.html) | nothing: only `mean`, on the response scale |
| anything else whose `predict(fit, newdata)` returns one number per row | nothing: only `mean` is returned |

For a model in the last row the map has a `mean` layer only. A map
without an uncertainty layer is reported as such rather than given a
made-up one.

## Coordinates

A raster's cell centres are added to each row as columns named `coords`.
A model that uses location (Pillar 7) needs them under the names it was
trained with; `edaphos_map()` takes those names from the fit, so
`coords` only needs setting for a model that does not record them. The
coordinates must be in the same reference system the model was trained
in.

## Examples

``` r
# A synthetic 45 x 45 covariate grid that ships with the package.
data(br_cerrado)
set.seed(1)
train <- br_cerrado[sample(nrow(br_cerrado), 60), ]
fit <- lm(soc ~ elev + slope + twi + map_mm + ndvi, data = train)

# Data frame in, data frame out:
out <- edaphos_map(fit, br_cerrado)
head(out[, c("x", "y", "mean", "sd", "q5", "q95")])
#>           x   y     mean       sd        q5      q95
#> 1 -47.95000 -16 24.29697 3.636529 18.211000 30.38293
#> 2 -47.94205 -16 21.72837 3.386967 16.060063 27.39668
#> 3 -47.93409 -16 17.56498 3.328158 11.995092 23.13487
#> 4 -47.92614 -16 20.73896 3.515765 14.855096 26.62282
#> 5 -47.91818 -16 13.30817 3.426212  7.574177 19.04215
#> 6 -47.91023 -16 23.59851 3.445636 17.832014 29.36500

# Raster in, raster out:
if (requireNamespace("terra", quietly = TRUE)) {
  r <- terra::rast(br_cerrado[, c("x", "y", "elev", "slope", "twi",
                                  "map_mm", "ndvi")], type = "xyz",
                   crs = "EPSG:4326")
  m <- edaphos_map(fit, r)
  m
  terra::plot(m[[c("mean", "sd")]])
}
```
