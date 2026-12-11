#!/usr/bin/env Rscript
# ---------------------------------------------------------------------------
# data-raw/llm_gold_v21_sensitivity.R
#
# Do the extraction benchmark's conclusions depend on errors in the gold
# standard? The gold has one annotator and no second reading, so its error
# rate cannot be measured; this asks instead how large an error would have
# to be to change what the benchmark concludes. Fully automated: no model is
# called (the cached extractions of data-raw/llm_benchmark_v2_run.R are
# re-scored) and no label is decided by a model.
#
# PRE-DECLARED on 2026-12-09, before any scenario was scored.
#
# Conclusions under test (from llm_benchmark_v2.rds and llm_vote_benchmark.rds)
#   C1 the ranking of the three local models by F1: qwen3.6 > gemma4 > llama3.1
#   C2 the precision-weighted vote beats the 2-of-3 majority in F1
# Scenarios
#   S0 the gold as published (must reproduce the shipped figures exactly)
#   S1 flagged claims treated as "do not care" (removed from the gold and the
#      predictions matching them ignored), one flag at a time and all
#      together: paraphrased evidence, polarity-cue conflict, low confidence
#      (flags from data-raw/llm_gold_v21_build.R)
#   S2 simulated annotator error at rates 5%, 10% and 20%: that share of the
#      350 gold claims is deleted at random (claims the author should have
#      rejected) and the same number is added from the 134 drafts the author
#      rejected (claims the author should have kept). 1,000 replicates per
#      rate. Weights of the vote are re-estimated on each perturbed gold,
#      cross-fitted over the same five folds as llm_vote_benchmark.R.
# Criterion. A conclusion is robust if it holds in every S1 scenario and in
#   at least 95% of the S2 replicates at the 10% rate. The 5% and 20% rates
#   are reported to show where it would break.
#
# Output: inst/extdata/llm_gold_v21_sensitivity.rds (aggregates only)
# ---------------------------------------------------------------------------

suppressMessages(pkgload::load_all(".", quiet = TRUE))
MODELS <- c("gemma4:latest", "llama3.1:8b", "qwen3.6:latest")
CORPUS <- "inst/extdata/cerrado_gold_v2_corpus.jsonl"
GOLD   <- "inst/extdata/cerrado_gold_standard_v2.1.jsonl"
AUDIT  <- "inst/extdata/cerrado_gold_v2_review_audit.csv"
CACHE  <- "data-raw/build/llm_v2"
K <- 5L; N_REP <- 1000L; RATES <- c(0.05, 0.10, 0.20)

# same RNG order as data-raw/llm_vote_benchmark.R, so the folds are identical
set.seed(20261209L)
ids  <- vapply(.jsonl_read(CORPUS), `[[`, "", "abstract_id")
fold <- sample(rep_len(seq_len(K), length(ids)))
names(fold) <- ids

canon <- function(df) {
  df$cause  <- vapply(df$cause,  .llm_canon_label, "")
  df$effect <- vapply(df$effect, .llm_canon_label, "")
  df[nzchar(df$cause) & nzchar(df$effect) & df$cause != df$effect, ]
}
key <- function(d) paste(d$abstract_id, d$cause, d$effect)

gold_recs <- .jsonl_read(GOLD)
gold <- canon(do.call(rbind, lapply(gold_recs, function(r) {
  cl <- r$claims
  if (!NROW(cl)) return(NULL)
  data.frame(abstract_id = r$abstract_id, cause = cl$cause, effect = cl$effect,
             f_para = cl$flag_paraphrase, f_pol = cl$flag_polarity_cue,
             f_low = cl$flag_low_confidence, stringsAsFactors = FALSE)
})))
gold$key <- key(gold)
gold <- gold[!duplicated(gold$key), ]

audit <- utils::read.csv(AUDIT, stringsAsFactors = FALSE, encoding = "UTF-8")
rej <- audit[audit$status == "rejected", ]
rej <- canon(data.frame(abstract_id = rej$abstract_id, cause = rej$original_cause,
                        effect = rej$original_effect, stringsAsFactors = FALSE))
rej$key <- key(rej)
rej <- rej[!duplicated(rej$key) & !rej$key %in% gold$key, ]

dirs <- stats::setNames(file.path(CACHE, gsub("[^A-Za-z0-9.]", "_", MODELS)), MODELS)
stopifnot(all(dir.exists(dirs)))
pred <- do.call(rbind, lapply(MODELS, function(m) do.call(rbind, lapply(ids, function(id) {
  cl <- readRDS(file.path(dirs[[m]], paste0(id, ".rds")))$claims
  if (!NROW(cl) || !all(c("cause", "effect") %in% names(cl))) return(NULL)
  conf <- if ("confidence" %in% names(cl)) suppressWarnings(as.numeric(cl$confidence))
          else NA_real_
  canon(data.frame(abstract_id = id, cause = cl$cause, effect = cl$effect,
                   confidence = conf, model = m, stringsAsFactors = FALSE))
}))))
pred$key <- key(pred)
# one vote per model and edge, the first occurrence, as .llm_vote_consensus()
pred <- pred[!duplicated(pred[, c("model", "key")]), ]
pred$abstract_fold <- fold[pred$abstract_id]

# edge x model matrices for the vote
edges <- unique(pred$key)
e_ab  <- pred$abstract_id[match(edges, pred$key)]
e_fold <- fold[e_ab]
sup  <- matrix(0, length(edges), length(MODELS), dimnames = list(NULL, MODELS))
conf <- sup
ix <- cbind(match(pred$key, edges), match(pred$model, MODELS))
sup[ix]  <- 1
conf[ix] <- ifelse(is.na(pred$confidence), 0, pred$confidence)

f1 <- function(pkeys, gkeys) {
  tp <- sum(pkeys %in% gkeys); P <- tp / length(pkeys); R <- tp / length(gkeys)
  if (!length(pkeys) || tp == 0) 0 else 2 * P * R / (P + R)
}

evaluate <- function(gkeys, ignore = character()) {
  gk <- setdiff(gkeys, ignore)
  keep_e <- !edges %in% ignore
  out <- c()
  for (m in MODELS) {
    pk <- pred$key[pred$model == m & !pred$key %in% ignore]
    out[m] <- f1(pk, gk)
  }
  maj <- edges[keep_e & rowSums(sup) >= 2]
  wkeep <- logical(length(edges))
  for (k in seq_len(K)) {
    tr <- pred$abstract_fold != k & !pred$key %in% ignore
    w <- vapply(MODELS, function(m) mean(pred$key[tr & pred$model == m] %in% gk), 0)
    inf <- e_fold == k
    wkeep[inf] <- (conf[inf, , drop = FALSE] %*% w)[, 1] >= 0.5 * sum(w)
  }
  wv <- edges[keep_e & wkeep]
  c(out, majority = f1(maj, gk), weighted = f1(wv, gk))
}
conclusions <- function(v) c(
  C1_ranking = unname(v["qwen3.6:latest"] > v["gemma4:latest"] &&
                      v["gemma4:latest"] > v["llama3.1:8b"]),
  C2_weighted_beats_majority = unname(v["weighted"] > v["majority"]))

# S0 -- must reproduce the shipped benchmark
s0 <- evaluate(gold$key)
bm <- readRDS("inst/extdata/llm_benchmark_v2.rds")$table
vb <- readRDS("inst/extdata/llm_vote_benchmark.rds")$table
stopifnot(isTRUE(all.equal(unname(s0[MODELS]), bm$f1[match(MODELS, bm$model)])),
          isTRUE(all.equal(unname(s0["majority"]), vb$f1[vb$rule == "majority"])),
          isTRUE(all.equal(unname(s0["weighted"]), vb$f1[vb$rule == "weighted_precision"])))

# S1 -- flagged claims as "do not care"
s1_sets <- list(paraphrase = gold$key[gold$f_para],
                polarity_cue = gold$key[gold$f_pol],
                low_confidence = gold$key[gold$f_low],
                any_flag = gold$key[gold$f_para | gold$f_pol | gold$f_low])
s1 <- do.call(rbind, c(list(cbind(scenario = "S0_published", n_ignored = 0L,
                                  as.data.frame(t(s0)), as.data.frame(t(conclusions(s0))))),
  lapply(names(s1_sets), function(n) {
    v <- evaluate(gold$key, ignore = s1_sets[[n]])
    cbind(scenario = paste0("S1_", n), n_ignored = length(s1_sets[[n]]),
          as.data.frame(t(v)), as.data.frame(t(conclusions(v))))
  })))

# S2 -- simulated annotator error
s2 <- do.call(rbind, lapply(RATES, function(rate) {
  n <- round(rate * nrow(gold))
  reps <- t(replicate(N_REP, {
    gk <- c(gold$key[-sample.int(nrow(gold), n)], rej$key[sample.int(nrow(rej), n)])
    v <- evaluate(gk)
    c(v, conclusions(v), diff = unname(v["weighted"] - v["majority"]))
  }))
  data.frame(rate = rate, n_changed_each_way = n, reps = N_REP,
             p_C1 = mean(reps[, "C1_ranking"]),
             p_C2 = mean(reps[, "C2_weighted_beats_majority"]),
             diff_median = stats::median(reps[, "diff"]),
             diff_lo = stats::quantile(reps[, "diff"], 0.025),
             diff_hi = stats::quantile(reps[, "diff"], 0.975),
             qwen_f1_lo = stats::quantile(reps[, "qwen3.6:latest"], 0.025),
             qwen_f1_hi = stats::quantile(reps[, "qwen3.6:latest"], 0.975),
             row.names = NULL)
}))

robust <- c(
  C1 = all(s1$C1_ranking) && s2$p_C1[s2$rate == 0.10] >= 0.95,
  C2 = all(s1$C2_weighted_beats_majority) && s2$p_C2[s2$rate == 0.10] >= 0.95)

print(s1, row.names = FALSE, digits = 3)
print(s2, row.names = FALSE, digits = 3)
print(robust)

saveRDS(list(provenance = edaphos_provenance(), gold = GOLD,
             n_gold = nrow(gold), n_rejected_pool = nrow(rej),
             s1_flags = s1, s2_noise = s2, robust = robust,
             criterion = "holds in every S1 scenario and in >= 95% of S2 replicates at the 10% rate",
             built_by = "data-raw/llm_gold_v21_sensitivity.R"),
        "inst/extdata/llm_gold_v21_sensitivity.rds", version = 3, compress = "xz")
message("wrote inst/extdata/llm_gold_v21_sensitivity.rds")
