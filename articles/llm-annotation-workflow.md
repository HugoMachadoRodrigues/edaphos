# Scaling the gold standard from 72 to 300+ claims

## Why scale the gold standard

The first extraction benchmark (the web-only [LLM-KG benchmark
article](https://hugomachadorodrigues.github.io/edaphos/articles/llm-kg-benchmark.html),
not a package vignette) runs on 30 synthetic abstracts × 72 claims –
enough to validate the infrastructure, not enough for a paper. With a
few hundred claims annotated on **real** abstracts from OpenAlex /
SciELO:

- The confidence interval on F1 narrows roughly as one over the square
  root of the number of claims – narrow enough to declare differences
  between backends.
- With subgroups by topic (management, climate, texture, …) each cell
  holds at least 30 claims, the statistical minimum for subgroup
  analysis.
- Claims in real abstracts expose each LLM’s idiosyncrasies with real
  pedological jargon (Latin names of grass species, WRB acronyms, etc.).

Pre-annotation plus review is meant to make that a matter of hours
rather than days.

**Status: done once.** This workflow produced the shipped
`inst/extdata/cerrado_gold_standard_v2.jsonl`: 350 claims over 169 of
the 260 open-licence abstracts in `cerrado_gold_v2_corpus.jsonl` (the
other 91 carry none), with every accept, edit, reject and add decision
in `cerrado_gold_v2_review_audit.csv`. The benchmark on it is
`data-raw/llm_benchmark_v2_run.R`, whose results ship as
`llm_benchmark_v2.rds`.

------------------------------------------------------------------------

## The three-step workflow

    ┌────────────────────────┐
    │  corpus.jsonl          │   (fetched from OpenAlex/SciELO)
    │  abstracts only        │
    └───────────┬────────────┘
                │  llm_preannotate()
                ▼
    ┌────────────────────────┐
    │  draft_gold.jsonl      │   (Gemma 4 extractions, status="draft")
    └───────────┬────────────┘
                │  llm_annotation_launch()
                ▼
    ┌────────────────────────┐
    │  reviewed.jsonl        │   (human accept / edit / reject / add)
    └───────────┬────────────┘
                │  llm_annotation_export()
                ▼
    ┌────────────────────────┐
    │  gold_v2_final.jsonl   │   (publication-grade, drafts removed)
    └────────────────────────┘

------------------------------------------------------------------------

## Step 1 – Build the corpus

Option A (production): fetch 100-300 real abstracts on Cerrado
pedogenesis from OpenAlex:

``` r

library(edaphos)

# OpenAlex -- orthogonal queries to cover the domain
queries <- c(
  "cerrado AND (pedogenesis OR soil formation)",
  "cerrado AND soil organic carbon",
  "(cerrado OR savanna) AND (clay OR texture) AND soil",
  "cerrado AND (land use change OR deforestation) AND soil"
)
corpus_list <- lapply(queries, function(q) {
  causal_corpus_openalex(q, max_results = 50L)
})
corpus <- do.call(rbind, corpus_list)
corpus <- causal_corpus_deduplicate(corpus)   # drop DOI duplicates
nrow(corpus)  # ~180-200 unique abstracts

# Convert to the schema the pre-annotator expects
corpus_records <- lapply(seq_len(nrow(corpus)), function(i) {
  list(
    abstract_id   = paste0("OA_", sprintf("%04d", i)),
    title         = corpus$title[i],
    abstract_text = corpus$abstract[i],
    year          = corpus$year[i],
    doi           = corpus$doi[i]
  )
})
# Write JSONL
con <- file("cerrado_corpus_openalex_2026.jsonl", "w")
for (r in corpus_records) writeLines(
  jsonlite::toJSON(r, auto_unbox = TRUE), con)
close(con)
```

Option B (demo): use the 30 synthetic abstracts already shipped:

``` r

# Produces inst/extdata/cerrado_gold_standard_v1_draft.jsonl
source("data-raw/annotation_tool_demo.R")
```

------------------------------------------------------------------------

## Step 2 – Pre-annotation with Gemma 4

[`llm_preannotate()`](https://hugomachadorodrigues.github.io/edaphos/reference/llm_preannotate.md)
reads the corpus and writes a draft in which every claim has
`status = "draft"`, so the reviewer knows it came from the LLM and not
from a person:

``` r

llm_preannotate(
  corpus      = "cerrado_corpus_openalex_2026.jsonl",
  backend     = "ollama",          # local, free
  model       = "gemma4:latest",
  output_path = "draft_gold_v2.jsonl",
  cache_dir   = "~/.cache/edaphos_annotation",
  verbose     = TRUE
)
```

With Ollama running and `gemma4:latest` pulled, 100 abstracts take about
25 minutes. `cache_dir` makes the run resume-safe – if the process dies,
re-run it and it skips the cache hits.

**No Ollama?** Use the deterministic fallback:

``` r

llm_preannotate(corpus, backend = "simulator",
                 output_path = "draft_gold_v2.jsonl")
```

The simulator does not understand the abstracts – it only samples
vocabulary-to-vocabulary pairs – but it produces a draft in a valid
schema, useful for testing the review tool.

------------------------------------------------------------------------

## Step 3 – Human review (Shiny)

This is the three-hour part. Open the reviewer:

``` r

llm_annotation_launch(
  draft_path         = "draft_gold_v2.jsonl",
  output_path        = "reviewed_gold_v2.jsonl",
  keyboard_shortcuts = TRUE
)
```

The app opens in your default browser. The interface has three tabs.

### Tab 1 – Review

- **Header**: abstract ID + title + metadata + the full abstract text in
  a highlighted box.
- **Claims table**: each claim takes one row, with editable dropdowns
  for `cause` / `effect` (restricted to the canonical vocabulary), a
  radio button for `polarity`, a slider for `confidence`, a text field
  for `rationale`, and two buttons: ✓ Accept ✗ Reject.
- **Navigation buttons**: “+ Add missed claim” (adds a new row with
  `status = "added"`), “← Previous”, “Accept all →”, “Save & Next →”.
- **Sidebar**: progress counters + a reminder of the shortcuts.

### Keyboard shortcuts (fast mode)

|   Key   | Action                     |
|:-------:|:---------------------------|
|   `n`   | Save & Next                |
|   `p`   | Previous                   |
|   `a`   | Accept all visible         |
|   `+`   | Add missed claim           |
| `1`–`9` | Toggle Accept on claim *n* |

With shortcuts you can review about 2 abstracts per minute when Gemma 4
got the claims right (just `a` + `n`). Complex claims take about 30 s to
edit.

### Tab 2 – Stats

- Table per abstract: n_draft · n_accepted · n_edited · n_added ·
  n_rejected.
- Bar plot of canonical-vocabulary coverage across accepted claims –
  useful to see whether the corpus covers all 22 concepts or has gaps.

### Tab 3 – Export

Clicking “**Validate & export**” runs the logic of
[`llm_annotation_export()`](https://hugomachadorodrigues.github.io/edaphos/reference/llm_annotation_export.md):

1.  Drops every `rejected` claim.
2.  Drops claims still at `status = "draft"` (the reviewer did not touch
    them – we exclude them conservatively).
3.  Removes the internal `status` field.
4.  Validates vocabulary + polarity + confidence.
5.  Writes `reviewed_gold_v2_final.jsonl`.

------------------------------------------------------------------------

## Step 4 – Re-run the benchmark

With the expanded gold standard, run the benchmark that reads it.
`data-raw/llm_benchmark_run.R` still scores the 30-abstract synthetic
seed; `data-raw/llm_benchmark_v2_run.R` scores local models against
`cerrado_gold_standard_v2.jsonl` and writes
`inst/extdata/llm_benchmark_v2.rds`:

``` r

source("data-raw/llm_benchmark_v2_run.R")
```

To benchmark your own gold standard, change the corpus and gold paths at
the top of that script.

------------------------------------------------------------------------

## Annotation good practice

Suggested annotation criteria (for internal consistency within your gold
standard):

1.  **Be conservative with confidence.** `0.90+` only when the text
    cites a controlled study or a quantified magnitude; `0.70` for
    claims well supported by mechanism but without a number; `0.50` for
    suggestive ones.
2.  **Canonical vocabulary first.** If the text mentions “tree cover”,
    use `vegetation`. If it mentions “annual rainfall”, use
    `mean_annual_precipitation`. Consistency matters more than literal
    fidelity.
3.  **Polarity is a sign, not a magnitude.** “Reduces SOC” → `-`.
    “Increases”, “raises”, “accelerates” → `+`. Conditional claims
    (“reduces if \> 2 AU/ha”) are still `-` in the gold standard; the
    confidence may drop.
4.  **One claim per direct mechanism.** If the text says “rainfall → NPP
    → SOC”, record two claims (`precip → vegetation`,
    `vegetation → soc`), not one indirect claim.
5.  **Rationale = one line.** A fragment of the text that supports the
    claim. Useful for later audits and for training the next iteration
    of the prompt.

------------------------------------------------------------------------

## Further features

### Production corpus fetcher

``` r

# Needs the network. Free. About 40 s for 6 queries x 60 results.
Sys.setenv(EDAPHOS_CORPUS_MAILTO = "rodrigues.machado.hugo@gmail.com")
source("data-raw/cerrado_corpus_v2_fetch.R")
# -> inst/extdata/cerrado_corpus_openalex_v2.jsonl  (~150 abstracts)
```

### Live DAG preview

In the app, the **DAG** tab renders a
[`DiagrammeR::grViz()`](https://rich-iannone.github.io/DiagrammeR/reference/grViz.html)
of the graph aggregated from every claim whose `status` is *accepted \|
edited \| added*:

- A **min_support** slider filters edges by number of occurrences
  (useful when the corpus is large and you want only edges confirmed by
  several abstracts).
- Edge colours: **green** = +, **red** = −.
- Edge width ∝ mean confidence.
- A label toggle shows the structure without names (useful for paper
  figures).

### Dark mode

A toggle in the sidebar (uses
[`bslib::input_dark_mode()`](https://rstudio.github.io/bslib/reference/input_dark_mode.html)).
It follows the operating system’s preference.

### Publishing on Zenodo

The **Publish** tab packages everything into a Zenodo-ready directory:

``` r

# The same, programmatically
edaphos::llm_annotation_to_zenodo(
  reviewed_path = "reviewed_gold_v2_final.jsonl",
  output_dir    = "~/Desktop/zenodo_cerrado_kg",
  title         = "Cerrado Pedogenesis KG (edaphos, v2, 2026-04)",
  authors       = data.frame(
    family_name = "Rodrigues", given_name = "Hugo",
    orcid       = "0000-0002-8070-8126",
    affiliation = "University of Florida"
  ),
  keywords      = c("Cerrado", "pedometrics", "soil organic carbon",
                     "knowledge graph", "causal inference"),
  license       = "CC-BY-4.0",
  zip           = TRUE
)
```

Contents of the bundle:

| File | Role |
|:---|:---|
| `gold_standard.jsonl` | Clean gold standard (draft/rejected removed) |
| `kg.ttl` | Graph serialised as RDF 1.1 Turtle (each claim becomes a reified `rdf:Statement` with predicates `eda:polarity`, `eda:confidence`, `dct:source`) |
| `metadata.json` | DataCite-compatible; ready for the Zenodo REST API |
| `README.md` | Description, counts, provenance, citation |

Upload by hand at <https://zenodo.org/deposit/new>, paste the fields of
`metadata.json` into the form, publish, and record the minted DOI in
your paper’s `CITATION.cff`.

## Voting across models

[`causal_llm_ingest_abstract_voted()`](https://hugomachadorodrigues.github.io/edaphos/reference/causal_llm_ingest_abstract_voted.md)
runs several backends on the same abstract and keeps the claims their
votes support. Its default rule weights each backend by its model’s
precision against this gold standard
([`causal_llm_vote_weights()`](https://hugomachadorodrigues.github.io/edaphos/reference/causal_llm_vote_weights.md)),
and keeps a claim when the weighted confidence reaches half the summed
weights. The choice was scored before it was made the default
(`data-raw/llm_vote_benchmark.R`, with the weights cross-fitted over
five folds of abstracts):

| rule               | n_pred | n_tp | precision | recall |    f1 | f1_lo | f1_hi |
|:-------------------|-------:|-----:|----------:|-------:|------:|------:|------:|
| best_single        |    643 |  187 |     0.291 |  0.534 | 0.377 | 0.327 | 0.426 |
| union              |   2039 |  193 |     0.095 |  0.551 | 0.162 | 0.140 | 0.184 |
| majority           |    168 |   45 |     0.268 |  0.129 | 0.174 | 0.118 | 0.232 |
| intersection       |     13 |    4 |     0.308 |  0.011 | 0.022 | 0.000 | 0.050 |
| weighted_uniform   |    154 |   44 |     0.286 |  0.126 | 0.175 | 0.116 | 0.235 |
| weighted_precision |    467 |  161 |     0.345 |  0.460 | 0.394 | 0.340 | 0.448 |

A majority of two out of three keeps few claims, because the least
precise model seldom agrees with the others, so recall collapses. The
weighted vote keeps most of what the best model finds and drops some of
its false claims; its F1 is level with that model alone and well above
the majority. Models outside the benchmark have no calibrated weight:
for them the function says so and votes by majority, unless you pass
`weights`.

## How far the gold standard can be trusted

The gold standard has one annotator, who reviewed a model’s drafts
rather than reading unaided, so its error rate cannot be measured: that
would take a second, independent reader. Version 2.1
(`inst/extdata/cerrado_gold_standard_v2.1.jsonl`, built by
`data-raw/llm_gold_v21_build.R`) keeps every label of version 2 and asks
a different question, by fixed rules and without any model deciding a
label: how wrong would the labels have to be to change what the
benchmark concludes?

- **Checks** (`data-raw/llm_gold_v2_checks.R`): vocabulary, self-loops,
  duplicates, contradictory polarities, reversed pairs, the audit
  against the gold file, and whether each evidence is a verbatim passage
  of its abstract. Only the last fails, for 52 claims the author edited
  or added with paraphrased evidence.
- **Evidence spans**
  ([`llm_evidence_span()`](https://hugomachadorodrigues.github.io/edaphos/reference/llm_evidence_span.md)):
  each claim records where its evidence sits in the abstract. Verbatim
  evidence is located directly; paraphrased evidence takes the abstract
  sentence that shares at least half its words, or stays without a span.
- **Flags**, never used to change a claim: paraphrased evidence,
  increase-words against a negative polarity (or the reverse), and low
  confidence.
- **A frozen test split** (`cerrado_gold_v2_split.csv`): 72 abstracts,
  stratified by vocabulary term, on which nothing is tuned.
- **Sensitivity** (`data-raw/llm_gold_v21_sensitivity.R`, pre-declared):

| error rate | claims changed each way | replicates | P(ranking holds) | P(weighted vote beats majority) | median F1 gain of the vote |
|---:|---:|---:|---:|---:|---:|
| 0.05 | 18 | 1000 | 1 | 1 | 0.215 |
| 0.10 | 35 | 1000 | 1 | 1 | 0.208 |
| 0.20 | 70 | 1000 | 1 | 1 | 0.195 |

Deleting a share of the gold claims at random and adding as many of the
drafts the author rejected simulates annotator error in both directions.
At every rate tested, up to one claim in five, the ranking of the three
models and the advantage of the weighted vote held in every replicate;
so did they with every flagged claim set aside. The conclusions do not
rest on the gold being exact.

## Archived gold standard

The reviewed v2 gold standard is archived on Zenodo under CC BY 4.0: the
260 abstracts, the 350 claims, the claims as an RDF Turtle graph, and
DataCite metadata, built by `data-raw/llm_gold_v2_zenodo.R` (DOI
[10.5281/zenodo.25017084](https://doi.org/10.5281/zenodo.25017084)).
Version 2.1, with the same labels plus evidence spans, the split, the
flags, the annotation rules and the sensitivity analysis, is built by
`data-raw/llm_gold_v21_zenodo.R` (DOI
[10.5281/zenodo.25018184](https://doi.org/10.5281/zenodo.25018184)).

------------------------------------------------------------------------

## References

- Landis, J. R. & Koch, G. G. (1977). “The measurement of observer
  agreement for categorical data.” *Biometrics* 33, 159-174.
- Ollama (2026). <https://ollama.com>
- OpenAlex (2026). <https://openalex.org>
