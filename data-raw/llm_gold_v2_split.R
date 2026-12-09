#!/usr/bin/env Rscript
# ---------------------------------------------------------------------------
# data-raw/llm_gold_v2_split.R
#
# Freezes a test set of the v2 gold standard.
#
# PRE-DECLARED, before any model or prompt
# is tuned on a split.
#
# Unit. The abstract: every claim of an abstract goes to the same side, so no
#   abstract is seen in training and scored in test.
# Size. A target of 70 of the 260 abstracts (27%) in test, the rest in train.
#   The stratification fills labels, not an exact count; with this seed it
#   puts 72 abstracts (93 claims) in test.
# Stratification. Iterative multi-label stratification (Sechidis, Tsoumakas
#   and Vlahavas 2011) over the vocabulary terms that appear in each
#   abstract's gold claims, with "no_claim" as the label of an abstract
#   without claims, so rare terms and claim-free abstracts are represented
#   on both sides in proportion. Seed 20261209.
# Use. Nothing is tuned on the test abstracts: prompts, voting weights,
#   thresholds and models are fitted on train only, and test is scored once.
#   Results already published on all 260 abstracts (llm_benchmark_v2,
#   llm_vote_benchmark) are kept as they are and labelled as such.
#
# Output: inst/extdata/cerrado_gold_v2_split.csv (abstract_id, split)
# ---------------------------------------------------------------------------

suppressMessages(pkgload::load_all(".", quiet = TRUE))
GOLD   <- "inst/extdata/cerrado_gold_standard_v2.jsonl"
OUT    <- "inst/extdata/cerrado_gold_v2_split.csv"
N_TEST <- 70L
SEED   <- 20261209L

gold <- .jsonl_read(GOLD)
ids  <- vapply(gold, `[[`, "", "abstract_id")
labs <- lapply(gold, function(r) {
  cl <- r$claims
  if (!NROW(cl)) "no_claim" else sort(unique(c(cl$cause, cl$effect)))
})
names(labs) <- ids

set.seed(SEED)
r <- c(test = N_TEST / length(ids), train = 1 - N_TEST / length(ids))
all_l <- sort(unique(unlist(labs)))
cnt <- table(factor(unlist(labs), levels = all_l))
need <- rbind(test = r[["test"]] * cnt, train = r[["train"]] * cnt)
size <- c(test = N_TEST, train = length(ids) - N_TEST)
side <- stats::setNames(rep(NA_character_, length(ids)), ids)

while (anyNA(side)) {
  left <- ids[is.na(side)]
  rem <- table(factor(unlist(labs[left]), levels = all_l))
  rem <- rem[rem > 0]
  # the label with fewest unassigned abstracts, ties broken at random
  l <- names(rem)[rem == min(rem)]
  l <- l[sample.int(length(l), 1L)]
  pool <- left[vapply(labs[left], function(x) l %in% x, TRUE)]
  for (a in pool[sample.int(length(pool))]) {
    d <- need[, l]
    cand <- names(d)[d == max(d)]
    if (length(cand) > 1L) {
      s <- size[cand]; cand <- names(s)[s == max(s)]
    }
    s_side <- cand[sample.int(length(cand), 1L)]
    side[a] <- s_side
    need[s_side, labs[[a]]] <- need[s_side, labs[[a]]] - 1
    size[s_side] <- size[s_side] - 1
  }
}

split <- data.frame(abstract_id = ids, split = unname(side[ids]),
                    stringsAsFactors = FALSE)
utils::write.csv(split, OUT, row.names = FALSE)

n_claims <- vapply(gold, function(r) NROW(r$claims), 0L)
cat(sprintf("test: %d abstracts, %d claims; train: %d abstracts, %d claims\n",
            sum(split$split == "test"), sum(n_claims[split$split == "test"]),
            sum(split$split == "train"), sum(n_claims[split$split == "train"])))
cov <- sapply(all_l, function(l) c(
  all  = sum(vapply(labs, function(x) l %in% x, TRUE)),
  test = sum(vapply(labs[split$abstract_id[split$split == "test"]],
                    function(x) l %in% x, TRUE))))
cat("labels in >= 2 abstracts but absent from test: ",
    paste(colnames(cov)[cov["all", ] >= 2 & cov["test", ] == 0],
          collapse = ", "), "\n")
message("wrote ", OUT)
