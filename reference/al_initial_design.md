# Initial sampling design via Conditioned Latin Hypercube (cLHS)

Picks an initial labeled subset from a pool of candidate locations using
Conditioned Latin Hypercube Sampling (Minasny & McBratney 2006). cLHS
spreads the sample uniformly across the joint distribution of the
covariates, which is a strong starting point before any model is fit.

## Usage

``` r
al_initial_design(pool, covariates, n = 20L, seed = NULL, iter = 10000L)
```

## Arguments

- pool:

  Data frame of candidate locations. Must contain the `covariates`
  columns; rows with any `NA` in those columns are dropped prior to
  optimisation.

- covariates:

  Character vector with covariate column names.

- n:

  Integer, number of initial samples to select.

- seed:

  Optional integer for reproducibility.

- iter:

  Integer, cLHS optimiser iterations (default 1e4 follows
  [`clhs::clhs`](https://rdrr.io/pkg/clhs/man/clhs.html) default — use a
  smaller value for quick prototyping).

## Value

Integer vector with row indices of `pool` that form the initial labeled
set.

## Details

This is the *seed* step of the Pillar 5 closed-loop Active Learning
workflow — the subsequent iterations replace random exploration by
uncertainty-guided exploitation (see
[`al_query()`](https://hugomachadorodrigues.github.io/edaphos/reference/al_query.md)
/
[`al_loop()`](https://hugomachadorodrigues.github.io/edaphos/reference/al_loop.md)).

## References

Minasny B, McBratney AB (2006). A conditioned Latin hypercube method for
sampling in the presence of ancillary information. *Computers &
Geosciences* 32, 1378-1388.

## Examples

``` r
# \donttest{
  # br_cerrado is a synthetic grid shipped with the package.
  idx <- al_initial_design(br_cerrado, covariates = c("elev", "ndvi"),
                           n = 15, seed = 1, iter = 500)
  head(br_cerrado[idx, ])
#>              x         y   elev slope    twi map_mm  ndvi   soc
#> 652  -47.78295 -15.90455  921.3 20.00 11.047 1469.9 0.424 17.44
#> 287  -47.82273 -15.95909  749.9 20.00 14.613 1414.2 0.559 21.70
#> 167  -47.70341 -15.97955 1061.1 20.00  6.665 1655.4 0.456 19.92
#> 389  -47.72727 -15.94545 1029.9 20.00  6.297 1614.8 0.474 12.61
#> 836  -47.75114 -15.87727 1097.9 16.37  4.693 1550.4 0.496 12.37
#> 1714 -47.92614 -15.74091  910.2 19.68  8.063 1196.8 0.509 13.09
# }
```
