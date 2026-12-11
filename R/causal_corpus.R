# Pillar 1 — Literature ingestion clients.
#
# Two zero-configuration clients that return a tidy data frame of
# scientific abstracts, ready to be fed straight into the LLM
# extraction pipeline of R/causal_llm.R. Both hit **public, keyless**
# APIs so the default workflow does not require any account.
#
#   causal_corpus_scielo()     -> SciELO Brazil, via the Crossref API
#   causal_corpus_openalex()   -> OpenAlex Works API
#
# Google Scholar is intentionally not wrapped: it has no official
# public API and scraping is a Terms-of-Service liability.

.corpus_normalise_frame <- function(rows) {
  if (length(rows) == 0L) {
    return(data.frame(
      source   = character(0), title   = character(0),
      abstract = character(0), year    = integer(0),
      doi      = character(0), url     = character(0),
      stringsAsFactors = FALSE
    ))
  }
  df <- do.call(rbind, lapply(rows, function(r) {
    data.frame(
      source   = r$source   %||% NA_character_,
      title    = r$title    %||% NA_character_,
      abstract = r$abstract %||% NA_character_,
      year     = r$year     %||% NA_integer_,
      doi      = r$doi      %||% NA_character_,
      url      = r$url      %||% NA_character_,
      stringsAsFactors = FALSE
    )
  }))
  # Drop rows with empty abstracts — they are useless for extraction.
  df <- df[!is.na(df$abstract) & nzchar(trimws(df$abstract)), , drop = FALSE]
  rownames(df) <- NULL
  df
}

# --- SciELO (via the Crossref REST API) -------------------------------------
#
# The SciELO ArticleMeta API (articlemeta.scielo.org) has no keyword
# search: /api/v1/article/ answers only a (collection, code) lookup and
# returns HTTP 404 for `?q=`, and search.scielo.org sits behind a bot
# challenge. Keyword search over SciELO is therefore done through the
# public, keyless Crossref REST API, restricted to the DOI prefix SciELO
# registers its journals under (10.1590, SciELO Brazil) and to records
# that carry an abstract.

.crossref_jats_to_text <- function(x) {
  if (is.null(x) || length(x) == 0L || is.na(x[[1L]])) return(NA_character_)
  x <- gsub("<[^>]+>", " ", as.character(x[[1L]]))
  x <- gsub("&lt;", "<", x, fixed = TRUE)
  x <- gsub("&gt;", ">", x, fixed = TRUE)
  x <- gsub("&amp;", "&", x, fixed = TRUE)
  trimws(gsub("\\s+", " ", x))
}

.crossref_year <- function(it) {
  dp <- it$issued$`date-parts` %||% it$published$`date-parts`
  y  <- tryCatch(dp[[1L]][[1L]], error = function(e) NULL)
  suppressWarnings(as.integer(y %||% NA))
}

#' Query the SciELO literature corpus
#'
#' Searches SciELO Brazil (the journals whose DOIs SciELO registers
#' under the prefix `10.1590`) for articles matching `query`, through
#' the public, keyless **Crossref REST API**, and returns a tidy data
#' frame of abstracts ready for LLM extraction via
#' [causal_llm_ingest_corpus()]. Only records that expose an abstract
#' are requested, sorted by Crossref relevance. A record repeated
#' across result pages is kept once; to merge with other sources, pass
#' the combined frame to [causal_corpus_deduplicate()].
#'
#' The SciELO ArticleMeta API that earlier versions called has no
#' keyword search (`/api/v1/article/?q=` answers HTTP 404), so those
#' versions always returned an empty corpus with a warning.
#'
#' Coverage is therefore what Crossref holds for that prefix: SciELO
#' collections that register DOIs under another prefix are not
#' searched, and the search runs over Crossref's metadata (titles,
#' authors, journal), not over the full text. Abstracts arrive as JATS
#' XML and are reduced to plain text.
#'
#' @param query Character search string, passed to Crossref's `query`
#'   parameter.
#' @param max_results Integer cap on the number of articles fetched.
#'   The function pages through the API (cursor-based, up to 1000
#'   results per page) until `max_results` or the result set is
#'   exhausted.
#' @param from_year,to_year Optional integer year filters on the
#'   publication date (inclusive).
#' @param host Endpoint host (default `"api.crossref.org"`; override for
#'   a mirror or for testing).
#' @param timeout_sec Request timeout (seconds).
#'
#' @return A data frame with columns `source` (the DOI), `title`,
#'   `abstract`, `year`, `doi`, `url`. When the API cannot be reached a
#'   warning is raised and an empty frame with the same columns is
#'   returned.
#' @export
#' @examples
#' \donttest{
#' cerrado <- causal_corpus_scielo("Cerrado soil organic carbon",
#'                                 max_results = 5, timeout_sec = 10)
#' head(cerrado[, c("source", "title", "year")])
#' }
causal_corpus_scielo <- function(query,
                                  max_results = 50L,
                                  from_year = NULL,
                                  to_year   = NULL,
                                  host      = "api.crossref.org",
                                  timeout_sec = 120) {
  stopifnot(is.character(query), length(query) == 1L, nzchar(query))
  max_results <- as.integer(max_results)
  filters <- c("prefix:10.1590", "has-abstract:true")
  if (!is.null(from_year)) filters <- c(filters,
                                        paste0("from-pub-date:", from_year))
  if (!is.null(to_year))   filters <- c(filters,
                                        paste0("until-pub-date:", to_year))

  collected <- list()
  cursor    <- "*"
  while (length(collected) < max_results && !is.null(cursor)) {
    req <- httr2::request(paste0("https://", host, "/works"))
    req <- httr2::req_timeout(req, timeout_sec)
    req <- httr2::req_url_query(req,
      query  = query,
      filter = paste(filters, collapse = ","),
      rows   = min(1000L, max_results - length(collected)),
      select = "DOI,title,abstract,issued,URL",
      sort   = "relevance",
      order  = "desc",
      cursor = cursor
    )
    # Fail gracefully, as CRAN asks of anything that reaches the network:
    # an empty corpus plus a warning, never a raw curl condition, and the
    # warning says the emptiness is a network failure, not "no match".
    resp <- tryCatch(httr2::req_perform(req), error = function(e) e)
    if (inherits(resp, "condition")) {
      warning("SciELO search via Crossref failed (", conditionMessage(resp),
              "); returning the ", length(collected), " record(s) ",
              "fetched so far. This is a network failure, not an empty ",
              "search result.", call. = FALSE)
      break
    }
    body  <- httr2::resp_body_json(resp, simplifyVector = FALSE)
    items <- body$message$items %||% list()
    if (length(items) == 0L) break
    collected <- c(collected, items)
    # Relevance-sorted cursor paging can return a record on two pages.
    dois <- vapply(collected, function(it) as.character(it$DOI %||% NA),
                   character(1L))
    collected <- collected[is.na(dois) | !duplicated(dois)]
    nxt <- body$message$`next-cursor`
    cursor <- if (is.null(nxt) || identical(nxt, cursor)) NULL
              else as.character(nxt)
  }
  collected <- utils::head(collected, max_results)

  rows <- lapply(collected, function(it) {
    doi <- it$DOI %||% NA_character_
    list(
      source   = doi,
      title    = as.character(unlist(it$title))[1L] %||% NA_character_,
      abstract = .crossref_jats_to_text(it$abstract),
      year     = .crossref_year(it),
      doi      = doi,
      url      = it$URL %||% if (!is.na(doi))
                   paste0("https://doi.org/", doi) else NA_character_
    )
  })
  .corpus_normalise_frame(rows)
}

# --- OpenAlex ---------------------------------------------------------------
#
# OpenAlex's /works endpoint ships abstracts as an "inverted index":
# { "word": [positions, ...] }. We must reconstruct the linear abstract
# before the LLM can read it.

.openalex_abstract_from_inverted_index <- function(inv) {
  if (is.null(inv) || length(inv) == 0L) return(NA_character_)
  words <- names(inv)
  positions <- lapply(inv, unlist)
  n <- max(unlist(positions)) + 1L
  out <- rep(NA_character_, n)
  for (w in seq_along(words)) {
    for (pos in positions[[w]]) out[pos + 1L] <- words[w]
  }
  paste(out[!is.na(out)], collapse = " ")
}

#' Query the OpenAlex corpus
#'
#' Thin wrapper around the **OpenAlex Works API** (no account needed;
#' a courtesy `mailto=` parameter raises the user's rate-limit tier).
#' OpenAlex stores abstracts as an inverted index; they are
#' reconstructed to plain text here so the result is
#' LLM-extractor-ready.
#'
#' @param query Character search string.
#' @param max_results Integer cap on the total number of works
#'   fetched. The function transparently pages through the API
#'   (cursor-based, 200 results per page) until either `max_results`
#'   or the result set is exhausted.
#' @param from_year,to_year Optional integer year filters
#'   (inclusive).
#' @param mailto Optional email string sent as `mailto=` to identify
#'   the client and unlock the "polite" rate-limit pool.
#' @param timeout_sec Request timeout (seconds).
#'
#' @return A data frame with columns `source`, `title`, `abstract`,
#'   `year`, `doi`, `url`. If a request fails, a warning is raised and
#'   the records fetched before the failure are returned.
#' @export
#' @examples
#' \donttest{
#' oa <- causal_corpus_openalex("Cerrado soil organic carbon",
#'                               max_results = 5L, timeout_sec = 10)
#' head(oa[, c("source", "title", "year")])
#' }
causal_corpus_openalex <- function(query,
                                    max_results = 50L,
                                    from_year = NULL,
                                    to_year   = NULL,
                                    mailto    = NULL,
                                    timeout_sec = 120) {
  stopifnot(is.character(query), length(query) == 1L, nzchar(query))
  max_results <- as.integer(max_results)
  per_page <- 200L
  # Filter string shared across pages.
  filters <- character(0)
  if (!is.null(from_year)) filters <- c(filters,
                                        paste0("from_publication_date:",
                                               from_year, "-01-01"))
  if (!is.null(to_year))   filters <- c(filters,
                                        paste0("to_publication_date:",
                                               to_year, "-12-31"))
  filter_str <- if (length(filters) > 0L)
    paste(filters, collapse = ",") else NULL

  collected <- list()
  cursor    <- "*"
  while (length(collected) < max_results && !is.null(cursor)) {
    req <- httr2::request("https://api.openalex.org/works")
    req <- httr2::req_timeout(req, timeout_sec)
    req <- httr2::req_url_query(req,
                                 search   = query,
                                 per_page = per_page,
                                 cursor   = cursor)
    if (!is.null(mailto))     req <- httr2::req_url_query(req,
                                                            mailto = mailto)
    if (!is.null(filter_str)) req <- httr2::req_url_query(req,
                                                            filter = filter_str)
    resp <- tryCatch(httr2::req_perform(req), error = function(e) e)
    if (inherits(resp, "condition")) {
      # Same contract as causal_corpus_scielo(): keep what was fetched,
      # but never let a network failure pass for a short result set.
      warning("OpenAlex could not be reached (", conditionMessage(resp),
              "); returning the ", length(collected), " record(s) ",
              "fetched so far. This is a network failure, not an empty ",
              "search result.", call. = FALSE)
      break
    }
    body  <- httr2::resp_body_json(resp, simplifyVector = FALSE)
    items <- body$results %||% list()
    if (length(items) == 0L) break
    collected <- c(collected, items)
    cursor_next <- body$meta$next_cursor %||% NULL
    if (is.null(cursor_next)) break
    cursor <- as.character(unlist(cursor_next))[1L]
    if (is.na(cursor) || !nzchar(cursor)) break
  }
  collected <- utils::head(collected, max_results)

  rows <- lapply(collected, function(it) {
    doi <- it$doi %||% NA_character_
    doi_norm <- sub("^https?://doi.org/", "", doi %||% "")
    list(
      source   = it$id %||% doi %||% it$title %||% NA_character_,
      title    = it$title %||% NA_character_,
      abstract = .openalex_abstract_from_inverted_index(
        it$abstract_inverted_index
      ),
      year     = suppressWarnings(as.integer(it$publication_year %||% NA)),
      doi      = if (nzchar(doi_norm)) doi_norm else NA_character_,
      url      = it$id %||% NA_character_
    )
  })
  .corpus_normalise_frame(rows)
}

#' Deduplicate a corpus by DOI or title
#'
#' Collapses rows that refer to the same publication when combining
#' results from multiple sources (SciELO + OpenAlex frequently share
#' Brazilian pedology papers). DOI is the primary key when available;
#' a normalised lower-case title is the fallback.
#'
#' @param corpus Data frame with at minimum a `doi` and / or `title`
#'   column.
#' @param by Character vector of columns to deduplicate on. Default
#'   `c("doi","title")` — try DOI first, fall back to title.
#' @return A de-duplicated data frame.
#' @examples
#' # A merged SciELO + OpenAlex pull on Cerrado pedology: the same
#' # paper arrives twice, once per source, with the DOI cased
#' # differently.
#' corpus <- data.frame(
#'   source = c("scielo", "openalex", "openalex", "scielo"),
#'   title  = c("Soil organic carbon under Cerrado pasture",
#'              "soil organic  carbon under cerrado pasture",
#'              "Termite mounds and phosphorus availability",
#'              "Soil organic carbon under Cerrado pasture"),
#'   doi    = c("10.1590/S0100-06832011000100001",
#'              "10.1590/s0100-06832011000100001",
#'              "10.1016/j.geoderma.2019.05.001",
#'              NA_character_),
#'   stringsAsFactors = FALSE
#' )
#'
#' dedup <- causal_corpus_deduplicate(corpus)
#' dedup[, c("source", "doi")]
#'
#' # Rows 1 and 2 collapse on the case-folded DOI and the FIRST
#' # occurrence survives, so which record wins is decided by row
#' # order, not by record quality -- stack the feed you trust on top.
#' dedup$source[1]  # "scielo"
#'
#' # The trap: row 4 is that paper a third time but with no DOI, so
#' # it is keyed on its title while row 1 is keyed on its DOI. Keys
#' # drawn from different columns never match, and the duplicate
#' # survives.
#' nrow(dedup)  # 3, not 2
#'
#' # Forcing a single key space fixes it; title matching also folds
#' # case and collapses runs of whitespace.
#' nrow(causal_corpus_deduplicate(corpus, by = "title"))  # 2
#'
#' # Records with neither a DOI nor a title get an NA key and are all
#' # kept -- "unknown" is not treated as "the same".
#' blank <- data.frame(doi   = c(NA_character_, NA_character_),
#'                     title = c(NA_character_, NA_character_))
#' nrow(causal_corpus_deduplicate(blank))  # 2
#' @export
causal_corpus_deduplicate <- function(corpus, by = c("doi", "title")) {
  stopifnot(is.data.frame(corpus))
  df <- corpus
  key_doi   <- if ("doi" %in% by && "doi" %in% names(df))
    tolower(trimws(df$doi)) else rep(NA_character_, nrow(df))
  key_title <- if ("title" %in% by && "title" %in% names(df))
    tolower(gsub("\\s+", " ", trimws(df$title))) else rep(NA_character_,
                                                           nrow(df))
  key <- ifelse(!is.na(key_doi) & nzchar(key_doi), key_doi, key_title)
  keep <- !duplicated(key) | is.na(key)
  out  <- df[keep, , drop = FALSE]
  rownames(out) <- NULL
  out
}
