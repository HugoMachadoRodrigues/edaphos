# options(edaphos.torch = FALSE) must keep every "auto" backend off libtorch
# and make explicit torch requests refuse. The package's tests rely on it on
# CRAN, where the Windows check machine has libtorch installed and the
# 2.0.0 submission's tests hung there for eight hours.

test_that("edaphos.torch = FALSE resolves auto to the R path", {
  withr::local_options(edaphos.torch = FALSE)
  expect_false(edaphos:::.torch_usable())
  expect_identical(edaphos:::.resolve_backend("auto", fn = "t"), "r")
  expect_error(edaphos:::.resolve_backend("torch", fn = "t"),
               "needs the 'torch' package")
  expect_error(edaphos:::.require_torch("x"), "needs the `torch` package")
})

test_that("the tests themselves run with torch off on CRAN", {
  skip_if(identical(Sys.getenv("NOT_CRAN"), "true"),
          "the option is set only when NOT_CRAN is unset")
  expect_false(getOption("edaphos.torch", TRUE))
})

test_that("no_deeponet_fit() honours the option under backend = 'auto'", {
  withr::local_options(edaphos.torch = FALSE)
  z <- c(5, 15, 30)
  y <- matrix(c(10, 8, 6, 12, 9, 7, 11, 8, 5, 9, 7, 6), 4, byrow = TRUE)
  x <- matrix(c(0.1, 0.2, 0.3, 0.4, 1, 0, 1, 0), 4)
  fit <- suppressMessages(no_deeponet_fit(z, y, x, branch_hidden = 4L,
    trunk_hidden = 4L, output_dim = 2L, epochs = 2L, seed = 1L))
  expect_identical(fit$backend, "r")
})
