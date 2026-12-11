# Query the SciELO literature corpus

Searches SciELO Brazil (the journals whose DOIs SciELO registers under
the prefix `10.1590`) for articles matching `query`, through the public,
keyless **Crossref REST API**, and returns a tidy data frame of
abstracts ready for LLM extraction via
[`causal_llm_ingest_corpus()`](https://hugomachadorodrigues.github.io/edaphos/reference/causal_llm_ingest_corpus.md).
Only records that expose an abstract are requested, sorted by Crossref
relevance. A record repeated across result pages is kept once; to merge
with other sources, pass the combined frame to
[`causal_corpus_deduplicate()`](https://hugomachadorodrigues.github.io/edaphos/reference/causal_corpus_deduplicate.md).

## Usage

``` r
causal_corpus_scielo(
  query,
  max_results = 50L,
  from_year = NULL,
  to_year = NULL,
  host = "api.crossref.org",
  timeout_sec = 120
)
```

## Arguments

- query:

  Character search string, passed to Crossref's `query` parameter.

- max_results:

  Integer cap on the number of articles fetched. The function pages
  through the API (cursor-based, up to 1000 results per page) until
  `max_results` or the result set is exhausted.

- from_year, to_year:

  Optional integer year filters on the publication date (inclusive).

- host:

  Endpoint host (default `"api.crossref.org"`; override for a mirror or
  for testing).

- timeout_sec:

  Request timeout (seconds).

## Value

A data frame with columns `source` (the DOI), `title`, `abstract`,
`year`, `doi`, `url`. When the API cannot be reached a warning is raised
and an empty frame with the same columns is returned.

## Details

The SciELO ArticleMeta API that earlier versions called has no keyword
search (`/api/v1/article/?q=` answers HTTP 404), so those versions
always returned an empty corpus with a warning.

Coverage is therefore what Crossref holds for that prefix: SciELO
collections that register DOIs under another prefix are not searched,
and the search runs over Crossref's metadata (titles, authors, journal),
not over the full text. Abstracts arrive as JATS XML and are reduced to
plain text.

## Examples

``` r
# \donttest{
cerrado <- causal_corpus_scielo("Cerrado soil organic carbon",
                                max_results = 5, timeout_sec = 10)
head(cerrado[, c("source", "title", "year")])
#>                            source
#> 1 10.1590/1983-21252025v3812508rc
#> 2   10.1590/1983-40632022v5272513
#> 3 10.1590/s0100-06832010000300032
#> 4 10.1590/s1519-69842006000400010
#> 5    10.1590/01000683rbcs20150048
#>                                                                                                                                                   title
#> 1                                                  Soil aggregation and organic carbon under different management systems in the cerrado of Mato Grosso
#> 2                                    Alteration of the organic matter fractions in soil cultivated with sugarcane in the Cerrado-Amazon transition zone
#> 3                                                        Labile and stable fractions of soil organic matter under management systems and native cerrado
#> 4 Soil characteristics of a hyperseasonal cerrado compared to a seasonal cerrado and a floodplain grassland: implications for plant community structure
#> 5                                                                SOIL ORGANIC MATTER FRACTIONS IN PRESERVED AND DISTURBED WETLANDS OF THE CERRADO BIOME
#>   year
#> 1 2025
#> 2 2022
#> 3 2010
#> 4 2006
#> 5 2015
# }
```
