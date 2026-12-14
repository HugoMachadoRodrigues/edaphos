# Corpus clients never actually hit the network in tests — every live
# call is intercepted with `httr2::with_mocked_responses()`.

test_that("OpenAlex abstract reconstruction inverts the index correctly", {
  inv <- list("Higher" = list(0L),
              "rainfall" = list(1L),
              "increases" = list(2L),
              "SOC." = list(3L))
  txt <- .openalex_abstract_from_inverted_index(inv)
  expect_identical(txt, "Higher rainfall increases SOC.")
})

test_that("OpenAlex abstract reconstruction handles gaps safely", {
  inv <- list("A" = list(0L), "B" = list(2L), "C" = list(4L))
  txt <- .openalex_abstract_from_inverted_index(inv)
  # missing positions dropped, words kept in order
  expect_identical(txt, "A B C")
})

test_that("causal_corpus_openalex mocks end-to-end into a tidy frame", {
  skip_if_not_installed("httr2")
  mock_body <- list(
    results = list(
      list(
        id    = "https://openalex.org/W1",
        title = "Cerrado SOC and rainfall",
        doi   = "https://doi.org/10.1000/x.y",
        publication_year = 2023L,
        abstract_inverted_index = list(
          "Higher" = list(0L), "rainfall" = list(1L),
          "drives" = list(2L), "SOC." = list(3L)
        )
      ),
      list(
        id    = "https://openalex.org/W2",
        title = "No-abstract paper",
        doi   = "https://doi.org/10.1000/none",
        publication_year = 2024L,
        abstract_inverted_index = NULL
      )
    )
  )
  mock_resp <- httr2::response_json(body = mock_body)
  out <- httr2::with_mocked_responses(
    mock = function(req) mock_resp,
    causal_corpus_openalex("cerrado soc", max_results = 5L)
  )
  expect_s3_class(out, "data.frame")
  # Empty abstracts are filtered out.
  expect_identical(nrow(out), 1L)
  expect_identical(out$title, "Cerrado SOC and rainfall")
  expect_identical(out$year, 2023L)
  expect_identical(out$abstract, "Higher rainfall drives SOC.")
  expect_true(grepl("10.1000", out$doi))
})

test_that("causal_corpus_scielo mocks end-to-end into a tidy frame", {
  skip_if_not_installed("httr2")
  mock_body <- list(
    message = list(
      items = list(
        list(
          DOI      = "10.1590/cerrado1",
          title    = list("Cerrado pedogenesis"),
          abstract = paste0("<jats:p>Precipitation drives soil organic ",
                            "carbon &amp; clay.</jats:p>"),
          issued   = list(`date-parts` = list(list(2022L, 5L))),
          URL      = "https://doi.org/10.1590/cerrado1"
        )
      )
    )
  )
  seen <- NULL
  here <- environment()  # the mock below updates this test's variables
  out <- httr2::with_mocked_responses(
    mock = function(req) { here$seen <- req$url; httr2::response_json(body = mock_body) },
    causal_corpus_scielo("cerrado pedogenesis", max_results = 5L)
  )
  expect_identical(nrow(out), 1L)
  expect_identical(out$year, 2022L)
  expect_identical(out$doi, "10.1590/cerrado1")
  expect_identical(out$abstract,
               "Precipitation drives soil organic carbon & clay.")
  # The query goes to Crossref's /works, restricted to SciELO's prefix,
  # not to ArticleMeta's lookup-only endpoint (which answers 404).
  expect_match(seen, "api.crossref.org/works", fixed = TRUE)
  expect_match(utils::URLdecode(seen), "prefix:10.1590", fixed = TRUE)
})

test_that("causal_corpus_openalex warns instead of failing silently", {
  skip_if_not_installed("httr2")
  expect_warning(
    out <- httr2::with_mocked_responses(
      mock = function(req) httr2::response(status_code = 503L),
      causal_corpus_openalex("cerrado soc", max_results = 5L)
    ),
    "network failure"
  )
  expect_identical(nrow(out), 0L)
})
