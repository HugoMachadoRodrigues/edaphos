#!/usr/bin/env Rscript
# ---------------------------------------------------------------------------
# data-raw/llm_benchmark_v2_run.R
#
# The LLM-extraction benchmark on real abstracts and an expert-reviewed gold
# standard. Replaces llm_benchmark_run.R, whose shipped bundle was produced in
# "simulated" mode on 30 synthetic abstracts.
#
# PRE-DECLARED, before any model was run on the corpus.
#
# Corpus. inst/extdata/cerrado_gold_v2_corpus.jsonl: 260 open-licence
#   abstracts (data-raw/llm_gold_corpus.R).
# Gold. inst/extdata/cerrado_gold_standard_v2.jsonl: the claims the author
#   accepted, edited or added when reviewing Claude's proposals
#   (data-raw/llm_gold_v2_REVIEW.md). Claude is not a benchmarked model.
# Models. Local, through Ollama, at temperature 0, one call per abstract,
#   with the package prompt (causal_llm_extract()):
#   gemma4:latest, llama3.1:8b, qwen3.6:latest.
# Matching. Within each abstract, a predicted (cause, effect) pair is a true
#   positive if the gold has the same pair, after .llm_canon_label(); exact,
#   not fuzzy, because both sides use a controlled vocabulary and a fuzzy
#   match would pair different terms.
# Scores. Micro precision, recall and F1 over all abstracts, with 95%
#   bootstrap intervals from resampling abstracts (2,000 draws); polarity
#   agreement on true positives; the share of predicted labels outside the
#   vocabulary; and latency. The same scores for Claude's draft against the
#   gold measure how much the review changed.
#
# Extractions are cached per model and abstract in data-raw/build/llm_v2/,
# so scoring can be re-run without calling the models again, and the
# extraction can run before the review is finished.
#
#   Rscript data-raw/llm_benchmark_v2_run.R extract   # models only
#   Rscript data-raw/llm_benchmark_v2_run.R           # extract + score
#
# Output: inst/extdata/llm_benchmark_v2.rds (aggregates; the per-abstract
#         predictions of the models are written to data-raw/build/llm_v2/)
# ---------------------------------------------------------------------------

suppressMessages(pkgload::load_all(".", quiet = TRUE))
set.seed(20261111L)
MODE   <- if (length(commandArgs(TRUE))) commandArgs(TRUE)[1] else "all"
MODELS <- c("gemma4:latest", "llama3.1:8b", "qwen3.6:latest")
CORPUS <- "inst/extdata/cerrado_gold_v2_corpus.jsonl"
GOLD   <- "inst/extdata/cerrado_gold_standard_v2.jsonl"
DRAFT  <- "inst/extdata/cerrado_gold_v2_draft.jsonl"
CACHE  <- "data-raw/build/llm_v2"
N_BOOT <- 2000L

corpus <- .jsonl_read(CORPUS)
ids <- vapply(corpus, `[[`, "", "abstract_id")

# -- 1. extraction (cached) --------------------------------------------------
extract_model <- function(model) {
  d <- file.path(CACHE, gsub("[^A-Za-z0-9.]", "_", model))
  dir.create(d, recursive = TRUE, showWarnings = FALSE)
  for (r in corpus) {
    f <- file.path(d, paste0(r$abstract_id, ".rds"))
    if (file.exists(f)) next
    t0 <- Sys.time()
    out <- tryCatch(causal_llm_extract(r$abstract_text, backend = "ollama",
                                       model = model, temperature = 0,
                                       timeout_sec = 600),
                    error = function(e) structure(data.frame(), error = conditionMessage(e)))
    # A server that is down or cannot load the model says nothing about the
    # model: stop, and cache nothing. A time-out may be the machine's load
    # rather than the model: keep a record outside the cache and go on. The
    # abstract stays missing, so scoring stops until it has been run again.
    err <- attr(out, "error")
    if (!is.null(err)) {
      if (!grepl("Timeout was reached", err, fixed = TRUE))
        stop(model, " ", r$abstract_id, ": ", err, call. = FALSE)
      fd <- "data-raw/build/llm_v2_failed"
      dir.create(fd, recursive = TRUE, showWarnings = FALSE)
      saveRDS(list(error = err, time = Sys.time()),
              file.path(fd, sprintf("%s_%s_timeout_%s.rds", basename(d),
                                    r$abstract_id, format(Sys.time(), "%Y%m%dT%H%M%S"))))
      message(sprintf("  %s %s: time-out, not cached", model, r$abstract_id))
      next
    }
    saveRDS(list(claims = as.data.frame(out),
                 raw = attr(out, "raw_response"),
                 error = attr(out, "error"),
                 latency_sec = as.numeric(difftime(Sys.time(), t0, units = "secs"))), f)
    message(sprintf("  %s %s: %d claims, %.1f s", model, r$abstract_id,
                    NROW(out), as.numeric(difftime(Sys.time(), t0, units = "secs"))))
  }
  d
}
dirs <- vapply(MODELS, function(m) { message("== ", m); extract_model(m) }, "")
if (MODE == "extract") quit(save = "no")

# -- 2. scoring ----------------------------------------------------------------
stopifnot("run the review and export the gold first" = file.exists(GOLD))
claims_df <- function(recs, keep = NULL) do.call(rbind, lapply(recs, function(r) {
  cl <- r$claims
  if (!NROW(cl)) return(NULL)
  if (!is.null(keep)) cl <- cl[cl$status %in% keep, , drop = FALSE]
  if (!NROW(cl)) return(NULL)
  data.frame(abstract_id = r$abstract_id, cause = cl$cause, effect = cl$effect,
             polarity = cl$polarity, stringsAsFactors = FALSE)
}))
gold  <- claims_df(.jsonl_read(GOLD))
draft <- claims_df(.jsonl_read(DRAFT))
vocab <- llm_annotation_vocabulary()

pred_of <- function(d) do.call(rbind, lapply(ids, function(id) {
  x <- readRDS(file.path(d, paste0(id, ".rds")))
  cl <- x$claims
  if (!NROW(cl) || !all(c("cause", "effect") %in% names(cl))) return(NULL)
  data.frame(abstract_id = id, cause = cl$cause, effect = cl$effect,
             polarity = if ("polarity" %in% names(cl)) cl$polarity else NA_character_,
             stringsAsFactors = FALSE)
}))
latency_of <- function(d) vapply(ids, function(id)
  readRDS(file.path(d, paste0(id, ".rds")))$latency_sec, 0)

canon <- function(df) {
  df$cause  <- vapply(df$cause,  .llm_canon_label, "")
  df$effect <- vapply(df$effect, .llm_canon_label, "")
  df[!duplicated(df[, c("abstract_id", "cause", "effect")]), ]
}
gold <- canon(gold)

# per-abstract counts, so that the bootstrap resamples abstracts
score <- function(pred) {
  pred <- canon(pred)
  key_p <- paste(pred$abstract_id, pred$cause, pred$effect)
  key_g <- paste(gold$abstract_id, gold$cause, gold$effect)
  tp <- key_p %in% key_g
  sign_ok <- pred$polarity[tp] == gold$polarity[match(key_p[tp], key_g)]
  per <- data.frame(abstract_id = ids,
    tp = vapply(ids, function(i) sum(tp[pred$abstract_id == i]), 0),
    n_pred = vapply(ids, function(i) sum(pred$abstract_id == i), 0),
    n_gold = vapply(ids, function(i) sum(gold$abstract_id == i), 0))
  prf <- function(p) {
    P <- sum(p$tp) / sum(p$n_pred); R <- sum(p$tp) / sum(p$n_gold)
    c(precision = P, recall = R, f1 = 2 * P * R / (P + R))
  }
  boot <- replicate(N_BOOT, prf(per[sample(nrow(per), replace = TRUE), ]))
  ci <- apply(boot, 1, stats::quantile, c(0.025, 0.975), na.rm = TRUE)
  est <- prf(per)
  data.frame(n_pred = nrow(pred), n_tp = sum(tp),
             precision = est[["precision"]], precision_lo = ci[1, "precision"], precision_hi = ci[2, "precision"],
             recall = est[["recall"]], recall_lo = ci[1, "recall"], recall_hi = ci[2, "recall"],
             f1 = est[["f1"]], f1_lo = ci[1, "f1"], f1_hi = ci[2, "f1"],
             polarity_agreement = mean(sign_ok, na.rm = TRUE),
             polarity_missing = mean(is.na(pred$polarity[tp])),
             out_of_vocab = mean(!(pred$cause %in% vocab & pred$effect %in% vocab)))
}

rows <- lapply(MODELS, function(m) {
  pr <- pred_of(dirs[[m]]); lat <- latency_of(dirs[[m]])
  cbind(model = m, score(pr), latency_median_sec = stats::median(lat),
        n_failed = sum(vapply(ids, function(id)
          !is.null(readRDS(file.path(dirs[[m]], paste0(id, ".rds")))$error), TRUE)))
})
tab <- do.call(rbind, rows)
draft_vs_gold <- cbind(model = "Claude draft (before review)", score(draft))
print(tab, row.names = FALSE, digits = 3)
print(draft_vs_gold, row.names = FALSE, digits = 3)

saveRDS(list(
  provenance = edaphos_provenance(),
  corpus = CORPUS, n_abstracts = length(corpus),
  n_gold_claims = nrow(gold),
  n_gold_abstracts_with_claims = length(unique(gold$abstract_id)),
  models = MODELS, matching = "exact, after .llm_canon_label()",
  table = tab, draft_vs_gold = draft_vs_gold, n_boot = N_BOOT,
  built_by = "data-raw/llm_benchmark_v2_run.R"),
  "inst/extdata/llm_benchmark_v2.rds", version = 3, compress = "xz")
message("wrote inst/extdata/llm_benchmark_v2.rds")
