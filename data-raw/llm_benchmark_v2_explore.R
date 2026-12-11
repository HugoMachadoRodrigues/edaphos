#!/usr/bin/env Rscript
# ---------------------------------------------------------------------------
# data-raw/llm_benchmark_v2_explore.R
#
# EXPLORATORY, and labelled so wherever it is reported. The pre-declared
# benchmark is data-raw/llm_benchmark_v2_run.R (exact match on the controlled
# vocabulary). A first look at one model (gemma4) found most of its labels
# outside the vocabulary, so the pre-declared score cannot tell a model that
# misses relationships from one that finds them and names them freely. This
# script separates the two. It was written after seeing gemma4's pre-declared
# score and before any other model was scored.
#
# 1. Vocabulary compliance: share of predicted claims whose cause and effect
#    are both vocabulary terms.
# 2. In-vocabulary precision: precision over those claims only.
# 3. Relaxed matching: every predicted label is mapped to the nearest
#    vocabulary term by cosine similarity of nomic-embed-text embeddings
#    (label with underscores as spaces; term as "term: definition"), kept
#    only if the similarity reaches a threshold. No mapping is chosen by
#    hand. Reported at thresholds 0.6, 0.7, 0.8 and "nearest always", since
#    any single threshold would be arbitrary.
# 4. Recall decomposition at each threshold: of the gold claims, the share
#    found as stated, found reversed (effect -> cause), or not found.
#
# Input:  the cached extractions in data-raw/build/llm_v2/, the gold standard
# Output: inst/extdata/llm_benchmark_v2_explore.rds (aggregates)
# ---------------------------------------------------------------------------

suppressMessages(pkgload::load_all(".", quiet = TRUE))
MODELS <- c("gemma4:latest", "llama3.1:8b", "qwen3.6:latest")
CACHE  <- "data-raw/build/llm_v2"
THRESH <- c(0.6, 0.7, 0.8, 0)          # 0 = always the nearest term
EMB_MODEL <- "nomic-embed-text"

embed <- function(txt) {
  out <- list()
  for (i in seq(1, length(txt), by = 64)) {
    chunk <- txt[i:min(i + 63, length(txt))]
    req <- httr2::request("http://localhost:11434/api/embed")
    req <- httr2::req_body_json(req, list(model = EMB_MODEL, input = as.list(chunk)))
    out[[length(out) + 1]] <- do.call(rbind, lapply(
      httr2::resp_body_json(httr2::req_perform(req))$embeddings, unlist))
  }
  m <- do.call(rbind, out)
  m / sqrt(rowSums(m^2))
}

voc <- llm_annotation_vocabulary(definitions = TRUE)
V <- embed(paste0(voc$term, ": ", voc$definition))

gold_recs <- .jsonl_read("inst/extdata/cerrado_gold_standard_v2.jsonl")
gold <- do.call(rbind, lapply(gold_recs, function(r) if (NROW(r$claims))
  data.frame(id = r$abstract_id, cause = r$claims$cause, effect = r$claims$effect,
             stringsAsFactors = FALSE)))
gold <- gold[!duplicated(gold), ]
ids <- vapply(gold_recs, `[[`, "", "abstract_id")

preds_of <- function(model) {
  d <- file.path(CACHE, gsub("[^A-Za-z0-9.]", "_", model))
  do.call(rbind, lapply(ids, function(id) {
    f <- file.path(d, paste0(id, ".rds")); if (!file.exists(f)) return(NULL)
    cl <- readRDS(f)$claims
    if (!NROW(cl) || !all(c("cause", "effect") %in% names(cl))) return(NULL)
    data.frame(id = id, cause = vapply(cl$cause, .llm_canon_label, ""),
               effect = vapply(cl$effect, .llm_canon_label, ""),
               stringsAsFactors = FALSE)
  }))
}

rows <- list(); decomp <- list()
for (m in MODELS) {
  pr <- preds_of(m)
  if (is.null(pr)) next
  pr <- pr[!duplicated(pr), ]
  in_voc <- pr$cause %in% voc$term & pr$effect %in% voc$term
  kg <- paste(gold$id, gold$cause, gold$effect)
  # nearest vocabulary term for every distinct label
  labs <- unique(c(pr$cause, pr$effect))
  E <- embed(gsub("_", " ", labs))
  S <- E %*% t(V)
  best <- voc$term[max.col(S, ties.method = "first")]
  sim  <- apply(S, 1, max)
  names(best) <- names(sim) <- labs
  for (th in THRESH) {
    map <- function(x) ifelse(x %in% voc$term, x,
                              ifelse(sim[x] >= th, best[x], NA_character_))
    c2 <- map(pr$cause); e2 <- map(pr$effect)
    ok <- !is.na(c2) & !is.na(e2) & c2 != e2
    kp <- unique(paste(pr$id, c2, e2)[ok])
    kr <- unique(paste(pr$id, e2, c2)[ok])            # reversed
    found <- kg %in% kp
    rev   <- !found & kg %in% kr
    tp <- sum(kp %in% kg)
    P <- tp / length(kp); R <- mean(found)
    rows[[length(rows) + 1]] <- data.frame(
      model = m, threshold = ifelse(th == 0, "nearest", format(th)),
      n_pred = nrow(pr), vocab_compliance = mean(in_voc),
      in_vocab_precision = mean(paste(pr$id, pr$cause, pr$effect)[in_voc] %in% kg),
      mapped_claims = length(kp), precision = P, recall = R,
      f1 = 2 * P * R / (P + R), stringsAsFactors = FALSE)
    decomp[[length(decomp) + 1]] <- data.frame(
      model = m, threshold = ifelse(th == 0, "nearest", format(th)),
      found = mean(found), reversed = mean(rev), not_found = mean(!found & !rev))
  }
}
tab <- do.call(rbind, rows); dec <- do.call(rbind, decomp)
print(tab, row.names = FALSE, digits = 3); print(dec, row.names = FALSE, digits = 3)

saveRDS(list(
  provenance = edaphos_provenance(), exploratory = TRUE,
  note = paste("Exploratory, not pre-declared: written after seeing gemma4's",
               "pre-declared score, before any other model was scored."),
  embedding_model = EMB_MODEL,
  embedding_model_digest = local({
    tg <- httr2::resp_body_json(httr2::req_perform(
      httr2::request("http://localhost:11434/api/tags")))$models
    d <- Filter(function(m) startsWith(m$name, EMB_MODEL), tg)
    if (length(d)) d[[1]]$digest else NA_character_ }),
  ollama_version = httr2::resp_body_json(httr2::req_perform(
    httr2::request("http://localhost:11434/api/version")))$version,
  thresholds = THRESH, table = tab,
  recall_decomposition = dec, n_gold = nrow(gold),
  built_by = "data-raw/llm_benchmark_v2_explore.R"),
  "inst/extdata/llm_benchmark_v2_explore.rds", version = 3, compress = "xz")
message("wrote inst/extdata/llm_benchmark_v2_explore.rds")
