# =============================================================================
# Regression tests for Pillar 8 defects found in review (2026-12):
#   * the FNO spectral multiplier padded the modes above n_modes with ONES
#     (both backends), so the spectrum was never truncated; the torch pad was
#     also allocated on the CPU whatever the device;
#   * no_fno_fit() checked the covariate cube only on the R path, after the
#     torch dispatch;
#   * predict() on an FNO fit recycled a cube of the wrong shape.
# =============================================================================

.fno_data <- function(n_obs = 12L, n_depths = 8L, C = 2L, seed = 1L) {
  set.seed(seed)
  depths <- seq(5, 120, length.out = n_depths)
  cube <- array(stats::rnorm(n_obs * n_depths * C), c(n_obs, n_depths, C))
  targets <- matrix(stats::rnorm(n_obs * n_depths), n_obs, n_depths)
  list(depths = depths, cube = cube, targets = targets)
}

test_that("R FNO truncates the spectrum above n_modes", {
  d <- .fno_data()
  fit <- suppressMessages(
    no_fno_fit(d$depths, d$targets, d$cube, n_modes = 1L, width = 4L,
               n_blocks = 1L, epochs = 1L, seed = 1L, backend = "r"))
  # Silence every path except the spectral one, and give the single kept
  # mode (the mean) a zero multiplier. A truncated operator then maps every
  # input to the same constant; with the old pass-through of the higher
  # modes the output still varied with the input.
  fit$R_list[[1L]][] <- 0
  fit$W_list[[1L]][] <- 0
  fit$b_list[[1L]][] <- 0
  pr <- predict(fit, d$cube)
  expect_lt(diff(range(pr[, 1L])), 1e-10)
})

test_that("the R spectral multiplier keeps the inverse transform real", {
  set.seed(2)
  v <- array(stats::rnorm(3 * 8 * 2), c(3L, 8L, 2L))
  spec <- array(0 + 0i, dim(v))
  for (c in 1:2) spec[, , c] <- t(apply(v[, , c, drop = FALSE], 1L, stats::fft))
  R <- matrix(stats::rnorm(3 * 2), 3L, 2L)
  out <- .no_fno_spectral(spec, R, n_modes = 3L)
  back <- apply(out, c(1L, 3L), function(z) stats::fft(z, inverse = TRUE))
  expect_lt(max(abs(Im(back))), 1e-10)
  # Frequencies 3 and 4 (columns 4, 5 and the mirror 6) are zeroed.
  expect_true(all(out[, 4:6, ] == 0))
})

test_that("torch FNO truncates the spectrum above n_modes", {
  .skip_if_no_torch()
  mod <- .torch_fno_module(C_in = 1L, n_depths = 8L, n_modes = 1L,
                           width = 2L, n_blocks = 1L)
  torch::with_no_grad({
    mod$R$zero_()
    mod$Wblk[[1L]]$weight$zero_()
    mod$Wblk[[1L]]$bias$zero_()
  })
  set.seed(3)
  x <- torch::torch_tensor(array(stats::rnorm(4 * 8), c(4L, 8L, 1L)),
                           dtype = torch::torch_float())
  y <- as.array(mod(x)$detach())
  expect_lt(diff(range(y)), 1e-6)
})

test_that("torch FNO pads the multiplier on the input's device", {
  .skip_if_no_torch()
  # Opt-in: the GPU devices are shared with long-running jobs.
  skip_if(Sys.getenv("EDAPHOS_TEST_GPU") != "true")
  dev <- if (torch::backends_mps_is_available()) "mps" else
    if (torch::cuda_is_available()) "cuda" else skip("no GPU device")
  d <- .fno_data()
  fit <- no_fno_fit(d$depths, d$targets, d$cube, n_modes = 2L, width = 4L,
                    n_blocks = 1L, epochs = 2L, seed = 1L,
                    backend = "torch", device = dev)
  expect_identical(fit$device, dev)
})

test_that("no_fno_fit() checks the covariate cube before the torch dispatch", {
  .skip_if_no_torch()
  d <- .fno_data()
  expect_error(
    no_fno_fit(d$depths, d$targets, d$cube[1:10, , , drop = FALSE],
               n_modes = 2L, width = 4L, n_blocks = 1L, epochs = 1L,
               backend = "torch", device = "cpu"),
    "nrow\\(targets\\)")
})

test_that("predict() on an FNO fit rejects a cube of the wrong shape", {
  d <- .fno_data()
  fit <- suppressMessages(
    no_fno_fit(d$depths, d$targets, d$cube, n_modes = 2L, width = 4L,
               n_blocks = 1L, epochs = 1L, seed = 1L, backend = "r"))
  expect_error(predict(fit, d$cube[, 1:6, , drop = FALSE]), "training depth")
  expect_error(predict(fit, d$cube[, , 1L, drop = FALSE]), "training depth")
  expect_identical(dim(predict(fit, d$cube)), c(12L, 8L))
})
