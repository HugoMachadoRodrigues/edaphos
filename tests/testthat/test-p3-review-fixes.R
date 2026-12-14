## Regression tests for the Pillar 3 (temporal) review fixes.

test_that("temporal_synth_soc_cube works with a single time step", {
  cube <- temporal_synth_soc_cube(H = 4L, W = 4L, T_total = 1L)
  expect_true(is.list(cube) || is.array(cube))
  expect_error(temporal_synth_soc_cube(H = 4L, W = 4L, T_total = 0L))
})

test_that("ConvLSTM kernels must be a single odd positive integer", {
  expect_error(.temporal_check_kernel(4L), "odd")
  expect_error(.temporal_check_kernel(c(3L, 3L)))
  expect_silent(.temporal_check_kernel(3L))
})

test_that("EnKF reads a labelled (member, time, row, col) ensemble correctly", {
  set.seed(1)
  K <- 6L; Tt <- 3L; H <- 4L; W <- 5L
  ens <- array(rnorm(K * Tt * H * W, 10), c(K, Tt, H, W))
  attr(ens, "axes") <- c("member", "time", "row", "col")
  a <- temporal_kalman_update(ens, obs_value = 12, obs_row = 2L,
                              obs_col = 4L, obs_sd = 0.1,
                              time_step = 2L, seed = 3L)
  # Same update on the array permuted by hand to (N_ens, H, W, T).
  plain <- aperm(ens, c(1L, 3L, 4L, 2L))
  attr(plain, "axes") <- NULL
  b <- temporal_kalman_update(plain, obs_value = 12, obs_row = 2L,
                              obs_col = 4L, obs_sd = 0.1,
                              time_step = 2L, seed = 3L)
  expect_identical(a$analysis_mean, b$analysis_mean)
  expect_identical(dim(a$analysis_ensemble), dim(ens))
  expect_equal(unclass(aperm(a$analysis_ensemble, c(1L, 3L, 4L, 2L))),
               unclass(b$analysis_ensemble), ignore_attr = TRUE)
  expect_identical(dim(a$analysis_mean), c(H, W))
})

test_that(
    paste0("rollout keeps the time axis for one future step and the ensemble",
           " rejects batch > 1"), {
  .skip_if_no_torch()   # skips on CRAN; see helper-torch.R
  set.seed(1)
  seq_arr <- array(rnorm(2 * 3 * 2 * 4 * 4), c(2, 3, 2, 4, 4))
  tgt     <- array(rnorm(2 * 3 * 4 * 4), c(2, 3, 4, 4))
  ens <- temporal_convlstm_ensemble_fit(seq_arr, tgt, hidden_dims = 2L,
                                        return_sequence = TRUE,
                                        epochs = 2L, K_ens = 2L)
  fut <- array(rnorm(2 * 1 * 2 * 4 * 4), c(2, 1, 2, 4, 4))
  r <- temporal_convlstm_rollout(ens$members[[1L]], seq_arr, fut)
  expect_length(dim(r), 4L)
  expect_identical(dim(r)[1:2], c(2L, 1L))
  expect_error(temporal_convlstm_ensemble_rollout(ens, seq_arr, fut),
               "one scene")
  r1 <- temporal_convlstm_ensemble_rollout(
    ens, seq_arr[1, , , , , drop = FALSE], fut[1, , , , , drop = FALSE])
  expect_identical(attr(r1, "axes"), c("member", "time", "row", "col"))
  expect_identical(dim(r1)[1:2], c(2L, 1L))
})
