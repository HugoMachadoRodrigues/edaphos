# One-line summary of a Knowledge Graph

Structural and statistical overview of an `edaphos_causal_kg`: node /
edge / source counts, confidence quantiles, DAG-ness and the most
prolific source. Useful as the first thing to print after a large
[`causal_llm_ingest_corpus()`](https://hugomachadorodrigues.github.io/edaphos/reference/causal_llm_ingest_corpus.md)
run.

## Usage

``` r
# S3 method for class 'edaphos_causal_kg'
summary(object, ...)
```

## Arguments

- object:

  An `edaphos_causal_kg`.

- ...:

  Unused; present for S3 dispatch.

## Value

An `edaphos_causal_kg_summary` list (printed with a custom method)
carrying the raw numbers.

## Examples

``` r
if (requireNamespace("igraph", quietly = TRUE)) {
  kg <- causal_kg_new()
  kg <- causal_kg_add_edge(kg, "precipitation", "ndvi",
                           source = "Jenny 1941", confidence = 0.9)
  kg <- causal_kg_add_edge(kg, "ndvi", "soc",
                           source = "Minasny et al. 2017",
                           confidence = 0.8)
  summary(kg)
}
#> <edaphos_causal_kg_summary>
#>   nodes      : 3
#>   edges      : 2
#>   sources    : 2 unique
#>   DAG        : yes
#>   confidence : min=0.80  q25=0.83  med=0.85  q75=0.88  max=0.90
#>   top source : Jenny 1941  (1 edges)
```
