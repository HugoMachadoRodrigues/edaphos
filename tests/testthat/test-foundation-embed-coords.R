## Tests for foundation_embed_at_coords.

test_that("foundation_embed_at_coords: patch extraction + encoder forward", {
  .skip_if_no_torch()
  skip_if_not_installed("terra")
  suppressMessages({
    library(torch); library(terra)
  })

  # Fake encoder: a tiny linear layer over flattened patches
  fake_moco <- function(C = 5L, feat = 8L, proj = 4L, patch = 16L) {
    blk <- torch::nn_module(
      initialize = function() {
        self$lin <- torch::nn_linear(C * patch * patch, feat)
      },
      forward = function(x) self$lin(torch::torch_flatten(x, start_dim = 2L)),
      backbone_features = function(x) {
        self$lin(torch::torch_flatten(x, start_dim = 2L))
      }
    )
    structure(list(
      encoder_q = blk(),
      feature_dim = feat, proj_dim = proj,
      patch_size = patch, n_channels = C
    ), class = "edaphos_foundation_moco")
  }
  moco <- fake_moco(C = 5L, feat = 8L, patch = 16L)

  # Small synthetic raster stack
  set.seed(1L)
  stk <- terra::rast(
    xmin = -50, xmax = -48, ymin = -16, ymax = -14,
    crs = "EPSG:4326", resolution = 0.02,
    nlyrs = moco$n_channels
  )
  for (k in seq_len(moco$n_channels))
    terra::values(stk[[k]]) <- stats::rnorm(terra::ncell(stk))

  coords <- data.frame(
    lon = stats::runif(10, -49.5, -48.5),
    lat = stats::runif(10, -15.5, -14.5)
  )
  dataset <- list(
    patch_size = 16L, n_channels = moco$n_channels,
    means = rep(0, moco$n_channels), sds = rep(1, moco$n_channels)
  )
  emb <- foundation_embed_at_coords(moco, coords, stk, dataset,
                                       patch_size = 16L, batch_size = 4L)
  expect_true(is.matrix(emb))
  expect_identical(nrow(emb), 10L)
  expect_identical(ncol(emb), 8L)
  # All coords are inside the raster with margin >= half, so all valid
  expect_identical(sum(stats::complete.cases(emb)), 10L)
})

test_that("foundation_embed_at_coords: out-of-extent coords produce NA rows", {
  .skip_if_no_torch()
  skip_if_not_installed("terra")
  suppressMessages({ library(torch); library(terra) })

  moco <- local({
    blk <- torch::nn_module(
      initialize = function() {
        self$lin <- torch::nn_linear(3L * 16L * 16L, 4L)
      },
      backbone_features = function(x) {
        self$lin(torch::torch_flatten(x, start_dim = 2L))
      },
      forward = function(x) self$backbone_features(x)
    )
    structure(list(
      encoder_q = blk(), feature_dim = 4L, proj_dim = 2L,
      patch_size = 16L, n_channels = 3L
    ), class = "edaphos_foundation_moco")
  })
  stk <- terra::rast(xmin = -50, xmax = -48, ymin = -16, ymax = -14,
                      crs = "EPSG:4326", resolution = 0.05, nlyrs = 3L)
  for (k in 1:3) terra::values(stk[[k]]) <- stats::rnorm(terra::ncell(stk))
  # Include a coord FAR outside the extent
  coords <- data.frame(
    lon = c(-49, 10),     # second is outside
    lat = c(-15, 50)
  )
  dataset <- list(patch_size = 16L, n_channels = 3L,
                   means = rep(0, 3), sds = rep(1, 3))
  emb <- foundation_embed_at_coords(moco, coords, stk, dataset,
                                       patch_size = 16L, batch_size = 2L)
  expect_identical(nrow(emb), 2L)
  # First row valid, second row all-NA
  expect_false(anyNA(emb[1, ]))
  expect_true(all(is.na(emb[2, ])))
})

test_that("foundation_embed_at_coords: patch_size = NULL falls back to dataset",
          {
  .skip_if_no_torch()
  skip_if_not_installed("terra")
  suppressMessages({ library(torch); library(terra) })

  moco <- local({
    blk <- torch::nn_module(
      initialize = function() {
        self$lin <- torch::nn_linear(2L * 8L * 8L, 4L)
      },
      backbone_features = function(x) {
        self$lin(torch::torch_flatten(x, start_dim = 2L))
      },
      forward = function(x) self$backbone_features(x)
    )
    structure(list(
      encoder_q = blk(), feature_dim = 4L, proj_dim = 2L,
      patch_size = 8L, n_channels = 2L
    ), class = "edaphos_foundation_moco")
  })
  stk <- terra::rast(xmin = -50, xmax = -48, ymin = -16, ymax = -14,
                      crs = "EPSG:4326", resolution = 0.02, nlyrs = 2L)
  for (k in 1:2) terra::values(stk[[k]]) <- stats::rnorm(terra::ncell(stk))

  dataset <- list(patch_size = 8L, n_channels = 2L,
                   means = c(0, 0), sds = c(1, 1))
  emb <- foundation_embed_at_coords(
    moco, data.frame(lon = -49, lat = -15), stk, dataset,
    patch_size = NULL, batch_size = 1L
  )
  expect_identical(ncol(emb), 4L)
  expect_false(all(is.na(emb)))
})

test_that(
    paste0("foundation_embed_at_coords: errors on NULL patch_size without",
           " dataset fallback"), {
  .skip_if_no_torch()
  skip_if_not_installed("terra")
  suppressMessages({ library(torch); library(terra) })

  moco <- local({
    blk <- torch::nn_module(
      initialize = function() {
        self$lin <- torch::nn_linear(2L * 8L * 8L, 4L)
      },
      backbone_features = function(x) {
        self$lin(torch::torch_flatten(x, start_dim = 2L))
      },
      forward = function(x) self$backbone_features(x)
    )
    structure(list(
      encoder_q = blk(), feature_dim = 4L, proj_dim = 2L,
      patch_size = 8L, n_channels = 2L
    ), class = "edaphos_foundation_moco")
  })
  stk <- terra::rast(xmin = -50, xmax = -48, ymin = -16, ymax = -14,
                      crs = "EPSG:4326", resolution = 0.02, nlyrs = 2L)
  for (k in 1:2) terra::values(stk[[k]]) <- stats::rnorm(terra::ncell(stk))
  dataset_bad <- list(patch_size = NULL, n_channels = 2L,
                        means = c(0, 0), sds = c(1, 1))
  expect_error(
    foundation_embed_at_coords(
      moco, data.frame(lon = -49, lat = -15), stk, dataset_bad,
      patch_size = NULL
    ),
    regexp = "patch_size"
  )
})

## ---------------------------------------------------------------------------
## Stack schema contract.  A partial network failure used to yield a silently
## truncated stack that was written to the schema-keyed cache and reused for
## good; the encoder then ran on the wrong number of channels.
## ---------------------------------------------------------------------------

test_that("stack schemas declare an exact channel count", {
  expect_identical(.stack_expected_layers("v1_encoder"), 31L)
  expect_identical(.stack_expected_layers("minimal"), 10L)
  expect_length(.stack_layer_names("v1_encoder"), 31L)
  expect_length(.stack_layer_names("minimal"), 10L)
  # the v1 encoder registry row must agree with the schema it is fed
  reg <- foundation_weights_list()
  v1  <- reg[reg$name == "edaphos-cerrado-moco-v1", ]
  expect_identical(v1$n_channels, .stack_expected_layers("v1_encoder"))
  # names are unique, so a duplicated layer cannot pad the count
  expect_false(anyDuplicated(.stack_layer_names("v1_encoder")) > 0L)
})

test_that("the weights registry records whether normalisation stats exist", {
  reg <- foundation_weights_list()
  expect_true(all(c("norm_stats_url", "norm_stats_status") %in% names(reg)))
  expect_true(all(reg$norm_stats_status %in%
                    c("unrecoverable", "pending", "published")))
  # v1's training statistics are in the metadata.json deposited with its
  # weights; the registry once called them "unrecoverable".
  v1 <- reg[reg$name == "edaphos-cerrado-moco-v1", ]
  expect_identical(v1$norm_stats_status, "published")
  expect_match(v1$norm_stats_url, "19701276/files/metadata.json", fixed = TRUE)
  # a row claiming "published" must carry a URL
  pub <- reg[reg$norm_stats_status == "published", ]
  if (nrow(pub)) expect_false(anyNA(pub$norm_stats_url))
})

# ---------------------------------------------------------------------------
# A cached stack that violates its own schema key must not be returned.
#
# The cache filename encodes (schema, bbox, resolution). The BUILD path
# refuses to write a stack whose layer count disagrees with the schema -- but
# that guard arrived after a partial network failure had already written short
# stacks, and the cache-HIT path never checked. Any such file was returned
# forever, to every caller asking for the schema it fails to satisfy, under a
# message reading "Using cached stack".
#
# The decision is tested through .cached_stack_ok() rather than through
# foundation_build_cerrado_stack(), because rejecting a cache entry falls
# through to a rebuild and a rebuild needs every remote source. Proving that a
# two-layer file is not a thirty-one-layer stack should not require the
# network.
# ---------------------------------------------------------------------------

test_that("a truncated or mislabelled cache entry is rejected", {
  # over 0.5 s on a Windows runner; runs on every GitHub Actions leg
  skip_on_cran()
  skip_if_not_installed("terra")

  dir <- withr::local_tempdir()
  mk <- function(nm, file) {
    r <- terra::rast(xmin = -50, xmax = -49, ymin = -20, ymax = -19,
                     crs = "EPSG:4326", resolution = 0.5,
                     nlyrs = length(nm))
    terra::values(r) <- stats::runif(terra::ncell(r) * length(nm))
    names(r) <- nm
    p <- file.path(dir, file)
    terra::writeRaster(r, p, overwrite = TRUE)
    p
  }
  want <- .stack_layer_names("v1_encoder")
  expect_gt(length(want), 2L)

  # The defect: a short stack at a path a 31-layer schema will consult.
  short <- mk(want[1:2], "short.tif")
  v <- .cached_stack_ok(short, "v1_encoder")
  expect_false(isTRUE(v))
  expect_match(v, "2 layers, expected")

  # Right count, wrong identities -- equally unusable, and a count-only
  # check would pass it.
  wrong <- mk(c(want[-length(want)], "not_a_layer"), "wrong.tif")
  expect_false(isTRUE(.cached_stack_ok(wrong, "v1_encoder")))

  # A file that is not a raster at all.
  bad <- file.path(dir, "junk.tif")
  writeLines("not a raster", bad)
  expect_identical(.cached_stack_ok(bad, "v1_encoder"), "unreadable")

  # And the honest positive: a stack that does satisfy the schema.
  good <- mk(want, "good.tif")
  expect_true(isTRUE(.cached_stack_ok(good, "v1_encoder")))

  # The minimal schema is a different contract, and the 31-layer stack
  # must not satisfy it either.
  expect_false(isTRUE(.cached_stack_ok(good, "minimal")))
})


test_that(
    "foundation_build_cerrado_stack() checks for digest before touching disk", {
  # digest is a Suggests and names the cache file. Without it the function
  # used to pass the terra/geodata install hints, create the cache directory,
  # and only then fail with base R's "there is no package called 'digest'".
  skip_if_not_installed("terra")
  skip_if_not_installed("geodata")

  #
  # dir.create() is mocked to fail loudly. Hiding digest from
  # requireNamespace() does not stop digest::digest() working when digest is
  # in fact installed, so without the guard this call would sail past the
  # cache naming and start downloading ~440 MB of rasters. Failing at the
  # first disk write keeps a regression fast, offline and unambiguous.
  # The temp dir is made BEFORE the mocks: withr::local_tempdir() itself
  # calls dir.create().
  cache <- file.path(withr::local_tempdir(), "never_created")
  real_require <- base::requireNamespace
  real_dir_create <- base::dir.create
  testthat::local_mocked_bindings(
    requireNamespace = function(package, ...) {
      if (identical(package, "digest")) return(FALSE)
      real_require(package, ...)
    },
    # Only the cache directory trips the alarm: testthat itself calls
    # dir.create() internally, so every other path is passed through.
    dir.create = function(path, ...) {
      if (identical(path,
                    cache)) stop("reached the disk before the digest check")
      real_dir_create(path, ...)
    },
    .package = "base"
  )
  expect_error(foundation_build_cerrado_stack(cache_dir = cache),
               "Install `digest`", fixed = TRUE)
  expect_false(dir.exists(cache))
})


# ---------------------------------------------------------------------------
# Nothing that failed may look like an embedding.
#
# A failed block read and a patch over NoData used to be z-scored and filled
# with 0 -- the channel mean -- and encoded like any other patch: a finite,
# in-range vector, identical for every such site, that nothing downstream
# could tell from data.
# ---------------------------------------------------------------------------
.embed_fixture <- function(C = 5L, patch = 8L) {
  blk <- torch::nn_module(
    initialize = function() {
      self$lin <- torch::nn_linear(C * patch * patch, 4L)
    },
    forward = function(x) self$lin(torch::torch_flatten(x, start_dim = 2L)),
    backbone_features = function(x) self$lin(torch::torch_flatten(x, start_dim = 2L))
  )
  moco <- structure(list(encoder_q = blk(), feature_dim = 4L, proj_dim = 4L,
                         patch_size = patch, n_channels = C),
                    class = "edaphos_foundation_moco")
  set.seed(3L)
  stk <- terra::rast(xmin = -50, xmax = -48, ymin = -16, ymax = -14,
                     crs = "EPSG:4326", resolution = 0.05, nlyrs = C)
  for (k in seq_len(C)) terra::values(stk[[k]]) <- stats::rnorm(terra::ncell(stk))
  list(moco = moco, stk = stk,
       ds = list(patch_size = patch, n_channels = C,
                 means = rep(0, C), sds = rep(1, C)))
}

test_that("a patch over NoData is NA, not the embedding of a mean patch", {
  .skip_if_no_torch()
  skip_if_not_installed("terra")
  f <- .embed_fixture()
  # Blank every channel over the western half: a coordinate there reads a
  # patch with nothing in it.
  for (k in seq_len(terra::nlyr(f$stk))) {
    v <- terra::values(f$stk[[k]])
    v[terra::xFromCell(f$stk, seq_len(terra::ncell(f$stk))) < -49] <- NA
    terra::values(f$stk[[k]]) <- v
  }
  xy <- data.frame(lon = c(-49.6, -48.5), lat = c(-15, -15))
  expect_warning(
    emb <- foundation_embed_at_coords(f$moco, xy, f$stk, f$ds, patch_size = 8L),
    "1 of 2 patches had more than 50% missing values")
  expect_true(all(is.na(emb[1, ])))
  expect_true(all(is.finite(emb[2, ])))
  expect_identical(attr(emb, "na_share"), c(1, 0))
})

test_that("a dead channel is imputed, embedded, and reported in na_share", {
  .skip_if_no_torch()
  skip_if_not_installed("terra")
  f <- .embed_fixture()
  terra::values(f$stk[[2]]) <- NA          # 1 of 5 channels: 20% of each patch
  xy <- data.frame(lon = c(-49.5, -48.5), lat = c(-15, -14.6))
  expect_no_warning(
    emb <- foundation_embed_at_coords(f$moco, xy, f$stk, f$ds, patch_size = 8L))
  expect_true(all(is.finite(emb)))
  expect_equal(attr(emb, "na_share"), c(0.2, 0.2))
  # The threshold is the caller's: at 0.1 the same patches are refused.
  expect_warning(
    strict <- foundation_embed_at_coords(f$moco, xy, f$stk, f$ds,
                                         patch_size = 8L, max_na_share = 0.1),
    "2 of 2 patches")
  expect_true(all(is.na(strict)))
})

test_that("a failed block read is NA and its cause is reported", {
  .skip_if_no_torch()
  skip_if_not_installed("terra")
  f <- .embed_fixture()
  xy <- data.frame(lon = c(-49.5, -48.5), lat = c(-15, -14.6))
  testthat::local_mocked_bindings(
    values = function(x, ...) stop("simulated read failure"),
    .package = "terra")
  expect_warning(
    emb <- foundation_embed_at_coords(f$moco, xy, f$stk, f$ds, patch_size = 8L),
    "2 of 2 raster block reads failed.*simulated read failure")
  expect_true(all(is.na(emb)))
  expect_true(all(is.na(attr(emb, "na_share"))))
})

test_that("foundation_weights_norm_stats reads a local encoder directory", {
  d <- file.path(tempdir(), "enc_ns"); dir.create(d, showWarnings = FALSE)
  jsonlite::write_json(list(n_channels = 2L, patch_size = 16L,
                            layer_names = c("a", "b"),
                            means = c(1, 2), sds = c(0.5, 0)),
                       file.path(d, "metadata.json"), auto_unbox = TRUE)
  ns <- foundation_weights_norm_stats(d)
  expect_identical(ns$means, c(1, 2))
  expect_true(all(ns$sds > 0))                 # a zero sd is floored
  expect_identical(ns$normalisation_source, "training")
  expect_error(foundation_weights_norm_stats("no-such-encoder"), "neither")
})

test_that("v1's published training statistics match its training stack", {
  skip_on_cran(); skip_if_offline()
  # skip_if_offline() only probes general connectivity; skip as well when
  # Zenodo itself is unreachable, so a Zenodo outage does not fail the suite.
  ns <- tryCatch(
    foundation_weights_norm_stats("edaphos-cerrado-moco-v1",
                                  cache_dir = withr::local_tempdir()),
    error = function(e) {
      if (grepl("could not download", conditionMessage(e), fixed = TRUE)) {
        skip(paste("Zenodo unreachable:", conditionMessage(e)))
      }
      stop(e)
    })
  expect_length(ns$means, 31L)
  expect_identical(ns$layer_names[1], "soilgrids_soc")
  expect_equal(ns$aoi, c(-53, -43, -23, -10),
               tolerance = testthat::testthat_tolerance())
})
