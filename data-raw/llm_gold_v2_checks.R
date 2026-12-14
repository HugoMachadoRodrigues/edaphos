#!/usr/bin/env Rscript
# ---------------------------------------------------------------------------
# data-raw/llm_gold_v2_checks.R
#
# Deterministic quality checks of the v2 gold standard. No model is called and
# no label is changed: every finding is written to a table. The only check
# that fails, non-verbatim evidence, is handled by a fixed rule in
# data-raw/llm_gold_v21_build.R.
#
# Checks, per claim unless stated:
#   evidence_not_verbatim   the rationale (evidence) does not occur in the
#                           abstract, after collapsing whitespace
#   evidence_case_only      it occurs only when case is ignored
#   cause_not_in_vocab, effect_not_in_vocab
#   self_loop               cause == effect
#   bad_polarity            polarity not "+" or "-"
#   bad_confidence          confidence missing or outside [0, 1]
#   duplicate               same cause, effect and polarity twice in an abstract
#   contradictory_polarity  same cause and effect with both polarities in an
#                           abstract
#   reverse_pair            A -> B and B -> A in the same abstract (flagged
#                           for a look; it can be legitimate)
#   audit_*                 the review audit (one row per decision) and the
#                           gold file disagree: a kept decision with no
#                           matching gold claim, a gold claim with no kept
#                           decision, or different counts per abstract
#
# Output: data-raw/llm_gold_v2_issues.csv (one row per finding) and a summary
#         printed to the console. Exit status is 0 either way; the table is
#         the result.
# ---------------------------------------------------------------------------

suppressMessages(pkgload::load_all(".", quiet = TRUE))
GOLD  <- "inst/extdata/cerrado_gold_standard_v2.jsonl"
AUDIT <- "inst/extdata/cerrado_gold_v2_review_audit.csv"
OUT   <- "data-raw/llm_gold_v2_issues.csv"

gold  <- .jsonl_read(GOLD)
audit <- utils::read.csv(AUDIT, stringsAsFactors = FALSE, encoding = "UTF-8")
vocab <- llm_annotation_vocabulary()

squash <- function(x) trimws(gsub("\\s+", " ", x))

claims <- do.call(rbind, lapply(gold, function(r) {
  cl <- r$claims
  if (!NROW(cl)) return(NULL)
  data.frame(abstract_id = r$abstract_id, claim = seq_len(nrow(cl)),
             cause = cl$cause, effect = cl$effect, polarity = cl$polarity,
             confidence = suppressWarnings(as.numeric(cl$confidence)),
             rationale = cl$rationale %||% NA_character_,
             abstract_text = r$abstract_text %||% "",
             stringsAsFactors = FALSE)
}))

issues <- list()
here <- environment()  # flag() below appends to `issues` here
flag <- function(rows, check, detail = "") {
  if (!NROW(rows)) return(invisible())
  here$issues[[length(issues) + 1L]] <- data.frame(
    check = check, abstract_id = rows$abstract_id,
    claim = rows$claim %||% NA_integer_,
    cause = rows$cause %||% NA_character_,
    effect = rows$effect %||% NA_character_,
    polarity = rows$polarity %||% NA_character_,
    detail = detail, stringsAsFactors = FALSE)
}

# evidence
ab  <- squash(claims$abstract_text)
ev  <- squash(claims$rationale)
has_ev <- !is.na(ev) & nzchar(ev)
exact  <- has_ev & mapply(function(e, a) grepl(e, a, fixed = TRUE), ev, ab)
nocase <- has_ev & mapply(function(e, a) grepl(tolower(e), tolower(a),
                                               fixed = TRUE), ev, ab)
flag(claims[!has_ev, ], "evidence_missing")
flag(claims[has_ev & !exact & nocase, ], "evidence_case_only")
miss <- claims[has_ev & !nocase, ]
flag(miss, "evidence_not_verbatim", substr(squash(miss$rationale), 1, 160))

# vocabulary, loops, values
flag(claims[!claims$cause %in% vocab, ], "cause_not_in_vocab")
flag(claims[!claims$effect %in% vocab, ], "effect_not_in_vocab")
flag(claims[claims$cause == claims$effect, ], "self_loop")
flag(claims[!claims$polarity %in% c("+", "-"), ], "bad_polarity")
flag(claims[is.na(claims$confidence) | claims$confidence < 0 |
            claims$confidence > 1, ], "bad_confidence")

# within-abstract structure
k3 <- paste(claims$abstract_id, claims$cause, claims$effect, claims$polarity)
flag(claims[duplicated(k3) | duplicated(k3, fromLast = TRUE), ], "duplicate")
k2 <- paste(claims$abstract_id, claims$cause, claims$effect)
both <- tapply(claims$polarity, k2, function(p) all(c("+", "-") %in% p))
flag(claims[k2 %in% names(both)[both], ], "contradictory_polarity")
krev <- paste(claims$abstract_id, claims$effect, claims$cause)
flag(claims[krev %in% k2, ], "reverse_pair")

# audit against gold
kept <- audit[audit$status %in% c("accepted", "edited", "added"), ]
ka <- paste(kept$abstract_id, kept$final_cause, kept$final_effect,
            kept$final_polarity)
kg <- paste(claims$abstract_id, claims$cause, claims$effect, claims$polarity)
miss_g <- kept[!ka %in% kg, ]
flag(data.frame(abstract_id = miss_g$abstract_id, claim = miss_g$claim_index,
                cause = miss_g$final_cause, effect = miss_g$final_effect,
                polarity = miss_g$final_polarity),
     "audit_kept_not_in_gold")
flag(claims[!kg %in% ka, ], "audit_gold_not_in_audit")
n_a <- table(kept$abstract_id); n_g <- table(claims$abstract_id)
ids <- union(names(n_a), names(n_g))
cnt <- function(t, i) ifelse(is.na(t[i]), 0L, as.integer(t[i]))
d <- ids[cnt(n_a, ids) != cnt(n_g, ids)]
if (length(d)) flag(data.frame(abstract_id = d), "audit_count_differs",
                    sprintf("audit %d, gold %d", cnt(n_a, d), cnt(n_g, d)))

tab <- if (length(issues)) do.call(rbind, issues) else
  data.frame(check = character(), abstract_id = character())
tab <- tab[order(tab$check, tab$abstract_id), ]
utils::write.csv(tab, OUT, row.names = FALSE)

cat(sprintf("%d claims in %d abstracts checked\n", nrow(claims), length(gold)))
print(table(factor(tab$check)))
message("wrote ", OUT)
