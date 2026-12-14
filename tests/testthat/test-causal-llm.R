# CI-safe tests: live HTTP to Ollama / OpenAI / Anthropic is never
# exercised. The extraction pipeline is validated by two classes of
# assertion:
#   (i) `.causal_llm_parse_claims()` is a pure-R function and therefore
#       unit-testable on hard-coded LLM JSON strings;
#   (ii) end-to-end extraction is exercised under `httr2::with_mocked_responses`
#       so no network call leaks out of the test harness.

test_that(".causal_llm_parse_claims parses a canonical Gemma-style response", {
  raw <- paste0(
    "{\"claims\":[",
    "{\"cause\":\"precipitation\",\"effect\":\"soc\",",
    " \"evidence\":\"higher MAP drives SOC accumulation\",",
    " \"confidence\":0.9},",
    "{\"cause\":\"slope\",\"effect\":\"erosion\",",
    " \"evidence\":\"steeper slopes enhance erosional loss\",",
    " \"confidence\":0.85}",
    "]}"
  )
  out <- .causal_llm_parse_claims(raw)
  expect_identical(nrow(out), 2L)
  expect_identical(out$cause, c("precipitation", "slope"))
  expect_identical(out$effect, c("soc", "erosion"))
  expect_equal(out$confidence, c(0.9, 0.85))
})

test_that(".causal_llm_parse_claims handles an empty claims array", {
  out <- .causal_llm_parse_claims("{\"claims\": []}")
  expect_s3_class(out, "data.frame")
  expect_identical(nrow(out), 0L)
  expect_named(out,
               c("cause", "effect", "polarity", "evidence", "confidence"))
})

test_that(".causal_llm_parse_claims survives markdown fences and prose", {
  raw <- paste0("Here is the",
                " JSON:\n```json\n{\"claims\":[{\"cause\":\"a\",\"effect\":\"b",
                "\",\"evidence\":\"x\",\"confidence\":0.7}]}\n```")
  out <- .causal_llm_parse_claims(raw)
  expect_identical(nrow(out), 1L)
  expect_identical(out$cause, "a")
})

test_that(".causal_llm_parse_claims drops self-loops and empty rows", {
  raw <- paste0(
    "{\"claims\":[",
    "{\"cause\":\"x\",\"effect\":\"x\",\"evidence\":\"\",\"confidence\":0.8},",
    "{\"cause\":\"\",\"effect\":\"y\",\"evidence\":\"\",\"confidence\":0.8},",
    "{\"cause\":\"a\",\"effect\":\"b\",\"evidence\":\"e\",\"confidence\":0.9}",
    "]}"
  )
  out <- .causal_llm_parse_claims(raw)
  expect_identical(nrow(out), 1L)
  expect_identical(out$cause, "a")
})

test_that("causal_llm_extract with mocked Ollama end-to-end", {
  skip_if_not_installed("httr2")
  mock_body <- list(
    message = list(
      role = "assistant",
      content = paste0(
        "{\"claims\":[",
        "{\"cause\":\"precipitation\",\"effect\":\"soc\",",
        " \"evidence\":\"MAP drives SOC\",\"confidence\":0.88}",
        "]}"
      )
    )
  )
  mock_resp <- httr2::response_json(body = mock_body)
  out <- httr2::with_mocked_responses(
    mock = function(req) mock_resp,
    {
      causal_llm_extract(
        "In Cerrado Oxisols, higher MAP drives SOC accumulation.",
        backend = "ollama", model = "gemma4:latest"
      )
    }
  )
  expect_identical(nrow(out), 1L)
  expect_identical(out$cause,  "precipitation")
  expect_identical(out$effect, "soc")
  expect_equal(out$confidence, 0.88)
})

test_that("causal_llm_ingest_abstract adds extracted claims to the KG", {
  skip_if_not_installed("httr2")
  skip_if_not_installed("igraph")
  mock_body <- list(
    message = list(
      role = "assistant",
      content = paste0(
        "{\"claims\":[",
        "{\"cause\":\"precipitation\",\"effect\":\"soc\",",
        " \"evidence\":\"text\",\"confidence\":0.9},",
        "{\"cause\":\"slope\",\"effect\":\"erosion\",",
        " \"evidence\":\"text\",\"confidence\":0.8}",
        "]}"
      )
    )
  )
  mock_resp <- httr2::response_json(body = mock_body)
  kg <- causal_kg_new()
  kg <- httr2::with_mocked_responses(
    mock = function(req) mock_resp,
    {
      causal_llm_ingest_abstract(
        kg, "abstract text", source = "Mock2026",
        backend = "ollama", model = "gemma4:latest"
      )
    }
  )
  e <- causal_kg_edges(kg)
  expect_identical(nrow(e), 2L)
  expect_true(all(e$source == "Mock2026"))
})

test_that("causal_llm_ingest_corpus iterates over a data frame", {
  skip_if_not_installed("httr2")
  skip_if_not_installed("igraph")
  responses <- list(
    list(message = list(role = "assistant", content =
      paste0("{\"claims\":[{\"cause\":\"a\",\"effect\":\"b\",\"evidence\":\"t",
             "\",\"confidence\":0.9}]}"))),
    list(message = list(role = "assistant", content =
      paste0("{\"claims\":[{\"cause\":\"b\",\"effect\":\"c\",\"evidence\":\"t",
             "\",\"confidence\":0.9}]}")))
  )
  idx <- 0L
  here <- environment()  # the mock below updates this test's variables
  kg <- causal_kg_new()
  corpus <- data.frame(
    source   = c("S1", "S2"),
    abstract = c("text1", "text2"),
    stringsAsFactors = FALSE
  )
  kg <- httr2::with_mocked_responses(
    mock = function(req) {
      here$idx <- idx + 1L
      httr2::response_json(body = responses[[idx]])
    },
    {
      causal_llm_ingest_corpus(
        kg, corpus,
        abstract_col = "abstract", source_col = "source",
        backend = "ollama", model = "gemma4:latest"
      )
    }
  )
  e <- causal_kg_edges(kg)
  expect_identical(nrow(e), 2L)
  expect_setequal(e$source, c("S1", "S2"))
})

test_that(".causal_llm_parse_claims keeps polarity and never invents one", {
  out <- .causal_llm_parse_claims(paste0(
    '{"claims":[{"cause":"no_tillage","effect":"soc","polarity":"+",',
    '"evidence":"x","confidence":0.8},',
    '{"cause":"clay","effect":"soc","polarity":"up"},',
    '{"cause":"fire_frequency","effect":"soc"}]}'))
  expect_identical(out$polarity, c("+", NA, NA))
})

test_that("the extraction prompt lists every vocabulary term", {
  p <- .causal_llm_prompt()
  for (t in llm_annotation_vocabulary()) expect_match(p, paste0("  ", t, ": "),
                                                      fixed = TRUE)
})

.claims_df <- function(cause, effect, conf = 0.9) {
  data.frame(cause = cause, effect = effect, polarity = "+",
             evidence = "q", confidence = conf, stringsAsFactors = FALSE)
}

test_that("causal_llm_ingest_corpus replays an empty cached row instead of crashing", {
  skip_if_not_installed("igraph")
  cache <- withr::local_tempdir()
  corpus <- data.frame(source = "S1", abstract = "text1",
                       stringsAsFactors = FALSE)
  key <- .cache_fallback_key("S1", "text1")
  # What the function itself writes for a row that produced no claims.
  writeLines("[]", file.path(cache, paste0(key, ".json")))
  testthat::local_mocked_bindings(
    causal_llm_extract = function(text, ...) .claims_df("a", "b")
  )
  kg <- causal_llm_ingest_corpus(causal_kg_new(), corpus, cache_dir = cache)
  expect_identical(nrow(causal_kg_edges(kg)), 1L)
})

test_that("causal_llm_ingest_corpus makes max_retries + 1 attempts", {
  skip_if_not_installed("igraph")
  calls <- 0L
  here <- environment()  # the mock below updates this test's variables
  testthat::local_mocked_bindings(
    causal_llm_extract = function(text, ...) {
      here$calls <- calls + 1L
      stop("transient")
    }
  )
  corpus <- data.frame(source = "S1", abstract = "text1",
                       stringsAsFactors = FALSE)
  kg <- causal_llm_ingest_corpus(causal_kg_new(), corpus, max_retries = 0L)
  expect_identical(calls, 1L)
  expect_identical(attr(kg, "failed"), "S1")
})

test_that("claims that are self-loops only after normalisation are skipped", {
  skip_if_not_installed("igraph")
  testthat::local_mocked_bindings(
    causal_llm_extract = function(text, ...)
      .claims_df(c("soil organic carbon", "clay"),
                 c("soil-organic-carbon", "soc"))
  )
  kg <- causal_llm_ingest_abstract(causal_kg_new(), "x", source = "S")
  e <- causal_kg_edges(kg)
  expect_identical(nrow(e), 1L)
  expect_identical(e$cause, "clay")
  corpus <- data.frame(source = c("S1", "S2"), abstract = c("x", "y"),
                       stringsAsFactors = FALSE)
  kg2 <- causal_llm_ingest_corpus(causal_kg_new(), corpus)
  expect_identical(nrow(causal_kg_edges(kg2)), 1L)
})
