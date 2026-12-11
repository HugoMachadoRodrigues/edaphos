# Locate the evidence of a claim in its abstract

Finds each evidence string verbatim in its text and returns its
character positions, so a claim can be tied to an exact span. Runs of
whitespace (spaces, tabs, line breaks) match each other; every other
character must match exactly, case included. Nothing is matched
approximately: an evidence string that paraphrases the text has no span.

## Usage

``` r
llm_evidence_span(evidence, text)
```

## Arguments

- evidence:

  Character vector of evidence strings.

- text:

  Character vector of texts, recycled to the length of `evidence`.

## Value

A data frame with one row per evidence string and integer columns
`start` and `end`, 1-based and inclusive, so that
`substr(text, start, end)` returns the matched passage. Both are `NA`
when the evidence is missing, empty or not found verbatim. When it
occurs more than once, the first occurrence is returned.

## See also

[`llm_annotation_launch()`](https://hugomachadorodrigues.github.io/edaphos/reference/llm_annotation_launch.md),
which records these spans when an annotation is saved.

## Examples

``` r
txt <- "Liming raised pH. Under no-till, SOC   increased by 12%."
llm_evidence_span(c("SOC increased by 12%", "SOC rose"), txt)
#>   start end
#> 1    34  55
#> 2    NA  NA
```
