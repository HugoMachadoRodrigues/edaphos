## Tests for the gold-standard annotation toolkit.

test_that("llm_annotation_vocabulary: returns a non-trivial character vector", {
  v <- llm_annotation_vocabulary()
  expect_type(v, "character")
  expect_gt(length(v), 15L)
  # Key canonical terms must be present
  expect_true(all(c("soc", "precipitation", "clay", "slope", "vegetation")
                    %in% v))
})

test_that("llm_preannotate: simulator backend builds a valid JSONL", {
  skip_if_not_installed("jsonlite")
  corpus <- list(
    list(abstract_id = "T1", title = "Synthetic", year = 2026,
         abstract_text = paste("Rainfall drives soil organic carbon through",
                                "litter inputs in the Cerrado biome.")),
    list(abstract_id = "T2", title = "Synthetic 2", year = 2026,
         abstract_text = paste("Slope gradient correlates with erosion rates",
                                "and reduces topsoil."))
  )
  tmp <- tempfile(fileext = ".jsonl")
  on.exit(unlink(tmp), add = TRUE)

  drafts <- llm_preannotate(
    corpus       = corpus,
    backend      = "simulator",
    output_path  = tmp,
    verbose      = FALSE
  )
  expect_true(file.exists(tmp))
  expect_length(drafts, 2L)
  # Every record must carry claims with status="draft"
  for (d in drafts) {
    expect_s3_class(d$claims, "data.frame")
    if (nrow(d$claims) > 0L) {
      expect_true(all(d$claims$status == "draft"))
    }
  }
})

test_that("llm_annotation_validate: flags invalid polarity and confidence", {
  skip_if_not_installed("jsonlite")
  tmp <- tempfile(fileext = ".jsonl")
  on.exit(unlink(tmp), add = TRUE)
  # Write a single record with a claim that violates polarity + confidence
  bad <- list(
    abstract_id = "T", title = "x", abstract_text = "y",
    claims = data.frame(
      cause = "precipitation", effect = "soc",
      polarity = "?",           # invalid
      confidence = 1.5,         # out of [0,1]
      stringsAsFactors = FALSE
    )
  )
  con <- file(tmp, "w")
  writeLines(jsonlite::toJSON(bad, dataframe = "rows", auto_unbox = TRUE), con)
  close(con)
  v <- llm_annotation_validate(tmp, strict_vocab = FALSE)
  expect_false(v$ok)
  expect_gt(length(v$errors), 0L)
})

test_that("llm_annotation_export: drops rejected and draft claims, preserves legacy", {
  skip_if_not_installed("jsonlite")
  tmp_in  <- tempfile(fileext = ".jsonl")
  tmp_out <- tempfile(fileext = ".jsonl")
  on.exit(unlink(c(tmp_in, tmp_out)), add = TRUE)

  rec <- list(
    abstract_id = "T", title = "x", abstract_text = "y",
    claims = data.frame(
      cause      = c("precipitation", "slope", "temperature"),
      effect     = c("soc",           "erosion", "soc"),
      polarity   = c("+", "+", "-"),
      confidence = c(0.9, 0.8, 0.7),
      rationale  = c("r1", "r2", "r3"),
      status     = c("accepted", "rejected", "draft"),
      stringsAsFactors = FALSE
    )
  )
  con <- file(tmp_in, "w")
  writeLines(jsonlite::toJSON(rec, dataframe = "rows", auto_unbox = TRUE), con)
  close(con)
  out <- llm_annotation_export(tmp_in, tmp_out, include_rationale = TRUE)
  expect_length(out, 1L)
  # Only "accepted" claim survives
  expect_identical(nrow(out[[1]]$claims), 1L)
  expect_identical(out[[1]]$claims$cause[1], "precipitation")
  # Legacy v1 records without a `status` column should be preserved whole
  rec_legacy <- list(
    abstract_id = "T2", title = "z", abstract_text = "w",
    claims = data.frame(
      cause = c("clay", "sand"), effect = c("soc", "soc"),
      polarity = c("+", "-"), confidence = c(0.92, 0.82),
      stringsAsFactors = FALSE
    )
  )
  tmp_in2 <- tempfile(fileext = ".jsonl")
  on.exit(unlink(tmp_in2), add = TRUE)
  con <- file(tmp_in2, "w")
  writeLines(jsonlite::toJSON(rec_legacy, dataframe = "rows",
                              auto_unbox = TRUE), con)
  close(con)
  out2 <- llm_annotation_export(tmp_in2, tempfile(fileext = ".jsonl"))
  expect_identical(nrow(out2[[1]]$claims), 2L)
})

test_that("llm_annotation_to_zenodo: bundle contains expected files", {
  skip_if_not_installed("jsonlite")
  # Use the shipped v1 gold-standard for the round-trip test
  gs <- system.file("extdata", "cerrado_gold_standard_v1.jsonl",
                     package = "edaphos")
  skip_if(!nzchar(gs) || !file.exists(gs),
           "v1 gold-standard not available in installed package")
  out_dir <- tempfile()
  on.exit({
    unlink(out_dir, recursive = TRUE)
    unlink(paste0(out_dir, ".zip"))
  }, add = TRUE)

  res <- llm_annotation_to_zenodo(
    reviewed_path = gs, output_dir = out_dir,
    title = "test", zip = FALSE
  )
  files <- list.files(out_dir)
  expect_true(all(c("gold_standard.jsonl", "kg.ttl",
                      "metadata.json", "README.md") %in% files))
  # Turtle should start with RDF prefixes
  ttl <- readLines(file.path(out_dir, "kg.ttl"), n = 5L)
  expect_true(any(grepl("^@prefix", ttl)))
})

.one_record <- function(id = "CER_A", txt = "Rainfall raised SOC.")
  list(list(abstract_id = id, abstract_text = txt))

test_that("llm_preannotate does not cache a failed extraction", {
  cache <- withr::local_tempdir()
  testthat::local_mocked_bindings(
    causal_llm_extract = function(...) stop("server down")
  )
  suppressMessages(llm_preannotate(.one_record(), backend = "ollama",
                                   cache_dir = cache, verbose = FALSE,
                                   output_path = tempfile(fileext = ".jsonl")))
  expect_length(list.files(cache), 0L)
})

test_that("llm_preannotate cache keys on backend and model", {
  cache <- withr::local_tempdir()
  calls <- 0L
  here <- environment()  # the mock below updates this test's variables
  testthat::local_mocked_bindings(
    causal_llm_extract = function(...) {
      here$calls <- calls + 1L
      data.frame(cause = "precipitation", effect = "soc", polarity = "+",
                 evidence = "q", confidence = 0.9, stringsAsFactors = FALSE)
    }
  )
  run <- function(model) llm_preannotate(
    .one_record(), backend = "ollama", model = model, cache_dir = cache,
    verbose = FALSE, output_path = tempfile(fileext = ".jsonl"))
  run("model-a"); run("model-b"); run("model-a")
  expect_identical(calls, 2L)
  expect_length(list.files(cache), 2L)
})

test_that("the cache key does not collide on ids sharing a prefix", {
  h1 <- .record_hash(list(abstract_id = "CER_GOLD_001",
                                    abstract_text = "a"))
  h2 <- .record_hash(list(abstract_id = "CER_GOLD_002",
                                    abstract_text = "a"))
  expect_false(identical(h1, h2))
})

test_that("the simulator restores the caller's random-number stream", {
  set.seed(42); before <- runif(1)
  set.seed(42)
  invisible(llm_preannotate(.one_record(), backend = "simulator",
                            verbose = FALSE,
                            output_path = tempfile(fileext = ".jsonl")))
  expect_identical(runif(1), before)
  # ... and its own draws are unchanged by the caller's state.
  set.seed(1); a <- .llm_simulator_on_abstract(.one_record()[[1]])
  set.seed(2); b <- .llm_simulator_on_abstract(.one_record()[[1]])
  expect_identical(a, b)
})

test_that("llm_annotation_to_zenodo leaves unrelated files in output_dir alone",
          {
  gs <- system.file("extdata", "cerrado_gold_standard_v1.jsonl",
                    package = "edaphos")
  skip_if(!nzchar(gs))
  out <- withr::local_tempdir()
  keep <- file.path(out, "my_notes.txt")
  writeLines("do not delete", keep)
  suppressMessages(llm_annotation_to_zenodo(gs, out, version = "1.0.0",
                                            zip = FALSE))
  expect_true(file.exists(keep))
  expect_true(file.exists(file.path(out, "kg.ttl")))
})

test_that("the gold-standard Turtle escapes quotes, backslashes and newlines", {
  recs <- list(list(
    abstract_id = "CER 01", title = 'A "quoted" \\ title',
    claims = data.frame(cause = "precipitation", effect = "soc",
                        polarity = "+", confidence = 0.9,
                        rationale = 'line one\nsays "x" \\ y',
                        stringsAsFactors = FALSE)))
  f <- tempfile(fileext = ".ttl")
  .write_kg_ttl(recs, f, title = 'Deposit "v1"')
  ttl <- paste(readLines(f), collapse = "\n")
  expect_false(grepl('"A "quoted"', ttl, fixed = TRUE))
  expect_true(grepl('\\"quoted\\"', ttl, fixed = TRUE))
  expect_true(grepl("eda:abs_CER_01 a eda:Abstract", ttl, fixed = TRUE))
  expect_true(grepl('dct:title "Deposit \\"v1\\""', ttl, fixed = TRUE))
})

test_that("the generated README cites the supplied authors and title", {
  gs <- system.file("extdata", "cerrado_gold_standard_v1.jsonl",
                    package = "edaphos")
  skip_if(!nzchar(gs))
  out <- withr::local_tempdir()
  who <- data.frame(family_name = "Silva", given_name = "Ana",
                    orcid = NA, affiliation = NA, stringsAsFactors = FALSE)
  suppressMessages(llm_annotation_to_zenodo(gs, out, title = "My KG",
                                            authors = who, version = "1",
                                            zip = FALSE))
  rd <- readLines(file.path(out, "README.md"))
  expect_true(any(grepl("Silva, A.", rd, fixed = TRUE) &
                  grepl("*My KG*", rd, fixed = TRUE)))
})
