# Ingest an abstract into a KG via multi-extractor voting

Single-call equivalent of running
[`causal_llm_vote()`](https://hugomachadorodrigues.github.io/edaphos/reference/causal_llm_vote.md)
and then
[`causal_kg_add_edge()`](https://hugomachadorodrigues.github.io/edaphos/reference/causal_kg_add_edge.md)
on every surviving edge. Each edge gets a `source` tag of the form
`"<abstract_source> [vote(<voting>,n=<n_backends>)]"`, where
`n_backends` is the number of backends that asserted that edge, so the
provenance records both the underlying abstract and the size of the
agreement. The tag contains no `" | "`, which is the separator
[`causal_kg_add_edge()`](https://hugomachadorodrigues.github.io/edaphos/reference/causal_kg_add_edge.md)
uses when it merges the sources of a duplicate edge.

## Usage

``` r
causal_llm_ingest_abstract_voted(
  kg,
  abstract,
  source,
  backends,
  voting = c("weighted", "majority", "intersection"),
  min_support = NULL,
  threshold = NULL,
  weights = NULL,
  min_confidence = 0.5,
  timeout_sec = 120
)
```

## Arguments

- kg, abstract, source:

  See
  [`causal_llm_ingest_abstract()`](https://hugomachadorodrigues.github.io/edaphos/reference/causal_llm_ingest_abstract.md).

- backends, min_support, threshold, weights, timeout_sec:

  Forwarded to
  [`causal_llm_vote()`](https://hugomachadorodrigues.github.io/edaphos/reference/causal_llm_vote.md).

- voting:

  `"weighted"` (default), `"majority"` or `"intersection"`; see the
  section on the default.

- min_confidence:

  Claims whose `mean_confidence` is below this threshold are dropped
  before insertion.

## Value

The updated `edaphos_causal_kg`. A `claims` attribute carries the tidy
consensus data frame that was actually inserted (also available as
`voted_claims`), and a `per_backend` attribute carries the raw
per-backend claims for audit / debugging.

## Default voting rule

The default is `voting = "weighted"` with weights calibrated on the
package's extraction benchmark: when `weights` is `NULL`, each backend's
weight is its model's precision against the reviewed gold standard
([`causal_llm_vote_weights()`](https://hugomachadorodrigues.github.io/edaphos/reference/causal_llm_vote_weights.md)),
and `threshold` defaults to half their sum. On the 260-abstract
benchmark this rule, with the weights cross-fitted so no abstract is
scored by weights measured on it, reached F1 0.394 against 0.174 for a
2-of-3 majority (paired 95\\ bootstrap interval of the difference +0.159
to +0.282), and was indistinguishable from the best single model alone
(+0.017, interval -0.009 to +0.042); `data-raw/llm_vote_benchmark.R`
holds the pre-declared analysis and
`inst/extdata/llm_vote_benchmark.rds` its result. When a backend's model
is not in the benchmark, no calibrated weight exists for it: the call
says so in a message and falls back to `"majority"`. Pass `weights` to
weight backends yourself, or `voting = "majority"` for the previous
default.

## Examples

``` r
if (FALSE) { # interactive() && isTRUE(llm_kg_ollama_check(model = "gemma4:latest")$model_present) && nzchar(Sys.getenv("OPENAI_API_KEY"))
backends <- list(
  list(backend = "ollama",    model = "gemma4:latest"),
  list(backend = "openai",    model = "gpt-4o-mini")
)
kg <- causal_kg_new()
kg <- causal_llm_ingest_abstract_voted(
  kg,
  abstract = "Higher MAP drives SOC accumulation in Cerrado...",
  source   = "Ferreira 2021",
  backends = backends,
  voting   = "majority"
)
}
```
