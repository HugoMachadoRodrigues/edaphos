skip_if_no_igraph <- function() skip_if_not_installed("igraph")

test_that("causal_ontology_cerrado() returns a typed frame", {
  v <- causal_ontology_cerrado()
  expect_s3_class(v, "data.frame")
  expect_true(all(c("term", "category") %in% names(v)))
  expect_true("soc" %in% v$term)
  expect_true("slope" %in% v$term)
})

test_that("exact matcher recognises already-canonical labels", {
  skip_if_no_igraph()
  kg <- causal_kg_new()
  kg <- causal_kg_add_edge(kg, "slope", "soc", confidence = 0.9)
  m <- causal_kg_alignment(kg)
  expect_true(all(m$method[m$original %in% c("slope", "soc")] == "exact"))
  expect_identical(m$canonical[m$original == "slope"], "slope")
  expect_identical(m$canonical[m$original == "soc"],   "soc")
})

test_that("substring matcher collapses near-canonical labels", {
  skip_if_no_igraph()
  kg <- causal_kg_new()
  kg <- causal_kg_add_edge(kg, "topsoil_nitrogen", "productivity",
                           confidence = 0.9)
  kg <- causal_kg_add_edge(kg, "native_vegetation", "ndvi",
                           confidence = 0.9)
  m <- causal_kg_alignment(kg)
  expect_identical(m$canonical[m$original == "topsoil_nitrogen"], "nitrogen")
  expect_identical(m$method[m$original == "topsoil_nitrogen"], "substring")
  expect_identical(m$canonical[m$original == "native_vegetation"], "vegetation")
})

test_that("fuzzy matcher picks the Levenshtein-nearest term", {
  skip_if_no_igraph()
  kg <- causal_kg_new()
  kg <- causal_kg_add_edge(kg, "precipetation", "soc", confidence = 0.9)
  m <- causal_kg_alignment(kg, method = c("exact", "fuzzy"),
                            max_distance = 3L)
  expect_identical(m$canonical[m$original == "precipetation"], "precipitation")
  expect_identical(m$method[m$original == "precipetation"], "fuzzy")
})

test_that("causal_kg_rename collapses synonymous nodes and merges edges", {
  skip_if_no_igraph()
  kg <- causal_kg_new()
  kg <- causal_kg_add_edge(kg, "native_vegetation", "nitrogen",
                           confidence = 0.9)
  kg <- causal_kg_add_edge(kg, "vegetation", "nitrogen",
                           confidence = 0.7)  # duplicate once renamed
  m  <- causal_kg_alignment(kg)
  kg2 <- causal_kg_rename(kg, m)
  edges <- causal_kg_edges(kg2)
  # After rename both incoming edges collapse to vegetation -> nitrogen
  expect_identical(nrow(edges), 1L)
  expect_identical(edges$cause,  "vegetation")
  expect_identical(edges$effect, "nitrogen")
  expect_equal(edges$confidence, 0.9)
})

test_that("AGROVOC align does not cache a failed request and folds case first",
          {
  cache <- tempfile(fileext = ".rds")
  on.exit(unlink(cache), add = TRUE)
  calls <- 0L
  here <- environment()  # the mock below updates this test's variables
  testthat::local_mocked_bindings(
    causal_ontology_agrovoc = function(query, ...) {
      here$calls <- calls + 1L
      if (query == "gibbsite") stop("endpoint down")
      data.frame(uri = "http://x/1", term = "kaolinite", label = "kaolinite",
                 stringsAsFactors = FALSE)
    }
  )
  out <- causal_ontology_agrovoc_align(c("Gibbsite", "gibbsite ", "kaolinite"),
                                       cache_path = cache)
  expect_identical(nrow(out), 2L)
  expect_identical(calls, 2L)
  cached <- readRDS(cache)
  expect_setequal(names(cached), "kaolinite")
})

test_that("AGROVOC batch align does not persist unresolved terms", {
  skip_if_not_installed("httr2")
  cache <- tempfile(fileext = ".rds")
  on.exit(unlink(cache), add = TRUE)
  out <- httr2::with_mocked_responses(
    mock = function(req) httr2::response(status_code = 503L),
    causal_ontology_agrovoc_align_batch(c("Gibbsite", "gibbsite"),
                                        cache_path = cache, max_active = 1L,
                                        max_retries = 0L)
  )
  expect_identical(nrow(out), 1L)
  expect_true(is.na(out$uri))
  expect_length(readRDS(cache), 0L)
})
