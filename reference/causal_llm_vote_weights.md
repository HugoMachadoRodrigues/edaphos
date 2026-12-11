# Calibrated voting weights from the extraction benchmark

Returns, for each model, its precision against the reviewed 350-claim
gold standard of the package's extraction benchmark
(`inst/extdata/llm_benchmark_v2.rds`, built by
`data-raw/llm_benchmark_v2_run.R`). These are the weights
[`causal_llm_ingest_abstract_voted()`](https://hugomachadorodrigues.github.io/edaphos/reference/causal_llm_ingest_abstract_voted.md)
uses by default. A model that was not benchmarked has no calibrated
weight, and the function refuses it rather than guess one.

## Usage

``` r
causal_llm_vote_weights(models = NULL)
```

## Arguments

- models:

  Character vector of model names as passed to Ollama (for example
  `"qwen3.6:latest"`). `NULL` returns every benchmarked model.

## Value

A named numeric vector of weights, in the order of `models`.

## See also

[`causal_llm_ingest_abstract_voted()`](https://hugomachadorodrigues.github.io/edaphos/reference/causal_llm_ingest_abstract_voted.md),
[`causal_llm_vote()`](https://hugomachadorodrigues.github.io/edaphos/reference/causal_llm_vote.md).

## Examples

``` r
causal_llm_vote_weights()
#>  gemma4:latest    llama3.1:8b qwen3.6:latest 
#>     0.11309524     0.01369863     0.29082426 
causal_llm_vote_weights(c("qwen3.6:latest", "gemma4:latest"))
#> qwen3.6:latest  gemma4:latest 
#>      0.2908243      0.1130952 
```
