#!/usr/bin/env Rscript
# ---------------------------------------------------------------------------
# data-raw/llm_gold_v2_zenodo.R
#
# Builds the Zenodo deposit of the reviewed Cerrado gold standard v2
# (350 claims over 260 open-licence abstracts) with
# llm_annotation_to_zenodo(). The upload itself is done by hand at
# https://zenodo.org/deposit/new; the minted DOI then goes into the
# llm-annotation-workflow vignette and the manuscript.
#
# Every abstract in the corpus is CC BY or public domain (checked below),
# so the deposit can carry the abstract text under CC-BY-4.0 with each
# record's DOI as attribution.
#
# Output: tools/zenodo/cerrado-gold-v2/ and tools/zenodo/cerrado-gold-v2.zip
#         (not tracked by git; tools/ is outside the package build)
# ---------------------------------------------------------------------------

suppressMessages(pkgload::load_all(".", quiet = TRUE))
GOLD <- "inst/extdata/cerrado_gold_standard_v2.jsonl"
OUT  <- "tools/zenodo/cerrado-gold-v2"

lic <- vapply(.jsonl_read(GOLD), function(r) r$license %||% NA_character_, "")
stopifnot(all(lic %in% c("cc-by", "public-domain")))

unlink(OUT, recursive = TRUE)
dir.create(dirname(OUT), recursive = TRUE, showWarnings = FALSE)
llm_annotation_to_zenodo(
  reviewed_path = GOLD,
  output_dir    = OUT,
  title         = paste0("Cerrado soil-carbon causal claims: an",
                         " expert-reviewed gold standard for LLM extraction",
                         " (edaphos, v2)"),
  authors       = data.frame(
    family_name = "Rodrigues", given_name = "Hugo",
    orcid       = "0000-0002-8070-8126",
    affiliation = paste0("Range Cattle Research and Education Center,",
                         " Institute of Food and Agricultural Sciences,",
                         " University of Florida")),
  description   = paste(
    "350 causal claims (cause, effect, polarity, evidence) on 260 open-licence",
    "abstracts about soil organic carbon in the Brazilian Cerrado. Claims were",
    paste0("proposed by a language model and accepted, edited, rejected or",
           " added by the"),
    "author; only accepted, edited and added claims are kept. Built by",
    "data-raw/llm_gold_v2_zenodo.R of the edaphos R package. Each abstract is",
    "CC BY or public domain and carries its DOI for attribution."),
  keywords      = c("Cerrado", "pedometrics", "soil organic carbon",
                    "knowledge graph", "causal inference",
                    "large language models", "gold standard"),
  license       = "CC-BY-4.0",
  version       = "2.0",
  zip           = TRUE)
# The helper leaves a slot for a DOI that exists only once Zenodo reserves
# it. The DOI reserved for this deposit is filled in here.
DOI <- "10.5281/zenodo.25017084"
rd <- file.path(OUT, "README.md")
txt <- readLines(rd)
txt <- sub("Zenodo.  [DOI to be assigned on deposit]",
           sprintf("Zenodo. https://doi.org/%s", DOI), txt, fixed = TRUE)
stopifnot(!any(grepl("to be assigned", txt, fixed = TRUE)))
writeLines(txt, rd)
unlink(paste0(OUT, ".zip"))
utils::zip(paste0(OUT, ".zip"), list.files(OUT, full.names = TRUE),
           flags = "-jq")
message("deposit ready in ", OUT)
