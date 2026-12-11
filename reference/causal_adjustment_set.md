# Suggest a backdoor-adjustment set from a DAG

Wraps
[`dagitty::adjustmentSets()`](https://rdrr.io/pkg/dagitty/man/adjustmentSets.html)
and returns the adjustment set as a plain character vector — or `NULL`
if the effect is not identifiable.

## Usage

``` r
causal_adjustment_set(
  dag,
  exposure,
  outcome,
  type = c("minimal", "canonical", "all"),
  effect = c("direct", "total")
)
```

## Arguments

- dag:

  A `dagitty` DAG object.

- exposure:

  Character, name of the exposure variable.

- outcome:

  Character, name of the outcome variable.

- type:

  One of `"minimal"`, `"canonical"`, `"all"`; forwarded to
  [`dagitty::adjustmentSets()`](https://rdrr.io/pkg/dagitty/man/adjustmentSets.html).

- effect:

  One of `"direct"` or `"total"`; forwarded to
  [`dagitty::adjustmentSets()`](https://rdrr.io/pkg/dagitty/man/adjustmentSets.html).

## Value

A character vector of variable names to condition on (the first valid
set; `character(0)` when the empty set is valid), or `NULL` if no valid
set exists.

## Details

When `dagitty` finds more than one valid set (common with
`type = "minimal"` and always the case with `type = "all"` unless only
one set exists), only the first set in `dagitty`'s order is returned and
the others are not reported. Call
[`dagitty::adjustmentSets()`](https://rdrr.io/pkg/dagitty/man/adjustmentSets.html)
directly to see all of them.

## Examples

``` r
if (requireNamespace("dagitty", quietly = TRUE)) {
  dag <- causal_clorpt_dag()

  # `effect` decides WHICH estimand you are adjusting for, and the
  # default is "direct". That distinction is not cosmetic.
  #
  # Climate is exogenous in this DAG -- it has no parents at all --
  # so the TOTAL effect of Climate on SOC is not confounded by
  # anything, and the adjustment set is empty:
  dagitty::parents(dag, "Climate")
  causal_adjustment_set(dag, "Climate", "SOC", effect = "total")

  # The default asks a different question. Climate reaches SOC both
  # directly and through Organisms, so isolating the DIRECT effect
  # means blocking the indirect path:
  causal_adjustment_set(dag, "Climate", "SOC")   # effect = "direct"

  # Organisms is a CHILD of Climate, not a common cause of both.
  dagitty::children(dag, "Climate")

  # So do not read a non-empty adjustment set as "these are the
  # confounders". Conditioning on a mediator does not remove bias --
  # it changes the estimand from total to direct, and conditioning
  # on one when you wanted the total effect introduces bias rather
  # than removing it.
}
#> [1] "Organisms"  "SOC"        "Weathering"
```
