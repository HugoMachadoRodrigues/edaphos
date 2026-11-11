#!/usr/bin/env Rscript
# ---------------------------------------------------------------------------
# data-raw/llm_gold_corpus.R
#
# The corpus for the second LLM-extraction gold standard: REAL abstracts.
#
# The first gold standard (cerrado_gold_standard_v1.jsonl) is 30 synthetic
# abstracts written inside data-raw/llm_benchmark_gold_standard.R. This
# script replaces that corpus with published abstracts, retrieved from
# OpenAlex, on what controls soil organic carbon and related soil
# properties in the Brazilian Cerrado.
#
# Licence. Only works whose open-access licence allows redistribution with
# attribution are kept (CC BY, CC BY-SA, CC0, public domain), so the
# abstracts can ship in the package. Each record carries its DOI, its
# licence and its OpenAlex id, which is the attribution.
#
# Selection, declared before the first run:
#   * the queries below, English-language journal articles, open access
#     with one of the licences above, abstract present;
#   * abstract between 600 and 3,000 characters (shorter ones rarely state
#     a relationship; longer ones are usually structured summaries of
#     several studies);
#   * de-duplicated by OpenAlex id and by DOI;
#   * ranked by OpenAlex relevance, summed over the queries that found
#     the work, and the top N_KEEP kept.
#
# Output: inst/extdata/cerrado_gold_v2_corpus.jsonl
#         (abstract_id, doi, openalex_id, title, year, journal, license,
#          query_hits, abstract_text)
# ---------------------------------------------------------------------------

suppressMessages(pkgload::load_all(".", quiet = TRUE))

# 130 at first. Those yielded 202 draft claims, short of the 300-claim
# target, so the corpus was extended to 260: the first 130 are kept as
# they were (read back from the existing file) and the next works in the
# same ranking are appended, so no earlier record changes id or text.
N_KEEP   <- 260L
LICENCES <- c("cc-by", "cc-by-sa", "cc0", "public-domain")
QUERIES  <- c(
  "soil organic carbon Cerrado",
  "Cerrado land use change soil carbon",
  "Cerrado soil clay texture organic matter",
  "Cerrado fire soil properties",
  "Cerrado soil erosion",
  "Brazilian savanna soil organic matter",
  "Cerrado pasture cropland soil carbon stocks",
  "Cerrado soil bulk density compaction",
  "Cerrado precipitation climate soil carbon",
  "Cerrado Oxisol weathering"
)
UA <- "edaphos R package (https://github.com/HugoMachadoRodrigues/edaphos)"

fetch_query <- function(q) {
  req <- httr2::request("https://api.openalex.org/works")
  req <- httr2::req_url_query(req,
    search   = q,
    filter   = paste0("is_oa:true,has_abstract:true,language:en,",
                      "type:article,best_oa_location.license:",
                      paste(LICENCES, collapse = "|")),
    `per-page` = 200,
    select   = paste("id,doi,title,publication_year,relevance_score",
                     "abstract_inverted_index,best_oa_location",
                     "primary_location", sep = ","))
  req <- httr2::req_user_agent(req, UA)
  req <- httr2::req_retry(req, max_tries = 4)
  httr2::resp_body_json(httr2::req_perform(req))$results
}

# OpenAlex stores abstracts as word -> positions; rebuild the text.
deinvert <- function(inv) {
  if (is.null(inv) || !length(inv)) return(NA_character_)
  pos <- unlist(lapply(names(inv), function(w)
    stats::setNames(unlist(inv[[w]]), rep(w, length(inv[[w]])))))
  paste(names(sort(pos)), collapse = " ")
}

rows <- list()
for (q in QUERIES) {
  res <- fetch_query(q)
  message(sprintf("%-50s %4d works", q, length(res)))
  for (w in res) {
    rows[[length(rows) + 1L]] <- data.frame(
      openalex_id = w$id,
      doi         = sub("^https://doi.org/", "", w$doi %||% NA_character_),
      title       = w$title %||% NA_character_,
      year        = as.integer(w$publication_year %||% NA),
      journal     = w$primary_location$source$display_name %||% NA_character_,
      license     = w$best_oa_location$license %||% NA_character_,
      relevance   = as.numeric(w$relevance_score %||% 0),
      abstract_text = deinvert(w$abstract_inverted_index),
      query       = q,
      stringsAsFactors = FALSE)
  }
  Sys.sleep(1)
}
R <- do.call(rbind, rows)
message(sprintf("%d hits in all", nrow(R)))

R <- R[!is.na(R$abstract_text) & R$license %in% LICENCES, ]
R$abstract_text <- gsub("\\s+", " ", trimws(R$abstract_text))
R$abstract_text <- sub("^(Abstract|ABSTRACT)[:.]? *", "", R$abstract_text)
n <- nchar(R$abstract_text)
R <- R[n >= 600 & n <= 3000, ]

agg <- do.call(rbind, lapply(split(R, R$openalex_id), function(d) {
  d1 <- d[1, ]
  d1$relevance  <- sum(d$relevance)
  d1$query_hits <- length(unique(d$query))
  d1$query <- NULL
  d1
}))
agg <- agg[!duplicated(tolower(agg$doi)) | is.na(agg$doi), ]
# The same abstract can sit under two OpenAlex records (a preprint and its
# article, say), with different ids and DOIs. Compare the text too.
norm_txt <- function(x) gsub("[^a-z0-9]", "", tolower(x))
agg <- agg[order(-agg$relevance), ]
agg <- agg[!duplicated(norm_txt(agg$abstract_text)), ]
agg <- agg[order(-agg$relevance), ]
message(sprintf("%d unique works pass the filters", nrow(agg)))
out <- "inst/extdata/cerrado_gold_v2_corpus.jsonl"
old <- if (file.exists(out)) .jsonl_read(out) else list()
old_ids <- vapply(old, function(r) r$openalex_id, "")
old_txt <- vapply(old, function(r) norm_txt(r$abstract_text), "")
agg <- agg[!agg$openalex_id %in% old_ids &
           !norm_txt(agg$abstract_text) %in% old_txt, ]
keep <- utils::head(agg, N_KEEP - length(old))
keep$abstract_id <- sprintf("CER2_%03d", length(old) + seq_len(nrow(keep)))

recs <- lapply(seq_len(nrow(keep)), function(i) {
  k <- keep[i, ]
  list(abstract_id = k$abstract_id, doi = k$doi,
       openalex_id = k$openalex_id, title = k$title, year = k$year,
       journal = k$journal, license = k$license,
       query_hits = k$query_hits, abstract_text = k$abstract_text)
})
recs <- c(old, recs)
.jsonl_write(recs, out)
lic <- table(vapply(recs, function(r) r$license, ""))
message(sprintf("wrote %s: %d abstracts (%d kept, %d added); licences: %s",
                out, length(recs), length(old), nrow(keep),
                paste(names(lic), lic, sep = " ", collapse = ", ")))
