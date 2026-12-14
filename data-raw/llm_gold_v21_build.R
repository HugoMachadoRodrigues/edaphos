#!/usr/bin/env Rscript
# ---------------------------------------------------------------------------
# data-raw/llm_gold_v21_build.R
#
# Builds version 2.1 of the Cerrado gold standard from version 2. No label is
# changed: every claim, cause, effect and polarity is the author's decision
# from the v2 review. Version 2.1 adds, by fixed rules and without any model:
#
# PRE-DECLARED on 2026-12-09, before the rules were applied.
#
# Evidence span. Each claim's evidence (its `rationale`) is located in the
#   abstract with llm_evidence_span() (verbatim, whitespace-tolerant).
#   evidence_source = "verbatim" when found. When not (the author edited or
#   added the claim with paraphrased evidence), the abstract is split into
#   sentences and the sentence with the highest word overlap (Jaccard index
#   of lower-cased word sets) with the evidence becomes the span if the
#   overlap is at least 0.5: evidence_source = "best_sentence". Otherwise the
#   span is left empty: evidence_source = "paraphrase". The author's own
#   wording stays in `rationale` in every case.
# Split. The frozen train/test split of data-raw/llm_gold_v2_split.R.
# Flags (never used to drop or alter a claim here; the sensitivity analysis
#   data-raw/llm_gold_v21_sensitivity.R asks whether conclusions depend on
#   the flagged claims):
#   flag_paraphrase      evidence_source == "paraphrase"
#   flag_polarity_cue    the evidence passage contains increase-words and no
#                        decrease-words while the polarity is "-", or the
#                        reverse (word lists below). A double negative
#                        ("less erosion kept more carbon") trips it
#                        legitimately; it marks a claim worth a second look,
#                        not an error.
#   flag_low_confidence  confidence below 0.5 (the "suggestion" level)
#
# Output: inst/extdata/cerrado_gold_standard_v2.1.jsonl
# ---------------------------------------------------------------------------

suppressMessages(pkgload::load_all(".", quiet = TRUE))
GOLD  <- "inst/extdata/cerrado_gold_standard_v2.jsonl"
SPLIT <- "inst/extdata/cerrado_gold_v2_split.csv"
OUT   <- "inst/extdata/cerrado_gold_standard_v2.1.jsonl"
MIN_OVERLAP <- 0.5

UP   <- paste0("\\b(increas\\w*|higher|greater|rais\\w*|rose|enhanc\\w*|improv",
               "\\w*|promot\\w*|accumulat\\w*|gain\\w*|more|boost\\w*|stimulat",
               "\\w*|favou?r\\w*|elevat\\w*)\\b")
DOWN <- paste0("\\b(decreas\\w*|lower\\w*|reduc\\w*|declin\\w*|loss\\w*|lost|l",
               "os(e|ing)|deplet\\w*|less|diminish\\w*|degrad\\w*|suppress\\w*",
               "|drop\\w*|fell|inhibit\\w*|limit\\w*|smaller)\\b")

gold  <- .jsonl_read(GOLD)
split <- utils::read.csv(SPLIT, stringsAsFactors = FALSE)
stopifnot(setequal(split$abstract_id, vapply(gold, `[[`, "", "abstract_id")))

words <- function(x) { w <- strsplit(tolower(gsub("[^[:alnum:]]+", " ", x)),
                                     " ", fixed = TRUE)[[1]]
  unique(w[nzchar(w)]) }
jacc <- function(a, b) { a <- words(a); b <- words(b)
  if (!length(a) || !length(b)) 0 else length(intersect(a,
                                                        b)) / length(union(a,
                                                                           b)) }

out <- lapply(gold, function(r) {
  r$split <- split$split[split$abstract_id == r$abstract_id]
  r$gold_version <- "2.1"
  cl <- r$claims
  if (!NROW(cl)) return(r)
  txt <- r$abstract_text
  sp <- llm_evidence_span(as.character(cl$rationale), txt)
  src <- ifelse(is.na(sp$start), NA_character_, "verbatim")
  for (i in which(is.na(sp$start))) {
    sents <- trimws(strsplit(txt, "(?<=[.!?])\\s+(?=[[:upper:](])",
                             perl = TRUE)[[1]])
    sc <- vapply(sents, jacc, 0, b = cl$rationale[i])
    if (max(sc) >= MIN_OVERLAP) {
      s1 <- llm_evidence_span(sents[which.max(sc)], txt)
      sp[i, ] <- s1
      src[i] <- "best_sentence"
    } else src[i] <- "paraphrase"
  }
  cl$evidence_start  <- sp$start
  cl$evidence_end    <- sp$end
  cl$evidence_source <- src
  passage <- ifelse(is.na(sp$start), "", substring(txt, sp$start, sp$end))
  up   <- grepl(UP, passage, ignore.case = TRUE, perl = TRUE)
  down <- grepl(DOWN, passage, ignore.case = TRUE, perl = TRUE)
  cl$flag_paraphrase     <- src == "paraphrase"
  cl$flag_polarity_cue   <- (up & !down & cl$polarity == "-") |
                            (down & !up & cl$polarity == "+")
  cl$flag_low_confidence <- as.numeric(cl$confidence) < 0.5
  r$claims <- cl
  r
})
# write missing spans as null rather than dropping the field, so every claim
# carries the same fields
writeLines(vapply(out, function(r) as.character(jsonlite::toJSON(
  r, dataframe = "rows", auto_unbox = TRUE, null = "null", na = "null")), ""),
  OUT, useBytes = TRUE)

all <- do.call(rbind, lapply(out, function(r) if (NROW(r$claims))
  cbind(r$claims[, c("evidence_source", "flag_paraphrase", "flag_polarity_cue",
                     "flag_low_confidence")], split = r$split)))
cat(sprintf("%d claims\n", nrow(all)))
print(table(all$evidence_source))
cat(sprintf("flags: paraphrase %d, polarity cue %d, low confidence %d; any %d\n",
            sum(all$flag_paraphrase), sum(all$flag_polarity_cue),
            sum(all$flag_low_confidence),
            sum(all$flag_paraphrase | all$flag_polarity_cue | all$flag_low_confidence)))
message("wrote ", OUT)
