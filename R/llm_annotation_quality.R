# Pillar 1 -- quality tooling for a causal-claim gold standard.
#
# Two deterministic tools for a gold standard of causal claims; neither
# involves a model deciding a label:
#
#   * llm_evidence_span()        where, character by character, the
#                                evidence of a claim sits in its abstract;
#   * llm_annotation_agreement() how far two annotations of the same
#                                abstracts agree.

#' Locate the evidence of a claim in its abstract
#'
#' Finds each evidence string verbatim in its text and returns its
#' character positions, so a claim can be tied to an exact span. Runs of
#' whitespace (spaces, tabs, line breaks) match each other; every other
#' character must match exactly, case included. Nothing is matched
#' approximately: an evidence string that paraphrases the text has no span.
#'
#' @param evidence Character vector of evidence strings.
#' @param text Character vector of texts, recycled to the length of
#'   `evidence`.
#' @return A data frame with one row per evidence string and integer
#'   columns `start` and `end`, 1-based and inclusive, so that
#'   `substr(text, start, end)` returns the matched passage. Both are `NA`
#'   when the evidence is missing, empty or not found verbatim. When it
#'   occurs more than once, the first occurrence is returned.
#' @seealso [llm_annotation_launch()], which records these spans when an
#'   annotation is saved.
#' @examples
#' txt <- "Liming raised pH. Under no-till, SOC   increased by 12%."
#' llm_evidence_span(c("SOC increased by 12%", "SOC rose"), txt)
#' @export
llm_evidence_span <- function(evidence, text) {
  stopifnot(is.character(evidence) || all(is.na(evidence)),
            is.character(text), length(text) >= 1L)
  text <- rep_len(text, length(evidence))
  one <- function(e, t) {
    if (is.na(e) || is.na(t)) return(c(NA_integer_, NA_integer_))
    e <- trimws(e)
    if (!nzchar(e)) return(c(NA_integer_, NA_integer_))
    parts <- strsplit(e, "\\s+", perl = TRUE)[[1]]
    pat <- paste(vapply(parts, function(p)
      gsub("([][{}()+*^$|\\\\?.])", "\\\\\\1", p, perl = TRUE), ""),
      collapse = "\\s+")
    m <- regexpr(pat, t, perl = TRUE)
    if (m < 0L) return(c(NA_integer_, NA_integer_))
    c(as.integer(m), as.integer(m + attr(m, "match.length") - 1L))
  }
  se <- if (length(evidence)) t(mapply(one, evidence, text, USE.NAMES = FALSE))
        else matrix(integer(0), 0L, 2L)
  data.frame(start = as.integer(se[, 1]), end = as.integer(se[, 2]))
}

.agreement_claims <- function(x, keep_status) {
  recs <- if (is.character(x)) .jsonl_read(x) else x
  ids <- vapply(recs, function(r) as.character(r$abstract_id), "")
  cl <- do.call(rbind, lapply(recs, function(r) {
    c0 <- r$claims
    if (!NROW(c0) || !is.data.frame(c0)) return(NULL)
    st <- if ("status" %in% names(c0)) c0$status else rep(NA_character_,
                                                          nrow(c0))
    c0 <- c0[st %in% keep_status | (is.na(st) & anyNA(keep_status)), ,
             drop = FALSE]
    if (!nrow(c0)) return(NULL)
    data.frame(abstract_id = as.character(r$abstract_id),
               cause = vapply(c0$cause, .llm_canon_label, ""),
               effect = vapply(c0$effect, .llm_canon_label, ""),
               polarity = if ("polarity" %in% names(c0)) as.character(c0$polarity)
                          else NA_character_,
               stringsAsFactors = FALSE)
  }))
  if (is.null(cl)) cl <- data.frame(abstract_id = character(),
    cause = character(), effect = character(), polarity = character())
  cl <- cl[!duplicated(cl[, c("abstract_id", "cause", "effect")]), ]
  list(ids = ids, claims = cl)
}

.cohen_kappa <- function(x, y) {
  ok <- !is.na(x) & !is.na(y)
  x <- x[ok]; y <- y[ok]
  if (!length(x)) return(NA_real_)
  lv <- union(x, y)
  tab <- table(factor(x, lv), factor(y, lv))
  po <- sum(diag(tab)) / sum(tab)
  pe <- sum(rowSums(tab) * colSums(tab)) / sum(tab)^2
  if (pe == 1) return(NA_real_)
  (po - pe) / (1 - pe)
}

#' Agreement between two annotations of the same abstracts
#'
#' Compares two sets of causal claims made on the same abstracts, for
#' instance an author's annotation against an independent annotator's,
#' or a review of drafts against an annotation from scratch. A claim is
#' identified by its abstract, cause and effect, after the labels are
#' canonicalised as in the extraction benchmark.
#'
#' Relation annotation has no fixed set of negative items, so Cohen's
#' kappa over claims is undefined; the standard measure is the positive
#' specific agreement, which equals the F1 score of one annotation scored
#' against the other and approaches kappa when negatives are many
#' (Hripcsak and Rothschild 2005, \doi{10.1197/jamia.M1733}). Kappa is
#' reported where it is defined: on whether an abstract has any claim at
#' all, and on the polarity of the claims both annotations share.
#'
#' @param a,b Paths to JSONL annotation files, or lists of records, as
#'   written by [llm_annotation_launch()] or [llm_annotation_export()].
#' @param ids Abstract identifiers to compare. `NULL` compares the
#'   abstracts present in both.
#' @param keep_status_a,keep_status_b Claim statuses that count as
#'   asserted. `NA` stands for a claim without a status (an exported gold
#'   standard). Set `"draft"` to score a file of machine drafts.
#' @param n_boot Bootstrap draws over abstracts for the interval of the
#'   positive specific agreement.
#' @param seed Seed for the bootstrap.
#' @return A list with `summary`, a one-row data frame (`n_abstracts`,
#'   `n_a`, `n_b`, `n_both`, `psa` with `psa_lo` and `psa_hi`,
#'   `polarity_agreement`, `polarity_kappa`, `any_claim_kappa`), and
#'   `per_abstract`, one row per abstract with the counts.
#' @seealso [llm_evidence_span()].
#' @examples
#' a <- list(list(abstract_id = "A1", claims = data.frame(
#'             cause = c("liming", "no_tillage"), effect = c("ph", "soc"),
#'             polarity = c("+", "+"))),
#'           list(abstract_id = "A2", claims = list()))
#' b <- list(list(abstract_id = "A1", claims = data.frame(
#'             cause = "liming", effect = "ph", polarity = "+")),
#'           list(abstract_id = "A2", claims = list()))
#' llm_annotation_agreement(a, b, n_boot = 200)$summary
#' @export
llm_annotation_agreement <- function(a, b, ids = NULL,
                                     keep_status_a = c("accepted", "edited",
                                                       "added", NA),
                                     keep_status_b = c("accepted", "edited",
                                                       "added", NA),
                                     n_boot = 2000L, seed = 1L) {
  A <- .agreement_claims(a, keep_status_a)
  B <- .agreement_claims(b, keep_status_b)
  if (is.null(ids)) ids <- intersect(A$ids, B$ids)
  miss <- setdiff(ids, intersect(A$ids, B$ids))
  if (length(miss))
    stop("Not annotated in both: ", toString(miss), call. = FALSE)
  if (!length(ids)) stop("No abstract is annotated in both.", call. = FALSE)
  ca <- A$claims[A$claims$abstract_id %in% ids, ]
  cb <- B$claims[B$claims$abstract_id %in% ids, ]
  ka <- paste(ca$abstract_id, ca$cause, ca$effect)
  kb <- paste(cb$abstract_id, cb$cause, cb$effect)
  per <- data.frame(abstract_id = ids,
    n_a = vapply(ids, function(i) sum(ca$abstract_id == i), 0L),
    n_b = vapply(ids, function(i) sum(cb$abstract_id == i), 0L),
    n_both = vapply(ids, function(i) sum(ka[ca$abstract_id == i] %in% kb), 0L),
    row.names = NULL)
  psa <- function(p) {
    d <- sum(p$n_a) + sum(p$n_b)
    if (d == 0) NA_real_ else 2 * sum(p$n_both) / d
  }
  .local_rng_seed(seed)
  boot <- replicate(n_boot, psa(per[sample.int(nrow(per), replace = TRUE), ]))
  shared <- intersect(ka, kb)
  pa <- ca$polarity[match(shared, ka)]
  pb <- cb$polarity[match(shared, kb)]
  summary <- data.frame(
    n_abstracts = length(ids), n_a = nrow(ca), n_b = nrow(cb),
    n_both = length(shared), psa = psa(per),
    psa_lo = unname(stats::quantile(boot, 0.025, na.rm = TRUE)),
    psa_hi = unname(stats::quantile(boot, 0.975, na.rm = TRUE)),
    polarity_agreement = if (length(shared)) mean(pa == pb, na.rm = TRUE)
                         else NA_real_,
    polarity_kappa = .cohen_kappa(pa, pb),
    any_claim_kappa = .cohen_kappa(per$n_a > 0, per$n_b > 0))
  list(summary = summary, per_abstract = per)
}
