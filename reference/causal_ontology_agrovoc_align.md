# Live AGROVOC alignment for a vector of free-text terms

For each input `term`, queries the AGROVOC SPARQL endpoint for concepts
whose English `skos:prefLabel` contains the term (`skos:altLabel` is not
searched), ranks the matches by Levenshtein distance to the term, and
returns the best hit. Terms are lower-cased and trimmed before
duplicates are removed, so each distinct term is queried and returned
once. Results are cached on disk via `cache_path` so that repeated runs
over the same vocabulary do not re-query FAO: a hit, or a successful
query that found nothing, is cached; a request that failed (network
error, timeout) is not, so the next run retries it.

## Usage

``` r
causal_ontology_agrovoc_align(
  terms,
  cache_path = NULL,
  max_per_term = 5L,
  endpoint = "https://agrovoc.fao.org/sparql",
  timeout_sec = 60L,
  verbose = FALSE
)
```

## Arguments

- terms:

  Character vector of free-text terms (typically the nodes of a
  Knowledge Graph).

- cache_path:

  Optional `.rds` file path. When supplied, the function reads cached
  matches on entry and writes updated matches on exit.

- max_per_term:

  Integer — how many candidates to request per term (AGROVOC query
  LIMIT). The best one is kept.

- endpoint:

  Override the SPARQL endpoint URL.

- timeout_sec:

  Per-query timeout.

- verbose:

  Logical — print one line per queried term.

## Value

A data frame with columns `term` (input), `uri` (AGROVOC concept),
`label` (AGROVOC pref label), `distance` (Levenshtein of lowercased
label vs term).

## Examples

``` r
# \donttest{
# Live SPARQL over HTTP: one round trip per uncached term, several
# seconds each. In real use, point `cache_path` at a location that
# survives the session -- tempdir() is a fresh directory every time R
# starts, so a cache written there never gets read back.
cache <- file.path(tempdir(), "agrovoc_cache.rds")
ag <- causal_ontology_agrovoc_align(
  c("soil organic carbon", "gibbsite"),
  cache_path = cache, timeout_sec = 10, verbose = TRUE
)
#> [agrovoc] soil organic carbon            -> soil organic carbon  (d=0)
#> [agrovoc] gibbsite                       -> <none>  (d=NA)
ag
#>                                    term
#> soil organic carbon soil organic carbon
#> 1                              gibbsite
#>                                                            uri
#> soil organic carbon http://aims.fao.org/aos/agrovoc/c_389fe908
#> 1                                                         <NA>
#>                                   label distance
#> soil organic carbon soil organic carbon        0
#> 1                                  <NA>       NA

# `distance` is the Levenshtein distance between the AGROVOC pref
# label and the query, not a confidence. Zero means the label
# repeats the query verbatim; a large value means AGROVOC returned
# a much longer label that merely contains the query as a
# substring. Filter on it before trusting the mapping.
subset(ag, !is.na(uri) & distance <= 3)
#>                                    term
#> soil organic carbon soil organic carbon
#>                                                            uri
#> soil organic carbon http://aims.fao.org/aos/agrovoc/c_389fe908
#>                                   label distance
#> soil organic carbon soil organic carbon        0

# A failed request (endpoint outage, timeout) returns an NA row but
# is not written to the cache, so the next run retries that term.
unlink(cache)

# Terms are lower-cased and trimmed before de-duplication, so two
# spellings of one concept give one query and one row.
nrow(causal_ontology_agrovoc_align(c("gibbsite", "Gibbsite"),
                                   timeout_sec = 10))
#> [1] 1
# }
```
