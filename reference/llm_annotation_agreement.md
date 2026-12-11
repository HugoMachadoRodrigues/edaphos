# Agreement between two annotations of the same abstracts

Compares two sets of causal claims made on the same abstracts, for
instance an author's annotation against an independent annotator's, or a
review of drafts against an annotation from scratch. A claim is
identified by its abstract, cause and effect, after the labels are
canonicalised as in the extraction benchmark.

## Usage

``` r
llm_annotation_agreement(
  a,
  b,
  ids = NULL,
  keep_status_a = c("accepted", "edited", "added", NA),
  keep_status_b = c("accepted", "edited", "added", NA),
  n_boot = 2000L,
  seed = 1L
)
```

## Arguments

- a, b:

  Paths to JSONL annotation files, or lists of records, as written by
  [`llm_annotation_launch()`](https://hugomachadorodrigues.github.io/edaphos/reference/llm_annotation_launch.md)
  or
  [`llm_annotation_export()`](https://hugomachadorodrigues.github.io/edaphos/reference/llm_annotation_export.md).

- ids:

  Abstract identifiers to compare. `NULL` compares the abstracts present
  in both.

- keep_status_a, keep_status_b:

  Claim statuses that count as asserted. `NA` stands for a claim without
  a status (an exported gold standard). Set `"draft"` to score a file of
  machine drafts.

- n_boot:

  Bootstrap draws over abstracts for the interval of the positive
  specific agreement.

- seed:

  Seed for the bootstrap.

## Value

A list with `summary`, a one-row data frame (`n_abstracts`, `n_a`,
`n_b`, `n_both`, `psa` with `psa_lo` and `psa_hi`, `polarity_agreement`,
`polarity_kappa`, `any_claim_kappa`), and `per_abstract`, one row per
abstract with the counts.

## Details

Relation annotation has no fixed set of negative items, so Cohen's kappa
over claims is undefined; the standard measure is the positive specific
agreement, which equals the F1 score of one annotation scored against
the other and approaches kappa when negatives are many (Hripcsak and
Rothschild 2005,
[doi:10.1197/jamia.M1733](https://doi.org/10.1197/jamia.M1733) ). Kappa
is reported where it is defined: on whether an abstract has any claim at
all, and on the polarity of the claims both annotations share.

## See also

[`llm_evidence_span()`](https://hugomachadorodrigues.github.io/edaphos/reference/llm_evidence_span.md).

## Examples

``` r
a <- list(list(abstract_id = "A1", claims = data.frame(
            cause = c("liming", "no_tillage"), effect = c("ph", "soc"),
            polarity = c("+", "+"))),
          list(abstract_id = "A2", claims = list()))
b <- list(list(abstract_id = "A1", claims = data.frame(
            cause = "liming", effect = "ph", polarity = "+")),
          list(abstract_id = "A2", claims = list()))
llm_annotation_agreement(a, b, n_boot = 200)$summary
#>   n_abstracts n_a n_b n_both       psa    psa_lo    psa_hi polarity_agreement
#> 1           2   2   1      1 0.6666667 0.6666667 0.6666667                  1
#>   polarity_kappa any_claim_kappa
#> 1             NA               1
```
