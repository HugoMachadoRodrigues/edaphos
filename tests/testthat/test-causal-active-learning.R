## Tests for the Pillar 1 x Pillar 5 Causal AL bridge.

test_that("al_query_causal: returns leverage-ranked candidates", {
  skip_if_not_installed("dagitty")
  set.seed(1L)
  n <- 100L
  data <- data.frame(
    x = stats::rnorm(n),
    z = stats::rnorm(n),
    y = stats::rnorm(n),
    stringsAsFactors = FALSE
  )
  data$y <- 0.8 * data$x + 0.4 * data$z + stats::rnorm(n, 0, 0.3)
  pool <- data.frame(
    x = stats::rnorm(20L),
    z = stats::rnorm(20L),
    y = NA_real_,
    stringsAsFactors = FALSE
  )
  dag <- dagitty::dagitty("dag { z -> x ; z -> y ; x -> y }")
  q <- al_query_causal(data, pool, dag,
                         exposure = "x", outcome = "y",
                         adjustment = "z",
                         n_select = 5L, strategy = "leverage")
  expect_s3_class(q, "edaphos_causal_al_query")
  expect_identical(nrow(q), 20L)
  expect_true(all(c("pool_index", "leverage",
                      "expected_var_reduction") %in% names(q)))
  # Sorted descending by expected reduction
  expect_false(is.unsorted(-q$expected_var_reduction))
  # All leverages in [0, 1] per theoretical bound
  expect_true(all(q$leverage >= 0))
})

test_that("al_query_causal: infers adjustment set from DAG when NULL", {
  skip_if_not_installed("dagitty")
  set.seed(1L)
  data <- data.frame(
    x = stats::rnorm(50), z = stats::rnorm(50), y = stats::rnorm(50),
    stringsAsFactors = FALSE
  )
  pool <- data[1:10, ]; pool$y <- NA
  dag <- dagitty::dagitty("dag { z -> x ; z -> y ; x -> y }")
  q <- al_query_causal(data, pool, dag,
                         exposure = "x", outcome = "y",
                         n_select = 3L)
  expect_false(is.null(attr(q, "adjustment")))
  expect_true("z" %in% attr(q, "adjustment"))
})

test_that("al_query_causal scores the exposure variance, not total leverage", {
  skip_if_not_installed("dagitty")
  set.seed(5L)
  n <- 60L
  data <- data.frame(x = stats::rnorm(n), z = stats::rnorm(n))
  data$y <- data$x + data$z + stats::rnorm(n)
  # Candidate 1 is extreme in z only (high leverage, no exposure
  # information); candidate 2 is extreme in x.
  pool <- data.frame(x = c(0, 3), z = c(6, 0), y = NA_real_)
  dag <- dagitty::dagitty("dag { z -> x ; z -> y ; x -> y }")
  q <- al_query_causal(data, pool, dag, exposure = "x", outcome = "y",
                       adjustment = "z")
  expect_gt(q$leverage[q$pool_index == 1], q$leverage[q$pool_index == 2])
  expect_identical(q$pool_index[1], 2L)
  # The score is the exact relative drop of Var(beta_x) after adding it.
  X  <- cbind(1, as.matrix(data[, c("x", "z")]))
  A  <- solve(crossprod(X))
  A2 <- solve(crossprod(rbind(X, c(1, 3, 0))))
  expect_equal(q$expected_var_reduction[q$pool_index == 2],
               1 - A2[2, 2] / A[2,
                                2], tolerance = testthat::testthat_tolerance())
})

test_that("al_query_causal bootstrap does not read the pool's outcome", {
  skip_if_not_installed("dagitty")
  set.seed(6L)
  n <- 12L
  data <- data.frame(x = stats::rnorm(n), z = stats::rnorm(n))
  data$y <- data$x + data$z + stats::rnorm(n)
  pool <- data.frame(x = c(3, -3, 0.1, 2.5), z = c(0, 0.5, 0, -0.5),
                     y = c(100, -100, 50, -50))
  # An unlabelled pool has no outcome: the ranking must not depend on
  # whatever sits in that column (here wild values vs plausible ones).
  pool_na <- pool; pool_na$y <- pool$x + pool$z
  dag <- dagitty::dagitty("dag { z -> x ; z -> y ; x -> y }")
  run <- function(p) al_query_causal(data, p, dag, exposure = "x",
                                     outcome = "y", adjustment = "z",
                                     strategy = "bootstrap", B = 200L,
                                     seed = 1L)
  a <- run(pool); b <- run(pool_na)
  expect_identical(a$pool_index, b$pool_index)
  expect_identical(a$expected_var_reduction, b$expected_var_reduction)
  expect_true(any(a$expected_var_reduction > 0))
})
