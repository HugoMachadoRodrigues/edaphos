# v1.6.0-d -- Pillar 3 adapters to edaphos_posterior.


.mini_cube_tensors <- function() {
  # Tiny synthetic 4D cube identical in shape to the v1.5.0 real-data
  # runner but small enough to train a 3-member ensemble in a couple
  # seconds.
  set.seed(1L)
  T_total <- 12L; H <- 4L; W <- 4L
  seq_arr <- array(stats::rnorm(1 * T_total * 2 * H * W),
                    dim = c(1L, T_total, 2L, H, W))
  tgt_arr <- array(stats::rnorm(1 * T_total * H * W),
                    dim = c(1L, T_total, H, W))
  T_past <- 8L
  list(
    past_seq    = seq_arr[, 1L:T_past, , , , drop = FALSE],
    past_target = tgt_arr[, 1L:T_past, , , drop = FALSE],
    future_seq  = seq_arr[, (T_past + 1L):T_total, , , , drop = FALSE],
    T_past  = T_past,
    T_total = T_total,
    H = H, W = W
  )
}

test_that("temporal_convlstm_ensemble_fit() trains K members and caches their losses", {
  skip_if_no_torch()
  d <- .mini_cube_tensors()
  ens <- temporal_convlstm_ensemble_fit(
    sequence = d$past_seq, target = d$past_target,
    hidden_dims = 4L, kernel_size = 3L,
    return_sequence = TRUE,
    epochs = 10L, lr = 0.02,
    K_ens = 3L, base_seed = 201L, verbose = FALSE
  )
  expect_s3_class(ens, "edaphos_temporal_convlstm_ensemble")
  expect_identical(ens$K_ens, 3L)
  expect_length(ens$final_losses, 3L)
  expect_length(ens$loss_histories, 3L)
  # print()
  expect_output(print(ens), "edaphos_temporal_convlstm_ensemble")
})

test_that("temporal_convlstm_ensemble_rollout() returns (K, T_future, H, W)", {
  skip_if_no_torch()
  d <- .mini_cube_tensors()
  ens <- temporal_convlstm_ensemble_fit(
    sequence = d$past_seq, target = d$past_target,
    hidden_dims = 4L, kernel_size = 3L,
    return_sequence = TRUE,
    epochs = 10L, lr = 0.02,
    K_ens = 3L, base_seed = 201L, verbose = FALSE
  )
  rolls <- temporal_convlstm_ensemble_rollout(
    ens, past_sequence = d$past_seq, future_drivers = d$future_seq
  )
  expect_identical(dim(rolls), c(3L, d$T_total - d$T_past, d$H, d$W))
})

test_that("as_edaphos_posterior.edaphos_temporal_convlstm_ensemble wraps the rollout", {
  skip_if_no_torch()
  d <- .mini_cube_tensors()
  ens <- temporal_convlstm_ensemble_fit(
    sequence = d$past_seq, target = d$past_target,
    hidden_dims = 4L, kernel_size = 3L,
    return_sequence = TRUE,
    epochs = 10L, lr = 0.02,
    K_ens = 3L, base_seed = 201L, verbose = FALSE
  )
  post <- as_edaphos_posterior(
    ens,
    past_sequence  = d$past_seq,
    future_drivers = d$future_seq,
    units = "NDVI z-units"
  )
  expect_s3_class(post, "edaphos_posterior")
  expect_identical(post$method, "ensemble")
  expect_identical(post$query_type, "map")
  expect_identical(dim(post$samples), c(3L, d$H, d$W))
})

test_that(
    paste0("as_edaphos_posterior on a temporal_kalman_update result wraps the",
           " analysis ensemble"), {
  set.seed(1L)
  fc <- array(stats::rnorm(30 * 6 * 6), dim = c(30, 6, 6))
  out <- temporal_kalman_update(
    forecast_ensemble   = fc,
    obs_value           = c(0.3, -0.2, 0.5),
    obs_row             = c(2L, 4L, 5L),
    obs_col             = c(3L, 5L, 2L),
    obs_sd              = 0.1,
    localization_radius = 2,
    seed                = 1L
  )
  expect_s3_class(out, "edaphos_temporal_kalman")
  post <- as_edaphos_posterior(out, units = "NDVI z-units")
  expect_s3_class(post, "edaphos_posterior")
  expect_identical(dim(post$samples), c(30L, 6L, 6L))
  expect_identical(post$query_type, "map")
  expect_identical(post$metadata$n_obs, 3L)
})

test_that("4-D temporal_kalman_update wraps to map of the chosen slice", {
  set.seed(1L)
  fc <- array(stats::rnorm(20 * 5 * 5 * 3), dim = c(20, 5, 5, 3))
  out <- temporal_kalman_update(
    forecast_ensemble = fc,
    obs_value         = 1.0,
    obs_row = 3L, obs_col = 3L, obs_sd = 0.1,
    time_step = 2L,
    seed = 1L
  )
  post <- as_edaphos_posterior(out, time_step = 2L)
  expect_identical(dim(post$samples), c(20L, 5L, 5L))
})

test_that(
    paste0("temporal_convlstm_mcdropout_predict() returns a draws array",
           " (dropout off -> constant draws)"), {
  skip_if_no_torch()
  d <- .mini_cube_tensors()
  fit <- temporal_convlstm_fit(
    sequence = d$past_seq, target = d$past_target,
    hidden_dims = 4L, kernel_size = 3L,
    return_sequence = TRUE,
    epochs = 10L, lr = 0.02, seed = 501L, verbose = FALSE
  )
  draws <- temporal_convlstm_mcdropout_predict(
    fit, sequence = d$past_seq, n_draws = 4L, seed = 1L,
    return_sequence = TRUE
  )
  # shape: (n_draws, batch, T, H, W)
  expect_length(dim(draws), 5L)
  expect_identical(dim(draws)[1L], 4L)
  expect_identical(dim(draws)[2L], 1L)     # batch
  expect_identical(dim(draws)[3L], d$T_past)
  expect_identical(dim(draws)[4L], d$H)
  expect_identical(dim(draws)[5L], d$W)
  # Without dropout_p > 0 all draws are identical.
  d1 <- draws[1L, , , , ]
  d2 <- draws[2L, , , , ]
  expect_lt(max(abs(d1 - d2)), 1e-6)
})

test_that(
    paste0("print.edaphos_temporal_convlstm_ensemble does not round small",
           " losses to zero"), {
  x <- structure(list(K_ens = 3L, final_losses = c(1.2e-5, 3.4e-5, 5.6e-5),
                      config = list(hidden_dims = c(8L, 4L))),
                 class = "edaphos_temporal_convlstm_ensemble")
  out <- paste(utils::capture.output(print(x)), collapse = "\n")
  expect_false(grepl("0.0000", out, fixed = TRUE))
  expect_match(out, "min=1.2e-05  median=3.4e-05  max=5.6e-05", fixed = TRUE)
})
