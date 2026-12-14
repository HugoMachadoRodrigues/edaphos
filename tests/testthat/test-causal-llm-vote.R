# Pillar 1 v1.1.0 tests: multi-extractor LLM voting.
#
# Every test mocks `causal_llm_extract` via testthat::local_mocked_
# bindings so the suite runs offline and deterministically.

.mock_claims <- function(triples, backend = "mock", model = "mock-1") {
  if (nrow(triples) == 0L) {
    df <- data.frame(cause = character(0), effect = character(0),
                      evidence = character(0), confidence = numeric(0),
                      stringsAsFactors = FALSE)
  } else {
    df <- data.frame(
      cause      = tolower(triples$cause),
      effect     = tolower(triples$effect),
      evidence   = triples$evidence %||% rep(NA_character_, nrow(triples)),
      confidence = triples$confidence %||% rep(0.9, nrow(triples)),
      stringsAsFactors = FALSE
    )
  }
  attr(df, "backend") <- backend
  attr(df, "model")   <- model
  df
}

.make_backends <- function() {
  list(
    list(backend = "ollama",    model = "gemma4:latest", id = "ollama_g4"),
    list(backend = "openai",    model = "gpt-4o-mini",    id = "openai_mini"),
    list(backend = "anthropic", model = "claude-sonnet-4-6", id = "ant_s46")
  )
}

.three_way_answers <- list(
  ollama_g4 = data.frame(
    cause  = c("precipitation", "slope"),
    effect = c("soc",            "soc"),
    evidence = c("MAP drives SOC", "slope drives erosion"),
    confidence = c(0.9, 0.8),
    stringsAsFactors = FALSE
  ),
  openai_mini = data.frame(
    cause  = c("precipitation", "ndvi"),
    effect = c("soc",            "soc"),
    evidence = c("MAP->SOC",       "NDVI->SOC"),
    confidence = c(0.85, 0.7),
    stringsAsFactors = FALSE
  ),
  ant_s46 = data.frame(
    cause  = "precipitation",
    effect = "soc",
    evidence = "claude MAP->SOC",
    confidence = 0.95,
    stringsAsFactors = FALSE
  )
)

# Inject per-backend responses through a local mock of
# causal_llm_extract.
.mock_extract_factory <- function(answers) {
  function(text, backend, model = NULL, ...) {
    id <- paste0(
      switch(backend,
              ollama    = "ollama_g4",
              openai    = "openai_mini",
              anthropic = "ant_s46")
    )
    .mock_claims(answers[[id]], backend = backend,
                  model = model %||% "mock")
  }
}

test_that("voting='majority' keeps edges asserted by >= ceil(N/2)", {
  testthat::local_mocked_bindings(
    causal_llm_extract = .mock_extract_factory(.three_way_answers)
  )
  cons <- causal_llm_vote(
    abstract = "foo",
    backends = .make_backends(),
    voting   = "majority"
  )
  expect_s3_class(cons, "data.frame")
  # precipitation -> soc is asserted by all three, slope->soc only by 1,
  # ndvi->soc only by 1. With N=3, min_support defaults to 2, so only
  # precipitation->soc survives.
  expect_identical(nrow(cons), 1L)
  expect_identical(cons$cause[1L],  "precipitation")
  expect_identical(cons$effect[1L], "soc")
  expect_identical(cons$n_backends[1L], 3L)
  expect_gt(cons$mean_confidence[1L], 0.8)
})

test_that("voting='intersection' keeps only edges asserted by EVERY backend", {
  testthat::local_mocked_bindings(
    causal_llm_extract = .mock_extract_factory(.three_way_answers)
  )
  cons <- causal_llm_vote(
    abstract = "foo",
    backends = .make_backends(),
    voting   = "intersection"
  )
  expect_identical(nrow(cons), 1L)   # only precipitation->soc is universal
  expect_identical(cons$n_backends[1L], 3L)
})

test_that("voting='weighted' honours the weights vector", {
  testthat::local_mocked_bindings(
    causal_llm_extract = .mock_extract_factory(.three_way_answers)
  )
  # Make the openai extractor heavily favoured so that ndvi->soc
  # (asserted only by openai) squeaks past a tuned threshold that
  # slope->soc (asserted only by ollama, weight 0.1) would fail.
  cons <- causal_llm_vote(
    abstract = "foo",
    backends = .make_backends(),
    voting   = "weighted",
    weights  = c(0.1, 10, 1),
    threshold = 5
  )
  expect_true(any(cons$cause == "precipitation" & cons$effect == "soc"))
  expect_true(any(cons$cause == "ndvi"          & cons$effect == "soc"))
  expect_false(any(cons$cause == "slope"        & cons$effect == "soc"))
})

test_that("majority with min_support=1 keeps every unique edge", {
  testthat::local_mocked_bindings(
    causal_llm_extract = .mock_extract_factory(.three_way_answers)
  )
  cons <- causal_llm_vote(
    abstract = "foo",
    backends = .make_backends(),
    voting   = "majority",
    min_support = 1L
  )
  expect_identical(sort(paste(cons$cause, cons$effect)),
                sort(c("precipitation soc", "slope soc", "ndvi soc")))
})

test_that(
    paste0("causal_llm_ingest_abstract_voted inserts consensus edges with",
           " voted source tag"), {
  testthat::local_mocked_bindings(
    causal_llm_extract = .mock_extract_factory(.three_way_answers)
  )
  kg <- causal_kg_new()
  kg <- causal_llm_ingest_abstract_voted(
    kg,
    abstract = "foo",
    source   = "Ferreira 2021",
    backends = .make_backends(),
    voting   = "majority",
    min_confidence = 0.5
  )
  e <- causal_kg_edges(kg)
  expect_identical(nrow(e), 1L)
  expect_identical(e$cause[1L],  "precipitation")
  expect_identical(e$effect[1L], "soc")
  # Source tag records the vote metadata.
  expect_true(grepl("vote(majority,n=3)", e$source[1L], fixed = TRUE))
  expect_true(grepl("Ferreira 2021", e$source[1L], fixed = TRUE))
})

test_that("a crashing backend emits a warning but the vote survives", {
  # Only two backends answer; one raises.
  testthat::local_mocked_bindings(
    causal_llm_extract = function(text, backend, model = NULL, ...) {
      if (backend == "openai") {
        stop("simulated API failure")
      }
      id <- switch(backend, ollama = "ollama_g4", anthropic = "ant_s46")
      .mock_claims(.three_way_answers[[id]], backend = backend)
    }
  )
  expect_warning(
    cons <- causal_llm_vote(
      abstract = "foo", backends = .make_backends(),
      voting   = "majority"
    ),
    regexp = "backend 'openai"
  )
  # precipitation -> soc still asserted by 2 of 3 => survives majority.
  expect_true(any(cons$cause == "precipitation" & cons$effect == "soc"))
})

test_that("causal_llm_vote rejects fewer than 2 backends", {
  expect_error(
    causal_llm_vote("foo", backends = list(list(backend = "ollama"))),
    regexp = "length\\(backends\\) >= 2L"
  )
})

test_that(
    "voted ingest sets the documented `claims` and `per_backend` attributes", {
  testthat::local_mocked_bindings(
    causal_llm_extract = .mock_extract_factory(.three_way_answers)
  )
  kg <- causal_llm_ingest_abstract_voted(
    causal_kg_new(), abstract = "foo", source = "Ferreira 2021",
    backends = .make_backends(), voting = "majority")
  expect_s3_class(attr(kg, "claims"), "data.frame")
  expect_identical(nrow(attr(kg, "claims")), 1L)
  pb <- attr(kg, "per_backend")
  expect_s3_class(pb, "data.frame")
  expect_setequal(unique(pb$backend_id),
                  c("ollama_g4", "openai_mini", "ant_s46"))
})

test_that("the voted source tag counts the backends behind each edge and avoids ' | '", {
  testthat::local_mocked_bindings(
    causal_llm_extract = .mock_extract_factory(.three_way_answers)
  )
  kg <- causal_llm_ingest_abstract_voted(
    causal_kg_new(), abstract = "foo", source = "Ferreira 2021",
    backends = .make_backends(), voting = "majority", min_support = 1L)
  e <- causal_kg_edges(kg)
  expect_false(any(grepl(" | ", e$source, fixed = TRUE)))
  expect_match(e$source[e$cause == "precipitation"], "n=3", fixed = TRUE)
  expect_match(e$source[e$cause == "slope"], "n=1", fixed = TRUE)
})

test_that("an NA confidence does not turn the weighted score into NA", {
  ans <- .three_way_answers
  ans$ollama_g4$confidence[1] <- NA_real_
  testthat::local_mocked_bindings(
    causal_llm_extract = .mock_extract_factory(ans)
  )
  cons <- causal_llm_vote("foo", backends = .make_backends(),
                          voting = "weighted", threshold = 0.5)
  expect_false(anyNA(cons$weighted_confidence))
  expect_false(anyNA(cons$cause))
  expect_true("precipitation" %in% cons$cause)
})

test_that("duplicate backend ids are refused", {
  b <- list(list(backend = "ollama", model = "gemma4:latest"),
            list(backend = "ollama", model = "gemma4:latest"))
  expect_error(causal_llm_vote("foo", backends = b), "unique")
})

test_that("labels that differ only in spacing count as the same edge", {
  ans <- .three_way_answers
  ans$ollama_g4$cause[2]   <- "soil organic carbon"
  ans$ollama_g4$effect[2]  <- "erosion"
  ans$openai_mini$cause[2] <- "soil_organic_carbon"
  ans$openai_mini$effect[2] <- "erosion"
  testthat::local_mocked_bindings(
    causal_llm_extract = .mock_extract_factory(ans)
  )
  cons <- causal_llm_vote("foo", backends = .make_backends(),
                          voting = "majority")
  expect_true(any(cons$cause == "soil_organic_carbon" &
                  cons$effect == "erosion" & cons$n_backends == 2L))
})

# ---- calibrated weighted voting (the default of the voted ingest) ----------

.bench_backends <- function() list(
  list(backend = "ollama", model = "gemma4:latest",  id = "g"),
  list(backend = "ollama", model = "llama3.1:8b",    id = "l"),
  list(backend = "ollama", model = "qwen3.6:latest", id = "q"))

.bench_extract <- function(answers) function(text, backend, model = NULL, ...)
  .mock_claims(answers[[model]], backend = backend, model = model)

test_that("calibrated weights are the benchmark's precisions", {
  tab <- readRDS(system.file("extdata", "llm_benchmark_v2.rds",
                             package = "edaphos"))$table
  w <- causal_llm_vote_weights()
  expect_identical(unname(w), tab$precision)
  expect_named(w, tab$model)
  expect_named(causal_llm_vote_weights(c("qwen3.6:latest", "gemma4:latest")),
               c("qwen3.6:latest", "gemma4:latest"))
  expect_error(causal_llm_vote_weights("gpt-4o-mini"), "No calibrated weight")
})

test_that("the voted ingest defaults to the calibrated weighted vote", {
  one <- function(cause, conf) data.frame(cause = cause, effect = "soc",
    evidence = NA_character_, confidence = conf, stringsAsFactors = FALSE)
  # qwen alone (the most precise model) asserts slope -> soc at 0.9;
  # gemma and llama together assert ndvi -> soc. A majority keeps ndvi and
  # drops slope; the calibrated weights do the opposite.
  answers <- list(
    "gemma4:latest"  = one("ndvi",  0.9),
    "llama3.1:8b"    = one("ndvi",  0.9),
    "qwen3.6:latest" = one("slope", 0.9))
  testthat::local_mocked_bindings(causal_llm_extract = .bench_extract(answers))
  kg <- causal_llm_ingest_abstract_voted(causal_kg_new(), abstract = "foo",
          source = "S", backends = .bench_backends())
  e <- causal_kg_edges(kg)
  expect_identical(e$cause, "slope")
  expect_match(e$source, "vote\\(weighted,n=1\\)")
  kg_m <- causal_llm_ingest_abstract_voted(causal_kg_new(), abstract = "foo",
            source = "S", backends = .bench_backends(), voting = "majority")
  expect_identical(causal_kg_edges(kg_m)$cause, "ndvi")
})

test_that("uncalibrated models fall back to majority, with a message", {
  testthat::local_mocked_bindings(
    causal_llm_extract = .mock_extract_factory(.three_way_answers))
  expect_message(
    kg <- causal_llm_ingest_abstract_voted(causal_kg_new(), abstract = "foo",
            source = "S", backends = .make_backends()),
    "voting by majority instead")
  expect_match(causal_kg_edges(kg)$source, "vote\\(majority,n=3\\)")
})

test_that("the shipped vote benchmark supports the default it justifies", {
  b <- readRDS(system.file("extdata", "llm_vote_benchmark.rds",
                           package = "edaphos"))
  d <- b$paired_f1
  expect_true(b$adopted)
  expect_gt(d$lo[d$comparison == "weighted_precision - majority"], 0)
  expect_equal(round(b$table$f1[b$table$rule == "weighted_precision"], 3),
               0.394)
  expect_equal(round(b$table$f1[b$table$rule == "majority"], 3), 0.174)
})
