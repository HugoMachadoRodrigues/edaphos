# Query the AGROVOC SPARQL endpoint

Thin wrapper around the FAO AGROVOC SPARQL endpoint
(<https://agrovoc.fao.org/sparql>). The endpoint is **public and
keyless** and returns RDF/JSON.

## Usage

``` r
causal_ontology_agrovoc(
  query,
  limit = 10L,
  timeout_sec = 60L,
  endpoint = "https://agrovoc.fao.org/sparql"
)
```

## Arguments

- query:

  Character concept label to search for (e.g. `"soil organic carbon"`).
  Matched case-insensitively as a substring of each concept's English
  `skos:prefLabel`.

- limit:

  Integer, max number of matches returned.

- timeout_sec:

  Request timeout (seconds).

- endpoint:

  Override the default AGROVOC SPARQL endpoint URL (mirror / proxy).

## Value

A data frame with columns `uri` (AGROVOC concept URI), `term` (canonical
lower-snake-case label) and `label` (the English `skos:prefLabel` as
AGROVOC spells it).

## Examples

``` r
# \donttest{
# A live query; try() keeps an unreachable endpoint from being an error.
try(causal_ontology_agrovoc("soil organic carbon", limit = 5,
                            timeout_sec = 10))
#> Error in httr2::req_perform(req) : Failed to perform HTTP request.
#> Caused by error in `curl::curl_fetch_memory()`:
#> ! Timeout was reached [agrovoc.fao.org]:
#> Operation timed out after 10001 milliseconds with 0 bytes received
# }
```
