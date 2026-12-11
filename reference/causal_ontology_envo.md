# Load an ENVO ontology from a local .obo file

Parses a downloaded Environmental Ontology (ENVO) OBO file via the
optional `ontologyIndex` Suggests dependency and returns a tidy
vocabulary frame. Download ENVO from
<https://obofoundry.org/ontology/envo.html>.

## Usage

``` r
causal_ontology_envo(path)
```

## Arguments

- path:

  Path to an `envo.obo` file.

## Value

A data frame with columns `id`, `term`, `label`.

## Examples

``` r
# \donttest{
# ENVO is not bundled with edaphos. Download the OBO release from
# https://obofoundry.org/ontology/envo.html; parsing it needs the
# optional `ontologyIndex` package: without it the function stops
# rather than falling back to a partial parse. This three-term file
# stands in for the release.
if (requireNamespace("ontologyIndex", quietly = TRUE) &&
    requireNamespace("igraph", quietly = TRUE)) {
  obo <- tempfile(fileext = ".obo")
  writeLines(c(
    "format-version: 1.2", "",
    "[Term]", "id: ENVO:00001998", "name: soil", "",
    "[Term]", "id: ENVO:00002259", "name: agricultural soil",
    "is_a: ENVO:00001998 ! soil", "",
    "[Term]", "id: ENVO:00002007", "name: sediment"
  ), obo)
  envo <- causal_ontology_envo(obo)
  print(head(envo))

  # Unlike causal_ontology_cerrado(), every row carries a persistent
  # ENVO id, so an alignment made against it stays traceable to a
  # versioned ontology release.
  #
  # Most ENVO classes have nothing to do with pedometry, and the
  # fuzzy tier will cheerfully map a soil node onto one of them.
  # Filter the vocabulary down first, and leave fuzzy switched off.
  soil_vocab <- envo[grepl("soil|sediment", envo$term), ]
  kg <- causal_kg_new()
  kg <- causal_kg_add_edge(kg, "sediment", "soil", source = "Paper A")
  print(causal_kg_alignment(kg, vocab = soil_vocab,
                            method = c("exact", "substring")))
}
#>                          id              term             label
#> ENVO:00001998 ENVO:00001998              soil              soil
#> ENVO:00002259 ENVO:00002259 agricultural_soil agricultural soil
#> ENVO:00002007 ENVO:00002007          sediment          sediment
#>   original canonical method distance
#> 1 sediment  sediment  exact        0
#> 2     soil      soil  exact        0
# }
```
