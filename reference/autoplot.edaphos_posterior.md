# Default ggplot for an `edaphos_posterior`

Dispatches on the posterior's `query_type` to produce a suitable figure.
For `"effect"`, `"param"`, `"energy"` the plot is a posterior-draw
histogram with the posterior mean and a 95 % interval, one facet per
query cell when there is more than one; for `"map"` with a 2-D (rows x
columns) query shape, a three-panel mean / SD / 90 % interval-width
raster; for `"sample"`, `"feature"`, `"other"`, and a `"map"` whose
query shape is not 2-D (for example the per-site posterior that
[`as_edaphos_posterior()`](https://hugomachadorodrigues.github.io/edaphos/reference/as_edaphos_posterior.md)
builds from a
[`bhs_fit()`](https://hugomachadorodrigues.github.io/edaphos/reference/bhs_fit.md)),
a ribbon between the lowest and highest stored quantiles, indexed by
query position.

## Usage

``` r
autoplot.edaphos_posterior(object, ...)
```

## Arguments

- object:

  An `edaphos_posterior`.

- ...:

  Ignored (for S3 compatibility).

## Value

A `ggplot` object.

## Details

Requires the `ggplot2` package.
