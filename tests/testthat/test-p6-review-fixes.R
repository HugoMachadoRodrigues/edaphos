## Regression tests for the Pillar 6 (quantum) review fixes.

test_that("quantum_scale keeps a one-row input as a 1-row matrix", {
  X <- matrix(c(0.2, 0.5, 0.9), nrow = 1L,
              dimnames = list(NULL, c("a", "b", "c")))
  out <- quantum_scale(X)
  expect_true(is.matrix(out))
  expect_identical(dim(out), c(1L, 3L))
  expect_identical(colnames(out), c("a", "b", "c"))
})

test_that(
    "qf_krr predict maps unnamed newdata through the training column order", {
  set.seed(1)
  n <- 30L
  emb <- matrix(rnorm(n * 6L), n, 6L)
  emb[, 2] <- 1                      # constant column, dropped at fit time
  colnames(emb) <- paste0("feat", 1:6)
  y <- emb[, 1] - emb[, 3] + rnorm(n, sd = 0.1)
  fit <- qf_krr_fit(emb, y, n_pcs = 2L, reps = 1L)
  expect_identical(fit$reduction$all_columns, colnames(emb))
  named   <- predict(fit, emb[1:5, ])
  unnamed <- predict(fit, unname(emb[1:5, ]))
  expect_identical(unnamed, named)
})

test_that("qf_krr_benchmark says when an arm is dropped", {
  set.seed(2)
  n <- 30L
  emb <- matrix(rnorm(n * 6L), n, 6L); colnames(emb) <- paste0("e", 1:6)
  cov <- matrix(rnorm(n * 2L), n, 2L); colnames(cov) <- c("c1", "c2")
  y <- emb[, 1] + rnorm(n, sd = 0.1)
  expect_warning(qf_krr_benchmark(emb, cov, y, train_ix = 1:20,
                                  test_ix = 21:30, n_pcs = 3L, reps = 1L),
                 "fewer than n_pcs")
})

test_that("an incomplete active space is refused before Python is touched", {
  expect_error(quantum_hamiltonian_from_pyscf("H 0 0 0; H 0 0 0.735",
                                              num_active_electrons = 2L),
               "both")
  expect_error(quantum_hamiltonian_from_pyscf("H 0 0 0; H 0 0 0.735",
                                              num_active_orbitals = 2L),
               "both")
})
