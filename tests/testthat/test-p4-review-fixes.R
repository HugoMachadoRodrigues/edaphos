## Regression tests for the Pillar 4 (foundation) review fixes.

.p4_skip_torch <- function() {
  .skip_if_no_torch()   # skips on CRAN; see helper-torch.R
}

.p4_bn_encoder <- function(C = 3L, D = 5L) {
  torch::nn_sequential(
    torch::nn_conv2d(C, D, 3L, padding = 1L),
    torch::nn_batch_norm2d(D),
    torch::nn_relu(),
    torch::nn_adaptive_avg_pool2d(c(1L, 1L)),
    torch::nn_flatten()
  )
}

test_that("fine-tuning leaves the caller's encoder untouched and infers feature_dim", {
  .p4_skip_torch()
  torch::torch_manual_seed(1)
  enc <- .p4_bn_encoder()
  w0 <- as.array(enc$parameters[[1L]])
  set.seed(1)
  x <- array(rnorm(40 * 3 * 6 * 6), c(40, 3, 6, 6))
  y <- factor(rep(c("a", "b"), 20))
  fit <- foundation_fit_classifier(enc, x, y, freeze_backbone = FALSE,
                                   epochs = 3L, device = "cpu", seed = 1L)
  # A bare nn_module has no feature_dim slot: it is inferred.
  expect_identical(fit$feature_dim, 5L)
  # The caller's weights did not move, and stay trainable.
  expect_identical(as.array(enc$parameters[[1L]]), w0)
  expect_true(enc$parameters[[1L]]$requires_grad)
  expect_false(isTRUE(all.equal(as.array(fit$encoder$parameters[[1L]]), w0)))
  # Explicit feature_dim wins.
  fit2 <- foundation_fit_regressor(enc, x, rnorm(40), epochs = 1L,
                                   device = "cpu", seed = 1L,
                                   feature_dim = 5L)
  expect_identical(fit2$feature_dim, 5L)
})

test_that("ensemble members get their own encoder copies", {
  .p4_skip_torch()
  torch::torch_manual_seed(2)
  enc <- .p4_bn_encoder()
  enc$feature_dim <- 5L
  set.seed(2)
  x <- array(rnorm(30 * 3 * 6 * 6), c(30, 3, 6, 6))
  ens <- foundation_finetune_ensemble(enc, x, rnorm(30),
                                      task = "regression", K_ens = 2L,
                                      freeze_backbone = FALSE, epochs = 2L,
                                      device = "cpu")
  a <- as.array(ens$members[[1L]]$encoder$parameters[[1L]])
  b <- as.array(ens$members[[2L]]$encoder$parameters[[1L]])
  expect_false(isTRUE(all.equal(a, b)))
})

test_that("validation is computed in eval mode, matching predict()", {
  .p4_skip_torch()
  torch::torch_manual_seed(3)
  enc <- .p4_bn_encoder()
  enc$feature_dim <- 5L
  set.seed(3)
  x <- array(rnorm(50 * 3 * 6 * 6), c(50, 3, 6, 6))
  y <- rnorm(50)
  fit <- foundation_fit_regressor(enc, x, y, freeze_backbone = FALSE,
                                  epochs = 2L, val_split = 0.2,
                                  device = "cpu", seed = 7L)
  sp <- .ft_train_val_split(50L, 0.2, seed = 7L)
  rmse <- sqrt(mean((predict(fit, x[sp$val, , , , drop = FALSE]) -
                       y[sp$val])^2))
  expect_equal(utils::tail(fit$val_rmse_history, 1L), rmse,
               tolerance = 1e-5)
})

test_that("a SimCLR fit feeds its backbone, not its projection, to the head", {
  .p4_skip_torch()
  set.seed(4)
  x <- array(rnorm(24 * 3 * 6 * 6), c(24, 3, 6, 6))
  s <- foundation_simclr_pretrain(x, epochs = 1L, feature_dim = 8L,
                                  proj_dim = 4L, batch_size = 12L, seed = 1L)
  fit <- foundation_fit_regressor(s, x, rnorm(24), epochs = 1L,
                                  device = "cpu", seed = 1L)
  expect_identical(fit$feature_dim, 8L)
  expect_length(predict(fit, x[1:3, , , , drop = FALSE]), 3L)
})

test_that("fine-tuning refuses NA patches or labels", {
  .p4_skip_torch()
  enc <- .p4_bn_encoder()
  enc$feature_dim <- 5L
  x <- array(rnorm(20 * 3 * 6 * 6), c(20, 3, 6, 6))
  xn <- x; xn[1, 1, 1, 1] <- NA
  expect_error(foundation_fit_regressor(enc, xn, rnorm(20), epochs = 1L),
               "NA")
  expect_error(foundation_fit_regressor(enc, x, c(NA, rnorm(19)),
                                        epochs = 1L), "non-finite")
  expect_error(foundation_fit_classifier(enc, x, c(NA, rep("a", 19)),
                                         epochs = 1L), "missing")
})

test_that("the metadata sidecar URL is the deposit's metadata.json", {
  reg <- .foundation_weights_registry()
  v1 <- reg[reg$name == "edaphos-cerrado-moco-v1", , drop = FALSE]
  expect_identical(.foundation_weights_meta_url(v1), v1$norm_stats_url)
  expect_false(grepl("encoder_q\\.json$", .foundation_weights_meta_url(v1)))
  expect_identical(.foundation_weights_meta_url(
    list(url = "https://h/files/enc.pt.gz", norm_stats_url = NA)),
    "https://h/files/metadata.json")
  expect_true(is.na(.foundation_weights_meta_url(
    list(url = NA_character_, norm_stats_url = NA))))
})

test_that("foundation_tile_align makes duplicated layer names unique", {
  skip_if_not_installed("terra")
  r <- terra::rast(nrows = 5, ncols = 5, xmin = 0, xmax = 1, ymin = 0,
                   ymax = 1, crs = "EPSG:4326")
  terra::values(r) <- seq_len(25)
  names(r) <- "soc"
  expect_message(dup <- foundation_tile_align(list(a = r, b = r),
                                              target_res = 0.2),
                 "renamed")
  expect_named(dup, c("a_soc", "b_soc"))
  r2 <- r; names(r2) <- "clay"
  ok <- foundation_tile_align(list(a = r, b = r2), target_res = 0.2)
  expect_named(ok, c("soc", "clay"))
})

test_that(
    paste0("embedding at coordinates and over a raster leaves the encoder's",
           " mode as found"), {
  .p4_skip_torch()
  skip_if_not_installed("terra")
  r <- terra::rast(nrows = 20, ncols = 20, xmin = 0, xmax = 2, ymin = 0,
                   ymax = 2, crs = "EPSG:4326", nlyrs = 2)
  set.seed(5)
  terra::values(r) <- cbind(rnorm(400), rnorm(400))
  names(r) <- c("a", "b")
  invisible(torch::torch_manual_seed(5L))
  tiles <- foundation_tile_dataset(r, patch_size = 4L, n_patches = 16L,
                                   seed = 1)
  moco <- foundation_moco_pretrain(tiles$sample(8), feature_dim = 4L,
                                   proj_dim = 2L, epochs = 1L,
                                   batch_size = 4L, seed = 5L)
  moco$encoder_q$train()
  e <- foundation_embed_at_coords(moco, data.frame(lon = 1, lat = 1), r,
                                  tiles)
  expect_identical(dim(e), c(1L, 4L))
  expect_true(moco$encoder_q$training)
  em <- foundation_moco_embed_raster(moco, r, tiles, stride = 8L)
  expect_true(moco$encoder_q$training)
})

test_that("resuming with epochs below the checkpoint epoch does not count down",
          {
  .p4_skip_torch()
  skip_if_not_installed("terra")
  r <- terra::rast(nrows = 12, ncols = 12, xmin = 0, xmax = 1, ymin = 0,
                   ymax = 1, crs = "EPSG:4326", nlyrs = 2)
  set.seed(6)
  terra::values(r) <- cbind(rnorm(144), rnorm(144))
  ds <- foundation_tile_dataset(r, patch_size = 4L, n_patches = 16L,
                                seed = 1)
  ck <- file.path(tempdir(), "p4_review_ck")
  on.exit(unlink(ck, recursive = TRUE), add = TRUE)
  run1 <- foundation_moco_pretrain_tiles(ds, feature_dim = 4L, proj_dim = 2L,
                                         queue_size = 8L, batch_size = 4L,
                                         epochs = 2L, seed = 1L,
                                         checkpoint_dir = ck,
                                         checkpoint_every = 1L)
  expect_message(run2 <- foundation_moco_pretrain_tiles(
    ds, feature_dim = 4L, proj_dim = 2L, queue_size = 8L, batch_size = 4L,
    epochs = 1L, seed = 1L, resume = ck))
  expect_identical(run2$loss_history, run1$loss_history)
})
