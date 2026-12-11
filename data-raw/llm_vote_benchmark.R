#!/usr/bin/env Rscript
# ---------------------------------------------------------------------------
# data-raw/llm_vote_benchmark.R
#
# Does voting across the three local models beat the best of them, and does
# weighting the votes by each model's measured precision beat a plain
# majority? Answers the open item "weighted voting by default" of the
# llm-annotation-workflow vignette.
#
# PRE-DECLARED, before any rule was scored.
#
# Input. The cached per-abstract extractions of data-raw/llm_benchmark_v2_run.R
#   (data-raw/build/llm_v2/, three local models, 260 abstracts) and the
#   reviewed gold standard inst/extdata/cerrado_gold_standard_v2.jsonl.
#   No model is called again.
# Rules, all through the package's own consensus code (.llm_vote_consensus,
#   the code causal_llm_vote() runs), on labels canonicalised with
#   .llm_canon_label() as in the benchmark:
#   best_single  - qwen3.6:latest alone (the best model of the benchmark)
#   union        - edges asserted by at least one model
#   majority     - at least 2 of 3 (the current default)
#   intersection - all 3
#   weighted_uniform   - weighted vote, uniform weights, threshold
#                        0.5 * sum(w) (the current "weighted" defaults)
#   weighted_precision - weighted vote, weights = each model's precision
#                        against the gold, threshold 0.5 * sum(w)
# Calibration without leakage. The precision weights are cross-fitted: the
#   abstracts are split into 5 folds; each fold is scored with weights
#   measured on the other 4.
# Scores. Micro precision, recall and F1 with 95% bootstrap intervals over
#   abstracts (2,000 draws), exactly as in the benchmark; paired bootstrap
#   differences in F1 against majority and against best_single.
# Decision. weighted_precision becomes the default voting rule of
#   causal_llm_ingest_abstract_voted() only if its F1 exceeds majority's with
#   the paired 95% interval excluding zero. Otherwise the default stays
#   "majority", and the vignette reports the result instead of the promise.
#
# Output: inst/extdata/llm_vote_benchmark.rds (aggregates only)
# ---------------------------------------------------------------------------

suppressMessages(pkgload::load_all(".", quiet = TRUE))
set.seed(20261209L)
MODELS <- c("gemma4:latest", "llama3.1:8b", "qwen3.6:latest")
CORPUS <- "inst/extdata/cerrado_gold_v2_corpus.jsonl"
GOLD   <- "inst/extdata/cerrado_gold_standard_v2.jsonl"
CACHE  <- "data-raw/build/llm_v2"
N_BOOT <- 2000L
K      <- 5L

ids  <- vapply(.jsonl_read(CORPUS), `[[`, "", "abstract_id")
dirs <- stats::setNames(file.path(CACHE, gsub("[^A-Za-z0-9.]", "_", MODELS)),
                        MODELS)
stopifnot(all(dir.exists(dirs)))

canon <- function(df) {
  df$cause  <- vapply(df$cause,  .llm_canon_label, "")
  df$effect <- vapply(df$effect, .llm_canon_label, "")
  df[nzchar(df$cause) & nzchar(df$effect) & df$cause != df$effect, ]
}

gold <- do.call(rbind, lapply(.jsonl_read(GOLD), function(r) {
  cl <- r$claims
  if (!NROW(cl)) return(NULL)
  data.frame(abstract_id = r$abstract_id, cause = cl$cause,
             effect = cl$effect, stringsAsFactors = FALSE)
}))
gold <- canon(gold)
gold <- gold[!duplicated(gold), ]
key_g <- paste(gold$abstract_id, gold$cause, gold$effect)

# per model, per abstract: canonicalised claims with confidence
pred <- do.call(rbind, lapply(MODELS, function(m) do.call(rbind, lapply(ids, function(id) {
  cl <- readRDS(file.path(dirs[[m]], paste0(id, ".rds")))$claims
  if (!NROW(cl) || !all(c("cause", "effect") %in% names(cl))) return(NULL)
  conf <- if ("confidence" %in% names(cl)) suppressWarnings(as.numeric(cl$confidence))
          else NA_real_
  canon(data.frame(abstract_id = id, cause = cl$cause, effect = cl$effect,
                   confidence = conf, backend_id = m, stringsAsFactors = FALSE))
}))))

# per-abstract counts for a set of kept edges
counts <- function(kept) {
  tp <- paste(kept$abstract_id, kept$cause, kept$effect) %in% key_g
  data.frame(abstract_id = ids,
    tp     = vapply(ids, function(i) sum(tp[kept$abstract_id == i]), 0),
    n_pred = vapply(ids, function(i) sum(kept$abstract_id == i), 0),
    n_gold = vapply(ids, function(i) sum(gold$abstract_id == i), 0))
}
prf <- function(p) {
  P <- sum(p$tp) / sum(p$n_pred); R <- sum(p$tp) / sum(p$n_gold)
  c(precision = P, recall = R, f1 = if (P + R > 0) 2 * P * R / (P + R) else 0)
}

# run the package's consensus abstract by abstract
vote <- function(sub_ids, voting, min_support = NULL, weights = NULL,
                 threshold = NULL, backends = MODELS) {
  do.call(rbind, lapply(sub_ids, function(id) {
    cl <- pred[pred$abstract_id == id & pred$backend_id %in% backends, ]
    out <- .llm_vote_consensus(cl, N_backends = length(backends),
                               voting = voting, min_support = min_support,
                               threshold = threshold, weights = weights,
                               backend_ids = backends)
    if (!nrow(out)) return(NULL)
    data.frame(abstract_id = id, cause = out$cause, effect = out$effect,
               stringsAsFactors = FALSE)
  }))
}

# cross-fitted precision weights
fold <- sample(rep_len(seq_len(K), length(ids)))
precision_on <- function(sub_ids) vapply(MODELS, function(m) {
  p <- pred[pred$backend_id == m & pred$abstract_id %in% sub_ids, ]
  p <- p[!duplicated(p[, c("abstract_id", "cause", "effect")]), ]
  mean(paste(p$abstract_id, p$cause, p$effect) %in% key_g)
}, 0)
w_folds <- lapply(seq_len(K), function(k) precision_on(ids[fold != k]))
weighted_precision <- do.call(rbind, lapply(seq_len(K), function(k) {
  w <- w_folds[[k]]
  vote(ids[fold == k], "weighted", weights = w, threshold = 0.5 * sum(w))
}))

kept <- list(
  best_single        = vote(ids, "majority", min_support = 1L,
                            backends = "qwen3.6:latest"),
  union              = vote(ids, "majority", min_support = 1L),
  majority           = vote(ids, "majority", min_support = 2L),
  intersection       = vote(ids, "intersection"),
  weighted_uniform   = vote(ids, "weighted", weights = rep(1, 3), threshold = 1.5),
  weighted_precision = weighted_precision)
per <- lapply(kept, counts)

boot_idx <- replicate(N_BOOT, sample(length(ids), replace = TRUE), simplify = FALSE)
boot_f1  <- sapply(per, function(p) vapply(boot_idx, function(b) prf(p[b, ])[["f1"]], 0))

tab <- do.call(rbind, lapply(names(per), function(r) {
  p <- per[[r]]; est <- prf(p)
  bt <- sapply(boot_idx, function(b) prf(p[b, ]))
  ci <- apply(bt, 1, stats::quantile, c(0.025, 0.975), na.rm = TRUE)
  data.frame(rule = r, n_pred = sum(p$n_pred), n_tp = sum(p$tp),
    precision = est[["precision"]], precision_lo = ci[1, "precision"], precision_hi = ci[2, "precision"],
    recall = est[["recall"]], recall_lo = ci[1, "recall"], recall_hi = ci[2, "recall"],
    f1 = est[["f1"]], f1_lo = ci[1, "f1"], f1_hi = ci[2, "f1"],
    stringsAsFactors = FALSE)
}))

paired <- function(a, b) {
  d <- boot_f1[, a] - boot_f1[, b]
  data.frame(comparison = paste(a, "-", b),
             delta_f1 = prf(per[[a]])[["f1"]] - prf(per[[b]])[["f1"]],
             lo = stats::quantile(d, 0.025), hi = stats::quantile(d, 0.975),
             row.names = NULL)
}
diffs <- rbind(paired("weighted_precision", "majority"),
               paired("weighted_precision", "best_single"),
               paired("majority", "best_single"),
               paired("weighted_uniform", "majority"))

adopt <- diffs$lo[diffs$comparison == "weighted_precision - majority"] > 0
w_full <- precision_on(ids)

print(tab, row.names = FALSE, digits = 3)
print(diffs, row.names = FALSE, digits = 3)
print(round(w_full, 4))
message("weighted_precision adopted as default: ", adopt)

saveRDS(list(
  provenance = edaphos_provenance(),
  models = MODELS, n_abstracts = length(ids), n_gold_claims = nrow(gold),
  folds = K, n_boot = N_BOOT,
  table = tab, paired_f1 = diffs,
  weights_full = w_full, weights_by_fold = do.call(rbind, w_folds),
  decision_rule = "weighted_precision becomes the default only if its F1 exceeds majority's with the paired 95% interval excluding zero",
  adopted = adopt,
  built_by = "data-raw/llm_vote_benchmark.R"),
  "inst/extdata/llm_vote_benchmark.rds", version = 3, compress = "xz")
message("wrote inst/extdata/llm_vote_benchmark.rds")
