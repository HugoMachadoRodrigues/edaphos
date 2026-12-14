# Pillar 1 — LLM-driven causal relation extraction.
#
# Pure-R bindings to three interchangeable backends via `httr2`:
#   * Ollama  — local, zero cost (default: gemma4:latest).
#   * OpenAI  — hosted; requires OPENAI_API_KEY.
#   * Anthropic — hosted; requires ANTHROPIC_API_KEY.
#
# Every backend returns the same tidy data.frame:
#   cause | effect | polarity | evidence | confidence
# so downstream code in R/causal_kg.R and R/causal_augment.R is
# backend-agnostic.

.causal_llm_prompt <- function() {
  voc <- .llm_vocabulary_table()
  voc_lines <- paste0("  ", voc$term, ": ", voc$definition, collapse = "\n")
  paste0(
"You are a causal-inference expert annotating pedology and soil-science ",
"literature.\n",
"\n",
"Your task: extract the explicit causal claims made by the passage ",
"below. Return a JSON object with a single key \"claims\" whose value ",
"is an array. Each array element must be an object with five fields:\n",
"  - cause      : the causal variable (lower snake_case)\n",
"  - effect     : the effect variable (lower snake_case)\n",
"  - polarity   : \"+\" if increasing the cause (or adopting the named ",
"practice) increases the effect, \"-\" if it decreases it\n",
"  - evidence   : a short (max 180 characters) quotation from the ",
"passage that supports the claim\n",
"  - confidence : a number in [0, 1] reflecting how definitive the ",
"evidence is (0.9 = unambiguous causal phrasing, 0.5 = suggestive, ",
"0.2 = speculative)\n",
"\n",
"Only extract claims that are EXPLICITLY SUPPORTED by the passage. ",
"Do not invent relationships. Return an empty array if none are ",
"present. Use these canonical variable names whenever one fits:\n",
voc_lines, "\n",
"\n",
"Output JSON object only, no prose, no markdown fences."
  )
}

# --- Backend: Ollama ---------------------------------------------------------

.causal_llm_call_ollama <- function(text, model, host,
                                    temperature, timeout_sec) {
  req <- httr2::request(host)
  req <- httr2::req_url_path(req, "/api/chat")
  req <- httr2::req_method(req, "POST")
  req <- httr2::req_timeout(req, timeout_sec)
  req <- httr2::req_body_json(req, list(
    model    = model,
    messages = list(
      list(role = "system", content = .causal_llm_prompt()),
      list(role = "user",   content = text)
    ),
    format  = "json",
    stream  = FALSE,
    options = list(temperature = temperature)
  ))
  resp <- httr2::req_perform(req)
  body <- httr2::resp_body_json(resp, simplifyVector = FALSE)
  message_content <- body$message$content %||% ""
  list(text = message_content, raw = body)
}

# --- Backend: OpenAI ---------------------------------------------------------

.causal_llm_call_openai <- function(text, model, temperature,
                                    timeout_sec, api_key) {
  req <- httr2::request("https://api.openai.com/v1/chat/completions")
  req <- httr2::req_method(req, "POST")
  req <- httr2::req_timeout(req, timeout_sec)
  req <- httr2::req_headers(req,
    Authorization = paste("Bearer", api_key),
    `Content-Type` = "application/json"
  )
  req <- httr2::req_body_json(req, list(
    model           = model,
    messages        = list(
      list(role = "system", content = .causal_llm_prompt()),
      list(role = "user",   content = text)
    ),
    temperature     = temperature,
    response_format = list(type = "json_object")
  ))
  resp <- httr2::req_perform(req)
  body <- httr2::resp_body_json(resp, simplifyVector = FALSE)
  message_content <- body$choices[[1L]]$message$content %||% ""
  list(text = message_content, raw = body)
}

# --- Backend: Anthropic ------------------------------------------------------

.causal_llm_call_anthropic <- function(text, model, temperature,
                                        timeout_sec, api_key) {
  req <- httr2::request("https://api.anthropic.com/v1/messages")
  req <- httr2::req_method(req, "POST")
  req <- httr2::req_timeout(req, timeout_sec)
  req <- httr2::req_headers(req,
    `x-api-key`       = api_key,
    `anthropic-version` = "2023-06-01",
    `Content-Type`    = "application/json"
  )
  req <- httr2::req_body_json(req, list(
    model       = model,
    max_tokens  = 2048L,
    temperature = temperature,
    system      = .causal_llm_prompt(),
    messages    = list(list(role = "user", content = text))
  ))
  resp <- httr2::req_perform(req)
  body <- httr2::resp_body_json(resp, simplifyVector = FALSE)
  # Anthropic returns a list of content blocks; take the first text block.
  blocks <- body$content
  text_blocks <- Filter(function(b) identical(b$type, "text"), blocks)
  msg <- if (length(text_blocks) > 0L) text_blocks[[1L]]$text else ""
  list(text = msg, raw = body)
}

# --- Parse LLM JSON response into a tidy claim data frame --------------------

.causal_llm_parse_claims <- function(raw_text) {
  # Strip accidental ``` fences / leading prose.
  s <- trimws(raw_text)
  # Grab from first "{" to the last "}" to survive minor framing noise.
  first <- regexpr("{", s, fixed = TRUE)[[1L]]
  last  <- max(gregexpr("}", s, fixed = TRUE)[[1L]])
  if (first < 1L || last < first) {
    return(data.frame(
      cause = character(0), effect = character(0),
      polarity = character(0), evidence = character(0),
      confidence = numeric(0),
      stringsAsFactors = FALSE
    ))
  }
  json_str <- substr(s, first, last)
  obj <- tryCatch(
    jsonlite::fromJSON(json_str, simplifyDataFrame = TRUE),
    error = function(e) NULL
  )
  claims <- obj$claims
  if (is.null(claims) || (is.data.frame(claims) && nrow(claims) == 0L) ||
      length(claims) == 0L) {
    return(data.frame(
      cause = character(0), effect = character(0),
      polarity = character(0), evidence = character(0),
      confidence = numeric(0),
      stringsAsFactors = FALSE
    ))
  }
  # Already a data frame (simplifyDataFrame = TRUE)?
  if (is.data.frame(claims)) {
    df <- claims
  } else {
    df <- do.call(rbind, lapply(claims, function(r) {
      data.frame(
        cause      = r$cause      %||% NA_character_,
        effect     = r$effect     %||% NA_character_,
        polarity   = r$polarity   %||% NA_character_,
        evidence   = r$evidence   %||% NA_character_,
        confidence = r$confidence %||% NA_real_,
        stringsAsFactors = FALSE
      )
    }))
  }
  # Normalise column presence & types.
  for (col in c("cause", "effect", "polarity", "evidence", "confidence")) {
    if (is.null(df[[col]])) df[[col]] <- if (col == "confidence") NA_real_
                                         else NA_character_
  }
  df$confidence <- suppressWarnings(as.numeric(df$confidence))
  df$polarity <- trimws(as.character(df$polarity))
  df$polarity[!df$polarity %in% c("+", "-")] <- NA_character_
  df$cause    <- tolower(trimws(df$cause))
  df$effect   <- tolower(trimws(df$effect))
  # Drop empty / self-loops.
  ok <- !is.na(df$cause) & !is.na(df$effect) &
        nzchar(df$cause) & nzchar(df$effect) &
        df$cause != df$effect
  df[ok, c("cause", "effect", "polarity", "evidence", "confidence"),
     drop = FALSE]
}

# TRUE when a raw model reply contains a JSON object with a `claims`
# key, i.e. when an empty parse result is a genuine "no claims" answer
# rather than a malformed reply.
.causal_llm_reply_parses <- function(raw_text) {
  if (is.null(raw_text) || length(raw_text) != 1L || is.na(raw_text))
    return(FALSE)
  s <- trimws(raw_text)
  first <- regexpr("{", s, fixed = TRUE)[[1L]]
  last  <- max(gregexpr("}", s, fixed = TRUE)[[1L]])
  if (first < 1L || last < first) return(FALSE)
  obj <- tryCatch(jsonlite::fromJSON(substr(s, first, last),
                                     simplifyDataFrame = TRUE),
                  error = function(e) NULL)
  is.list(obj) && "claims" %in% names(obj)
}

.causal_llm_default_model <- function(backend) {
  models <- c(ollama    = "gemma4:latest",
              openai    = "gpt-4o-mini",
              anthropic = "claude-sonnet-4-5")
  if (!(length(backend) == 1L && backend %in% names(models)))
    stop("Unknown backend: ", backend, call. = FALSE)
  unname(models[backend])
}

#' Extract causal claims from text via an LLM backend
#'
#' Calls a Large Language Model and returns a tidy table of causal
#' claims — one row per extracted `(cause, effect)` pair — with the
#' quoted evidence and the confidence reported by the model.
#'
#' Three backends are supported via a uniform prompt:
#' * `"ollama"`  — local, zero-cost Ollama server (default
#'   `host = "http://localhost:11434"`, default model
#'   `"gemma4:latest"`). For higher extraction quality switch to
#'   `model = "gemma4:26b"`.
#' * `"openai"` — OpenAI Chat Completions API with JSON mode; needs
#'   the `OPENAI_API_KEY` environment variable (default model
#'   `"gpt-4o-mini"`).
#' * `"anthropic"` — Claude Messages API; needs `ANTHROPIC_API_KEY`
#'   (default model `"claude-sonnet-4-5"`).
#'
#' The return value is backend-independent, so downstream
#' [causal_llm_ingest_abstract()] and [causal_kg_add_edge()] work the
#' same regardless of which model produced the claims.
#'
#' @param text Character scalar — the passage to annotate.
#' @param backend One of `"ollama"`, `"openai"`, `"anthropic"`.
#' @param model Optional model name; defaults vary by backend.
#' @param host Ollama server URL (ignored by the hosted backends).
#' @param temperature Sampling temperature. Defaults to `0` for
#'   reproducibility.
#' @param timeout_sec Request timeout in seconds.
#' @param api_key Optional API key overriding the environment variable.
#'
#' @return A data frame with columns `cause`, `effect`, `polarity`
#'   (`"+"`, `"-"`, or `NA` when the model gave none), `evidence` and
#'   `confidence`. Empty (zero rows) when the model returns no claims
#'   or the response cannot be parsed.
#' @export
#' @examplesIf interactive() && isTRUE(llm_kg_ollama_check(model = "gemma4:latest")$model_present)
#' abstract <- "In Cerrado soils, higher mean annual precipitation is
#'   associated with significantly increased topsoil organic carbon."
#' causal_llm_extract(abstract, backend = "ollama",
#'                    model = "gemma4:latest")
causal_llm_extract <- function(text,
                                backend = c("ollama", "openai", "anthropic"),
                                model   = NULL,
                                host    = "http://localhost:11434",
                                temperature = 0,
                                timeout_sec = 120,
                                api_key = NULL) {
  backend <- match.arg(backend)
  stopifnot(is.character(text), length(text) == 1L, !is.na(text),
            nchar(text) > 0L)
  if (is.null(model)) model <- .causal_llm_default_model(backend)

  result <- switch(
    backend,
    ollama    = .causal_llm_call_ollama(
      text, model = model, host = host,
      temperature = temperature, timeout_sec = timeout_sec
    ),
    openai    = {
      key <- api_key %||% Sys.getenv("OPENAI_API_KEY", "")
      if (!nzchar(key))
        stop("Set OPENAI_API_KEY or pass `api_key`.", call. = FALSE)
      .causal_llm_call_openai(text, model = model,
                              temperature = temperature,
                              timeout_sec = timeout_sec,
                              api_key = key)
    },
    anthropic = {
      key <- api_key %||% Sys.getenv("ANTHROPIC_API_KEY", "")
      if (!nzchar(key))
        stop("Set ANTHROPIC_API_KEY or pass `api_key`.", call. = FALSE)
      .causal_llm_call_anthropic(text, model = model,
                                  temperature = temperature,
                                  timeout_sec = timeout_sec,
                                  api_key = key)
    }
  )
  claims <- .causal_llm_parse_claims(result$text)
  attr(claims, "backend")      <- backend
  attr(claims, "model")        <- model
  attr(claims, "raw_response") <- result$text
  claims
}

#' Ingest an abstract into a pedogenetic Knowledge Graph
#'
#' Wrapper that calls [causal_llm_extract()] on a single passage and
#' then adds every returned claim as an edge of the supplied
#' `edaphos_causal_kg`. Claims whose `confidence` is below
#' `min_confidence` are discarded.
#'
#' @param kg An `edaphos_causal_kg` to update in place.
#' @param abstract Character scalar with the passage to annotate.
#' @param source Character scalar used as the `source` attribute of
#'   every added edge (a bibliographic key, a DOI, etc.).
#' @param min_confidence Numeric in `[0, 1]`. Claims with
#'   `confidence < min_confidence` are dropped before insertion.
#' @param ... Forwarded to [causal_llm_extract()] (`backend`,
#'   `model`, `host`, ...).
#' @return The updated `edaphos_causal_kg`. An attribute
#'   `"claims"` carries the tidy data frame that was actually
#'   inserted.
#' @examplesIf interactive() && isTRUE(llm_kg_ollama_check(model = "gemma4:latest")$model_present)
#' # Ollama needs no credentials, only a reachable server. The hosted
#' # backends take their key from the environment instead:
#' # backend = "openai" reads OPENAI_API_KEY, backend = "anthropic"
#' # reads ANTHROPIC_API_KEY, and both ignore `host`.
#' abstract <- paste(
#'   "Across 212 Cerrado profiles, mean annual precipitation was the",
#'   "dominant control on topsoil organic carbon, whereas slope",
#'   "position governed erosion losses under conventional tillage."
#' )
#'
#' kg <- causal_kg_new()
#' kg <- causal_llm_ingest_abstract(
#'   kg, abstract,
#'   source  = "Silva et al. 2019",
#'   backend = "ollama", model = "gemma4:latest",
#'   host    = "http://localhost:11434"
#' )
#'
#' # The "claims" attribute is what was INSERTED, not what the model
#' # returned -- anything below `min_confidence` is already gone. To
#' # audit what was discarded, call causal_llm_extract() yourself.
#' attr(kg, "claims")
#'
#' # It also carries the model's own labels, which the graph does not:
#' # node names are snake_cased on insertion, so a claim about
#' # "mean annual precipitation" becomes the node
#' # "mean_annual_precipitation".
#' causal_kg_edges(kg)$cause
#'
#' # Trap: min_confidence = 0 does not mean "keep everything". The
#' # filter is `!is.na(confidence) & confidence >= min_confidence`, so
#' # a claim whose confidence field the model omitted is dropped at
#' # every threshold, silently.
#' kg_all <- causal_llm_ingest_abstract(causal_kg_new(), abstract,
#'                                      source = "Silva et al. 2019",
#'                                      min_confidence = 0)
#'
#' # A cause and effect that differ only in spacing or hyphens
#' # ("soil organic carbon" vs "soil-organic-carbon") would collapse onto
#' # one node and form a self-loop. Such claims are dropped before
#' # insertion (and are absent from the "claims" attribute), so the other
#' # claims of the abstract are still added.
#' @export
causal_llm_ingest_abstract <- function(kg, abstract, source,
                                        min_confidence = 0.5, ...) {
  stopifnot(inherits(kg, "edaphos_causal_kg"),
            is.character(abstract), length(abstract) == 1L,
            is.character(source),   length(source)   == 1L)
  claims <- causal_llm_extract(abstract, ...)
  keep   <- !is.na(claims$confidence) & claims$confidence >= min_confidence
  claims <- .llm_drop_normalised_self_loops(claims[keep, , drop = FALSE])
  for (i in seq_len(nrow(claims))) {
    kg <- causal_kg_add_edge(
      kg,
      cause      = claims$cause[i],
      effect     = claims$effect[i],
      source     = source,
      evidence   = claims$evidence[i],
      confidence = claims$confidence[i]
    )
  }
  attr(kg, "claims") <- claims
  kg
}

# Drop claims whose cause and effect become the same node once
# `.normalise_node()` is applied: causal_kg_add_edge() refuses those as
# self-loops, and that error would abort the whole ingest.
.llm_drop_normalised_self_loops <- function(claims) {
  if (is.null(claims) || nrow(claims) == 0L) return(claims)
  loop <- .normalise_node(claims$cause) == .normalise_node(claims$effect)
  claims[is.na(loop) | !loop, , drop = FALSE]   # an NA node is not a loop
}

.cache_fallback_key <- function(source, abstract) {
  # Deterministic, filename-safe key for a (source, abstract) pair.
  # md5sum on a tempfile is CRAN-safe (only uses base + `tools`).
  txt <- paste0(as.character(source), "|",
                 as.character(abstract %||% ""))
  tf  <- tempfile(fileext = ".txt")
  on.exit(try(unlink(tf), silent = TRUE), add = TRUE)
  writeLines(txt, tf, useBytes = TRUE)
  as.character(tools::md5sum(tf))
}

#' Ingest a corpus of abstracts into a Knowledge Graph (resumable)
#'
#' Batched variant of [causal_llm_ingest_abstract()]. Runs the LLM
#' extractor sequentially over a data frame of abstracts, optionally
#' persisting per-abstract claim tables to a `cache_dir` so that
#' multi-hour / multi-day ingestion runs can be interrupted and
#' resumed without re-spending LLM compute.
#'
#' Every row's `(source, abstract)` pair is hashed into a stable
#' filename; when `cache_dir` is supplied and a cached JSON file
#' already exists for a row, the LLM call is skipped and the cached
#' claims are replayed into the KG. Failed rows (malformed JSON,
#' timeouts) are retried up to `max_retries` times with exponential
#' backoff. Progress reporting uses base R's `txtProgressBar` unless
#' a custom `progress` callback is passed.
#'
#' At 10 000+ abstracts the cache is what makes the workflow
#' operationally possible: re-running the function after any crash
#' picks up where the cache left off, and warm re-runs are near-
#' instantaneous.
#'
#' @param kg An `edaphos_causal_kg`.
#' @param abstracts Data frame with one row per abstract.
#' @param abstract_col,source_col Column names in `abstracts` holding
#'   the text and the provenance key respectively.
#' @param min_confidence Minimum confidence for an extracted claim to
#'   be inserted into the KG.
#' @param cache_dir Optional directory for per-row cached JSON
#'   responses. Enables resumable runs.
#' @param max_retries Integer — how many times to retry a failed LLM
#'   call before giving up on that row, so a row costs at most
#'   `max_retries + 1` calls.
#' @param progress Optional `function(i, n, source)` callback. When
#'   `NULL`, a `txtProgressBar` is shown.
#' @param ... Forwarded to [causal_llm_extract()] (`backend`,
#'   `model`, `host`, `temperature`, `timeout_sec`, `api_key`).
#' @return Updated `edaphos_causal_kg`. A `"failed"` attribute
#'   lists the rows (if any) that exhausted all retries.
#' @examplesIf interactive() && isTRUE(llm_kg_ollama_check(model = "gemma4:latest")$model_present)
#' corpus <- data.frame(
#'   source = c("Jenny 1941", "Minasny et al. 2017", "Poggio 2021"),
#'   abstract = c(
#'     "Climate governs the accumulation of soil organic matter.",
#'     "Wetter sites accumulate more carbon at equal parent material.",
#'     "A purely descriptive survey of Cerrado profile morphology."
#'   ),
#'   stringsAsFactors = FALSE
#' )
#'
#' # `cache_dir` is what makes a 10 000-abstract run survivable, so in
#' # real use it must OUTLIVE the R session. tempdir() is used here only
#' # so that the example leaves nothing behind: it is wiped on exit, and
#' # the next run would silently re-spend the whole corpus.
#' cache <- file.path(tempdir(), "cerrado_llm_cache")
#' kg <- causal_llm_ingest_corpus(
#'   causal_kg_new(), corpus,
#'   cache_dir = cache,
#'   backend   = "ollama",   # "openai" / "anthropic" read their key
#'   host      = "http://localhost:11434"   # from the environment
#' )
#'
#' # Each row is keyed by md5("source|abstract"). Re-running after a
#' # crash replays the stored claims rather than calling the LLM, so
#' # cached rows cost nothing and an interrupted run is resumable;
#' # editing one abstract re-queries that row alone.
#' kg <- causal_llm_ingest_corpus(causal_kg_new(), corpus,
#'                                cache_dir = cache)
#'
#' # Claims are cached UNFILTERED, so `min_confidence` is applied when
#' # they are replayed. Re-thresholding a finished corpus therefore
#' # costs nothing; only edges change, never the cache.
#' kg_loose <- causal_llm_ingest_corpus(causal_kg_new(), corpus,
#'                                      cache_dir = cache,
#'                                      min_confidence = 0.3)
#'
#' # Read "failed" carefully. A row is listed there when it yielded NO
#' # claims after `max_retries`, so a descriptive abstract that
#' # correctly produces nothing is reported exactly like a row whose
#' # LLM call kept erroring. It is not a list of network failures.
#' attr(kg, "failed")
#'
#' # Supplying `progress` replaces the default txtProgressBar, which
#' # is only shown for corpora of five rows or more.
#' kg <- causal_llm_ingest_corpus(
#'   causal_kg_new(), corpus, cache_dir = cache,
#'   progress = function(i, n, source)
#'     message(sprintf("[%d/%d] %s", i, n, source))
#' )
#' @export
causal_llm_ingest_corpus <- function(kg, abstracts,
                                     abstract_col = "abstract",
                                     source_col   = "source",
                                     min_confidence = 0.5,
                                     cache_dir   = NULL,
                                     max_retries = 2L,
                                     progress    = NULL, ...) {
  stopifnot(inherits(kg, "edaphos_causal_kg"),
            is.data.frame(abstracts),
            abstract_col %in% names(abstracts),
            source_col %in% names(abstracts))
  n <- nrow(abstracts)
  if (!is.null(cache_dir)) {
    dir.create(cache_dir, showWarnings = FALSE, recursive = TRUE)
  }
  pb <- NULL
  if (is.null(progress) && n >= 5L) {
    pb <- utils::txtProgressBar(min = 0L, max = n, style = 3L)
  }
  failed <- character(0)
  for (i in seq_len(n)) {
    src <- abstracts[[source_col]][i]
    abs <- abstracts[[abstract_col]][i]
    key <- .cache_fallback_key(src, abs)
    cache_file <- if (!is.null(cache_dir))
      file.path(cache_dir, paste0(key, ".json")) else NA_character_

    claims <- NULL
    # Cache hit -------------------------------------------------------
    if (!is.na(cache_file) && file.exists(cache_file)) {
      claims <- tryCatch(
        jsonlite::fromJSON(cache_file, simplifyDataFrame = TRUE),
        error = function(e) NULL
      )
      # An empty claim set is cached as `[]`, which jsonlite reads back
      # as an empty list rather than a data frame. Treat it, and any
      # other non-tabular content, as a miss so the row is re-queried.
      if (!is.data.frame(claims) || nrow(claims) == 0L) claims <- NULL
    }
    # Cache miss -- call LLM with retries -----------------------------
    if (is.null(claims)) {
      attempts <- 0L
      repeat {
        attempts <- attempts + 1L
        claims <- tryCatch(
          causal_llm_extract(abs, ...),
          error = function(e) {
            attr(e, "edaphos_error") <- conditionMessage(e)
            e
          }
        )
        if (!inherits(claims, "error") && nrow(claims) > 0L) break
        if (attempts > max_retries) {
          failed <- c(failed, src)
          claims <- data.frame(
            cause = character(0), effect = character(0),
            polarity = character(0), evidence = character(0),
            confidence = numeric(0),
            stringsAsFactors = FALSE
          )
          break
        }
        Sys.sleep(2 ^ attempts)   # exponential backoff
      }
      # Persist to cache
      if (!is.na(cache_file)) {
        try(jsonlite::write_json(claims, cache_file,
                                   pretty = FALSE, auto_unbox = TRUE),
            silent = TRUE)
      }
    }
    # Insert into KG --------------------------------------------------
    if (nrow(claims) > 0L) {
      keep <- !is.na(claims$confidence) &
              claims$confidence >= min_confidence
      claims <- .llm_drop_normalised_self_loops(claims[keep, , drop = FALSE])
      for (j in seq_len(nrow(claims))) {
        kg <- suppressWarnings(causal_kg_add_edge(
          kg,
          cause      = claims$cause[j],
          effect     = claims$effect[j],
          source     = src,
          evidence   = claims$evidence[j],
          confidence = claims$confidence[j]
        ))
      }
    }
    if (!is.null(pb)) utils::setTxtProgressBar(pb, i)
    if (!is.null(progress)) progress(i, n, src)
  }
  if (!is.null(pb)) close(pb)
  attr(kg, "failed") <- failed
  kg
}
