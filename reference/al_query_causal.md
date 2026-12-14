# Causal Active Learning: query the next sample(s) that most reduce the uncertainty of a targeted causal effect

Closes the loop between Pillar 1 (causal identification via backdoor
adjustment) and Pillar 5 (autonomous active learning): instead of
choosing candidates by marginal-Y uncertainty (classical AL), we choose
by expected shrinkage of `Var(beta_hat_{X->Y})`.

## Usage

``` r
al_query_causal(
  data,
  pool,
  dag,
  exposure,
  outcome,
  adjustment = NULL,
  n_select = 5L,
  strategy = c("leverage", "bootstrap"),
  B = 200L,
  seed = NULL
)
```

## Arguments

- data:

  Data frame with the exposure, outcome and adjustment columns (the
  current labelled set).

- pool:

  Data frame with the same columns as `data`; the unlabelled candidate
  pool to query.

- dag:

  A `dagitty` DAG.

- exposure, outcome:

  Character; column names of the causal query.

- adjustment:

  Optional character vector of adjustment-set columns. Inferred from
  `dag` via
  [`causal_adjustment_set()`](https://hugomachadorodrigues.github.io/edaphos/reference/causal_adjustment_set.md)
  when `NULL`.

- n_select:

  Integer; how many top candidates
  [`print()`](https://rdrr.io/r/base/print.html) shows as the
  recommended next samples. Default `5L`. The returned frame always
  ranks the whole pool.

- strategy:

  One of `"leverage"` (closed-form Sherman-Morrison update of the OLS
  variance of the exposure coefficient; fast, deterministic) or
  `"bootstrap"` (re-bootstrap `Var(beta_hat)` once per candidate). The
  bootstrap adds each candidate with its outcome set to the current OLS
  prediction, because the true outcome of an unsampled site is unknown;
  any outcome values in `pool` are ignored. `"bootstrap"` costs
  `B * (|pool| + 1)` OLS fits and its ranking is a Monte-Carlo estimate,
  so raise `B` until the ordering stabilises before reading anything
  into it.

- B:

  Bootstrap replications when `strategy = "bootstrap"`.

- seed:

  RNG seed for bootstrap reproducibility.

## Value

A data frame with one row per candidate, columns `pool_index`,
`leverage` (hat value \\h\\ of the candidate under the current design)
and `expected_var_reduction` (the expected relative reduction of
`Var(beta_hat)` for the exposure, in `[0, 1)`), sorted by descending
expected reduction. The top-`n_select` rows are the recommended next
samples.

## Examples

``` r
# \donttest{
if (requireNamespace("dagitty", quietly = TRUE)) {
  # 80 labelled sites, 200 unlabelled candidates. The question is not
  # "where is SOC uncertain?" but "how hard does rainfall push SOC?".
  set.seed(11)
  i_d  <- sample(nrow(br_cerrado), 80)
  cols <- c("map_mm", "elev", "twi", "ndvi", "soc")
  dat  <- br_cerrado[i_d, cols]
  pool <- br_cerrado[-i_d, cols][1:200, ]

  # On 80 sites the effect is not distinguishable from zero (t = 0.79).
  # That is the situation this bridge exists for. (Inside a guarded
  # block nothing auto-prints, hence the explicit print() calls.)
  cf <- summary(stats::lm(soc ~ map_mm + elev + ndvi, dat))$coefficients
  print(round(cf["map_mm", c("Estimate", "Std. Error", "t value")], 5))

  dag <- dagitty::dagitty(
    "dag { elev -> map_mm ; elev -> soc ; twi -> soc ;
           map_mm -> ndvi ; map_mm -> soc ; ndvi -> soc }")
  q <- al_query_causal(dat, pool, dag, exposure = "map_mm",
                       outcome = "soc", n_select = 5L)
  print(q)

  # The set is inferred for the DIRECT effect, so the mediator ndvi is
  # in it while twi, which opens no backdoor path, is not.
  print(attr(q, "adjustment"))

  # Row names are inherited from `pool`, `pool_index` is the position
  # in it. Use the column; as.integer(rownames(q)) is a different row.
  print(c(rowname     = rownames(q)[1],
          pool_index  = q$pool_index[1],
          resolves_to = rownames(pool)[q$pool_index[1]]))

  # The ranking is a property of the design matrix alone: blank out
  # every outcome in the pool and it does not move one place.
  pool_na <- pool; pool_na$soc <- NA_real_
  print(identical(q$pool_index,
                  al_query_causal(dat, pool_na, dag, exposure = "map_mm",
                                  outcome = "soc")$pool_index))   # TRUE

  # The criterion rewards exposure values the adjustment set does not
  # already explain: four of the top five sit at the 94th-100th
  # percentile of map_mm, and row 171 at its minimum.
  top <- utils::head(q$pool_index, 5)
  pct <- function(cc, i) round(100 * mean(pool[[cc]] <= pool[[cc]][i]))
  print(t(sapply(top, function(i)
    c(row = i, map_mm = pct("map_mm", i), elev = pct("elev", i),
      ndvi = pct("ndvi", i)))))

  # Classical Pillar 5 asks a different question of the same pool and
  # gets a disjoint answer: 0 of its 5 picks are in the causal top 5.
  set.seed(3)
  m <- al_fit(dat, target = "soc",
              covariates = c("map_mm", "elev", "twi", "ndvi"), seed = 3)
  print(length(intersect(top, al_query(m, pool, n = 5,
                                       strategy = "uncertainty"))))

  # `leverage` is the hat value h, which counts information about EVERY
  # coefficient (intercept and adjustment set included). It is not the
  # ranking criterion: its rank correlation with the exposure-specific
  # `expected_var_reduction` is 0.19 here, and the two top fives share
  # a single site.
  print(stats::cor(rank(q$leverage), rank(q$expected_var_reduction)))
  print(length(intersect(top,
                         utils::head(q$pool_index[order(-q$leverage)], 5))))

  # strategy = "bootstrap" re-bootstraps Var(beta_hat) once per
  # candidate, adding it at its predicted outcome (its true value is
  # unknown before sampling). At B = 100 the answer is Monte-Carlo
  # noise: three seeds give three orderings of the same five
  # candidates, none of them the closed-form one. Raise B until the
  # ordering stops moving.
  ord <- function(s) al_query_causal(dat, pool[1:5, ], dag,
                                     exposure = "map_mm",
                                     outcome  = "soc",
                                     strategy = "bootstrap",
                                     B = 100L, seed = s)$pool_index
  print(rbind(seed1 = ord(1), seed2 = ord(2), seed3 = ord(3),
              leverage = al_query_causal(dat, pool[1:5, ], dag,
                                         exposure = "map_mm",
                                         outcome  = "soc")$pool_index))
}
#>   Estimate Std. Error    t value 
#>    0.00230    0.00291    0.79033 
#> <edaphos_causal_al_query>  (Pillar 1 x Pillar 5 bridge)
#>   target effect : map_mm -> soc
#>   adjustment    : elev, ndvi
#>   strategy      : leverage
#>   n_select      : 5
#>   top-5 candidates:
#>     pool_index   leverage expected_var_reduction
#> 87          82 0.13628302             0.07078762
#> 177        167 0.10218365             0.06021162
#> 134        126 0.09022698             0.05980585
#> 135        127 0.08892773             0.05956687
#> 181        171 0.11780955             0.05932283
#> [1] "elev" "ndvi"
#>     rowname  pool_index resolves_to 
#>        "87"        "82"        "87" 
#> [1] TRUE
#>      row map_mm elev ndvi
#> [1,]  82     96   24   24
#> [2,] 167     94   25   43
#> [3,] 126    100   32   66
#> [4,] 127     98   36   43
#> [5,] 171      0   44   86
#> [1] 0
#> [1] 0.1888187
#> [1] 1
#>          [,1] [,2] [,3] [,4] [,5]
#> seed1       1    4    5    2    3
#> seed2       3    4    2    1    5
#> seed3       4    2    1    5    3
#> leverage    1    4    2    5    3
# }
```
