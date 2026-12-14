#!/usr/bin/env Rscript
# ---------------------------------------------------------------------------
# data-raw/llm_gold_v21_zenodo.R
#
# Builds the Zenodo deposit of the Cerrado gold standard v2.1, published on
# 2026-12-09 as 10.5281/zenodo.25018184, a new version of
# 10.5281/zenodo.25017084. The labels are those of v2; v2.1 adds
# evidence spans, the frozen train/test split, per-claim flags, the
# annotation rules, the deterministic checks and the sensitivity analysis.
#
# DOI: reserved for this version, 10.5281/zenodo.25018184 (override with
#   EDAPHOS_V21_DOI).
#
# Output: tools/zenodo/cerrado-gold-v2.1/ and tools/zenodo/cerrado-gold-v2.1.zip
#         (not tracked by git)
# ---------------------------------------------------------------------------

suppressMessages(pkgload::load_all(".", quiet = TRUE))
GOLD <- "inst/extdata/cerrado_gold_standard_v2.1.jsonl"
OUT  <- "tools/zenodo/cerrado-gold-v2.1"
DOI  <- Sys.getenv("EDAPHOS_V21_DOI", "10.5281/zenodo.25018184")

lic <- vapply(.jsonl_read(GOLD), function(r) r$license %||% NA_character_, "")
stopifnot(all(lic %in% c("cc-by", "public-domain")))

unlink(OUT, recursive = TRUE)
dir.create(dirname(OUT), recursive = TRUE, showWarnings = FALSE)
llm_annotation_to_zenodo(
  reviewed_path = GOLD,
  output_dir    = OUT,
  title         = paste0("Cerrado soil-carbon causal claims: an",
                         " expert-reviewed gold standard for LLM extraction",
                         " (edaphos, v2.1)"),
  authors       = data.frame(
    family_name = "Rodrigues", given_name = "Hugo",
    orcid       = "0000-0002-8070-8126",
    affiliation = paste0("Range Cattle Research and Education Center,",
                         " Institute of Food and Agricultural Sciences,",
                         " University of Florida")),
  description   = paste(
    "350 causal claims (cause, effect, polarity, evidence) on 260 open-licence",
    "abstracts about soil organic carbon in the Brazilian Cerrado, reviewed by",
    "the author from language-model drafts. Version 2.1 keeps every label of",
    "version 2 and adds the character span of each claim's evidence, a frozen",
    "stratified train/test split (72 test abstracts), per-claim flags from",
    "deterministic checks, the annotation rules, and a pre-declared",
    "sensitivity analysis: the extraction benchmark's conclusions hold with",
    "up to 20% simulated label error. Built by data-raw/llm_gold_v21_zenodo.R",
    "of the edaphos R package. Each abstract is CC BY or public domain and",
    "carries its DOI for attribution."),
  keywords      = c("Cerrado", "pedometrics", "soil organic carbon",
                    "knowledge graph", "causal inference",
                    "large language models", "gold standard"),
  license       = "CC-BY-4.0",
  version       = "2.1",
  zip           = FALSE)

# The helper re-serialises the records and drops empty fields; write them
# back with explicit nulls so every claim carries the same fields.
gj <- file.path(OUT, "gold_standard.jsonl")
fields <- c("evidence_start", "evidence_end")
recs <- lapply(readLines(gj), jsonlite::fromJSON)
src <- .jsonl_read(GOLD)
for (i in seq_along(recs)) if (NROW(recs[[i]]$claims)) {
  stopifnot(identical(recs[[i]]$claims$cause, src[[i]]$claims$cause))
  recs[[i]]$claims$evidence_start <- as.integer(src[[i]]$claims$evidence_start %||% NA)
  recs[[i]]$claims$evidence_end   <- as.integer(src[[i]]$claims$evidence_end %||% NA)
}
writeLines(vapply(recs, function(r) as.character(jsonlite::toJSON(
  r, dataframe = "rows", auto_unbox = TRUE, null = "null", na = "null")), ""),
  gj, useBytes = TRUE)

# extra files of v2.1
file.copy("inst/extdata/cerrado_gold_v2_split.csv", file.path(OUT, "split.csv"))
file.copy("data-raw/llm_gold_annotation_guide.md",
          file.path(OUT, "annotation_rules.md"))
file.copy("data-raw/llm_gold_v2_issues.csv",
          file.path(OUT, "checks_issues.csv"))
file.copy("inst/extdata/cerrado_gold_v2_review_audit.csv",
          file.path(OUT, "review_audit.csv"))
gs <- readRDS("inst/extdata/llm_gold_v21_sensitivity.rds")
utils::write.csv(gs$s1_flags, file.path(OUT, "sensitivity_flags.csv"),
                 row.names = FALSE)
utils::write.csv(gs$s2_noise, file.path(OUT, "sensitivity_noise.csv"),
                 row.names = FALSE)

rd <- file.path(OUT, "README.md")
txt <- readLines(rd)
cite <- if (nzchar(DOI)) sprintf("Zenodo. https://doi.org/%s", DOI) else
  "Zenodo. Version 2.1 of https://doi.org/10.5281/zenodo.25017084"
txt <- sub("Zenodo.  [DOI to be assigned on deposit]", cite, txt, fixed = TRUE)
stopifnot(!any(grepl("to be assigned", txt, fixed = TRUE)))
txt <- c(txt, "", "## What version 2.1 adds", "",
  "Every label (cause, effect, polarity, confidence, evidence text) is that of",
  "version 2. Each claim in `gold_standard.jsonl` now also carries:", "",
  "- `evidence_start`, `evidence_end`: 1-based, inclusive character positions",
  "  of the evidence in `abstract_text`, or null;",
  "- `evidence_source`: `verbatim` (the evidence is a passage of the",
  "  abstract), `best_sentence` (paraphrased evidence; the span is the",
  "  abstract sentence sharing at least half its words) or `paraphrase` (no",
  "  span);",
  "- `flag_paraphrase`, `flag_polarity_cue`, `flag_low_confidence`: automatic",
  "  flags. They mark claims worth a second look, not errors; no label was",
  "  changed because of them.", "",
  "Each record carries `split` (`train` or `test`). Nothing should be tuned on",
  "the 72 test abstracts.", "",
  "Other files:", "",
  "- `split.csv`: the train/test split;",
  "- `annotation_rules.md`: the rules the claims follow;",
  "- `review_audit.csv`: every review decision with its reason;",
  "- `checks_issues.csv`: findings of the deterministic checks;",
  "- `sensitivity_flags.csv`, `sensitivity_noise.csv`: the sensitivity",
  "  analysis. With up to 20% of the claims replaced by drafts the author",
  "  rejected (1,000 replicates per rate), and with every flagged claim set",
  "  aside, the ranking of three local models and the advantage of",
  "  precision-weighted voting over majority voting held in every case.", "",
  "One annotator labelled the claims; inter-annotator agreement has not been",
  "measured.")
writeLines(txt, rd)
unlink(paste0(OUT, ".zip"))
utils::zip(paste0(OUT, ".zip"), list.files(OUT, full.names = TRUE),
           flags = "-jq")
message("deposit ready in ", OUT)
