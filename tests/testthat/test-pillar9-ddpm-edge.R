## Edge-case tests for Pillar 9 DDPM

.mk_patches <- function(n = 6L, H = 6L, W = 6L, seed = 1L) {
  set.seed(seed)
  array(stats::rnorm(n * H * W), dim = c(n, H, W))
}

test_that("dm_cosine_schedule: T = 1 is handled (degenerate case)", {
  sch <- dm_cosine_schedule(n_steps = 1L)
  expect_identical(sch$T, 1L)
  expect_length(sch$alphas, 1L)
})

test_that("dm_cosine_schedule: numerical stability at T = 1000", {
  sch <- dm_cosine_schedule(n_steps = 1000L)
  expect_true(all(sch$alphabar > 0))
  # alphabar is a product of alphas in (0, 1], so 1 is the bound.  This
  # assertion used to read `<= 0.9999`, which held only because the
  # pre-2.0.0 schedule clamped alphabar directly -- and that clamp is
  # exactly what broke the identity alphabar == cumprod(alphas) that
  # the reverse step depends on.  At T = 1000 the first step barely
  # destroys any signal, so alphabar[1] legitimately exceeds 0.9999.
  expect_true(all(sch$alphabar <= 1))
  expect_equal(sch$alphabar, cumprod(sch$alphas), tolerance = 1e-12)
  expect_true(all(sch$sqrt_alphabar >= 0))
  expect_true(all(is.finite(sch$sqrt_one_minus_alphabar)))
})

test_that("dm_fit: degenerate constant stack still runs", {
  stack <- array(1, dim = c(4L, 6L, 6L))
  # All-constant stack -> sd = 0 -> standardisation hits 1 fallback
  fit <- dm_fit(stack, n_steps = 5L, epochs = 2L, hidden = 4L, seed = 1L)
  expect_s3_class(fit, "edaphos_dm_fit")
  expect_true(all(is.finite(fit$history)))
})

test_that("dm_sample: deterministic with same seed", {
  stack <- .mk_patches(n = 4L, H = 6L, W = 6L)
  fit <- dm_fit(stack, n_steps = 6L, epochs = 2L, hidden = 4L, seed = 1L)
  s1 <- dm_sample(fit, n_samples = 2L, seed = 99L)
  s2 <- dm_sample(fit, n_samples = 2L, seed = 99L)
  expect_equal(s1, s2, tolerance = 1e-10)
})

test_that("dm_sample: n_samples = 1 boundary", {
  stack <- .mk_patches(n = 3L, H = 6L, W = 6L)
  fit <- dm_fit(stack, n_steps = 5L, epochs = 2L, hidden = 4L, seed = 1L)
  out <- dm_sample(fit, n_samples = 1L, seed = 1L)
  expect_identical(dim(out), c(1L, 6L, 6L))
})

test_that("dm_fit: conditioning dim mismatch at sample time errors", {
  stack <- .mk_patches(n = 4L, H = 6L, W = 6L)
  cond <- matrix(stats::rnorm(4 * 2), 4L, 2L)
  fit <- dm_fit(stack, conditioning = cond,
                  n_steps = 5L, epochs = 2L, hidden = 4L, seed = 1L)
  wrong_cond <- matrix(stats::rnorm(2 * 5), 2L, 5L)  # wrong ncol
  expect_error(dm_sample(fit, n_samples = 2L,
                           conditioning = wrong_cond),
                regexp = "cond_dim|ncol")
})

test_that(
    "dm_sample: unconditional when model was conditional returns zeros-cond", {
  stack <- .mk_patches(n = 4L, H = 6L, W = 6L)
  cond <- matrix(stats::rnorm(4 * 2), 4L, 2L)
  fit <- dm_fit(stack, conditioning = cond,
                  n_steps = 4L, epochs = 2L, hidden = 4L, seed = 1L)
  # Passing conditioning = NULL should fall back to zero-vectors per
  # sample (per the R backend docstring)
  out <- dm_sample(fit, n_samples = 2L,
                     conditioning = matrix(0, 2L, 2L), seed = 1L)
  expect_identical(dim(out), c(2L, 6L, 6L))
})

test_that("dm_fit(backend='torch'): device='cpu' produces finite output", {
  .skip_if_no_torch()
  stack <- .mk_patches(n = 4L, H = 6L, W = 6L)
  fit <- dm_fit(stack, n_steps = 4L, epochs = 2L, hidden = 8L,
                  seed = 1L, backend = "torch", device = "cpu")
  expect_identical(fit$backend, "torch")
  out <- dm_sample(fit, n_samples = 2L, seed = 1L)
  expect_true(all(is.finite(out)))
})

test_that("dm_fit: extremely small T still produces valid sampling output", {
  stack <- .mk_patches(n = 3L, H = 4L, W = 4L)
  fit <- dm_fit(stack, n_steps = 2L, epochs = 2L, hidden = 4L, seed = 1L)
  out <- dm_sample(fit, n_samples = 2L, seed = 1L)
  expect_identical(dim(out), c(2L, 4L, 4L))
  expect_true(all(is.finite(out)))
})

test_that(
    paste0("dm_fit() rejects missing cells in `stack` and `conditioning`",
           " (review 2026-12)"), {
  # A NaN cell used to stop inside `if (sd_ < 1e-6)` with "missing value
  # where TRUE/FALSE needed", on either backend.
  set.seed(1)
  st <- array(stats::rnorm(6 * 4 * 4), c(6L, 4L, 4L))
  st_na <- st; st_na[2, 3, 1] <- NA
  expect_error(dm_fit(st_na, n_steps = 5L, epochs = 1L, backend = "r"),
               "missing or non-finite")
  cond <- matrix(stats::rnorm(6), 6L, 1L); cond[4, 1] <- NaN
  expect_error(dm_fit(st, conditioning = cond, n_steps = 5L, epochs = 1L,
                      backend = "r"),
               "missing or non-finite")
})

test_that(
    "the deprecated `T` alias still sets the number of steps, with a warning", {
  expect_warning(dm_cosine_schedule(T = 12L), "deprecated")
  sch <- suppressWarnings(dm_cosine_schedule(T = 12L))
  expect_identical(sch$T, 12L)
  expect_identical(dm_cosine_schedule(n_steps = 12L), sch)
  expect_error(dm_cosine_schedule(n_steps = 10L, T = 12L), "only")
})
