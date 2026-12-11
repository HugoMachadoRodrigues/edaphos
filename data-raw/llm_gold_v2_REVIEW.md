# Reviewing the second LLM gold standard

The second gold standard is built on 260 published, open-licence abstracts
(`inst/extdata/cerrado_gold_v2_corpus.jsonl`, built by
`data-raw/llm_gold_corpus.R`). For each one, Claude proposed candidate causal
claims in the package vocabulary (`llm_annotation_vocabulary(TRUE)`, 48
terms). Claude is not one of the models the benchmark scores. The proposals
are in `inst/extdata/cerrado_gold_v2_draft.jsonl`: 442 claims, every one
with `status = "draft"`.

**Nothing in the draft is gold.** A claim becomes gold only when the
reviewer, a soil scientist, accepts or edits it. Claims still marked
`draft` are dropped at export.

## Launch

From the package root, in R:

```r
pkgload::load_all(".")
llm_annotation_launch(
  "inst/extdata/cerrado_gold_v2_draft.jsonl",
  output_path = "inst/extdata/cerrado_gold_v2_reviewed.jsonl"
)
```

Leave the draft file untouched and write the verdicts to the reviewed file:
the gap between the two is how good the proposals were, and the paper
reports it. The app saves after every abstract, so a session can stop and
resume.

## Rules the reviewer applies

1. A claim must be **asserted** by the abstract: a finding, or a mechanism
   stated as fact. Aims, hypotheses and "we evaluated X" are not claims.
2. Cause and effect must be vocabulary terms. Check each definition with
   `llm_annotation_vocabulary(TRUE)`.
3. Polarity: raising the cause, or adopting the named practice relative to
   its usual alternative, raises (`+`) or lowers (`-`) the effect.
4. Add any claim that was missed (`+ Add missed claim`). Reject any that is
   unsupported, or whose direction is unstated or mixed.
5. Do not use **Accept all** unless you have read every claim on the page.

## Calls the proposers flagged as yours to make

- **Correlations.** When an abstract reports only a correlation (for
  example between bulk density and SOC), the proposer picked a direction,
  and different batches picked differently. Decide on one convention, or
  reject such claims.
- **Seasons.** Wet season against dry season was coded as
  `precipitation`.
- **Confounded treatments.** Where two practices were applied together
  (no-till with a cover crop, or lime with fertiliser), one claim was
  drafted for each practice. Keep both, keep one, or reject them.
- **Background sentences.** Mechanisms stated in an introduction were
  drafted at confidence 0.6.
- **Studies outside the Cerrado.** About 15 abstracts are from elsewhere.
  They stay in, because the task is extraction, not Cerrado science.

## After the review

```r
llm_annotation_export("inst/extdata/cerrado_gold_v2_reviewed.jsonl",
                      "inst/extdata/cerrado_gold_standard_v2.jsonl")
llm_annotation_validate("inst/extdata/cerrado_gold_standard_v2.jsonl")
```

`data-raw/llm_benchmark_v2_run.R` then scores the local models against the
exported file.

## Outcome (2026-11-11)

The author read every abstract and decided every claim. Of Claude's 442
proposals, 270 were accepted, 38 edited and 134 rejected, and 42 claims
were added: 350 gold claims over 260 abstracts
(`inst/extdata/cerrado_gold_standard_v2.jsonl`). Each decision and the
reason for it is in `inst/extdata/cerrado_gold_v2_review_audit.csv`.
