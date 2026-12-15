# ---------------------------------------------------------------------------
# Spatially blocked cross-validation folds, with a buffer.
#
# Every blocked fold in this package used to be an inline k-means on longitude
# and latitude whose training set was the exact complement of the test block.
# That is blocking without a dead zone: a training profile can sit immediately
# across the block boundary from a test profile, and if the property is
# spatially autocorrelated at that separation, the "held-out" test row is
# partly memorised rather than predicted.
#
# It is not a hypothetical here. Measured on the 3,077 profile coordinates this
# package benchmarks on, the minimum training-to-test great-circle distance was
# 12.3 km, while the shortest identified variogram range among the fitted
# depth-function parameters is 55 km (data-raw/piml_parameter_variograms.R).
# The nearest training neighbour is therefore well inside the range at which
# the field is correlated, so the unbuffered estimate of predictive skill is
# optimistic by an unknown amount. At a 68 km buffer the exclusion costs 88 of
# those 3,077 rows and lifts the realised minimum to 68.3 km.
#
# Roberts et al. (2017, Ecography 40:913-929) is the standard reference for
# why blocking without a buffer under-states generalisation error.
#
# This helper does three things the inline code did not: it computes distances
# on the sphere rather than in degrees, it removes training rows inside the
# buffer, and it RETURNS how many it removed, so the exclusion appears in the
# record instead of happening silently.
# ---------------------------------------------------------------------------

#' Spatially blocked cross-validation folds with a buffer
#'
#' Assigns rows to `k` spatial blocks by k-means on the coordinates, then, for
#' each fold, drops training rows that lie within `buffer_km` great-circle
#' distance of any test row.
#'
#' @param coords Two-column numeric matrix or data frame of longitude and
#'   latitude, in that order, in degrees.
#' @param k Number of folds.
#' @param buffer_km Width of the dead zone in kilometres. Training rows closer
#'   than this to any test row are excluded from that fold. The default, 68 km,
#'   is the largest identified variogram range among the depth-function
#'   parameters fitted to Cerrado WoSIS profiles; reproduce it with
#'   `data-raw/piml_parameter_variograms.R`. Set `0` to reproduce the
#'   unbuffered behaviour, which is what earlier versions did implicitly.
#' @param seed Optional integer seed for the k-means start.
#'
#' @return An `edaphos_spatial_folds` object: a list with `fold` (an integer
#'   vector of block assignments), `train` and `test` (lists of row-index
#'   vectors, one per fold), `n_buffered` (rows removed per fold),
#'   `min_dist_km` (the realised minimum training-to-test distance per fold,
#'   which should be at least `buffer_km`), `min_dist_km_unbuffered` (the same
#'   distance the unbuffered split would have allowed, so the buffer's effect
#'   can be quoted rather than asserted), and the settings.
#'
#' @references
#' Roberts DR, Bahn V, Ciuti S, et al. (2017). Cross-validation strategies for
#' data with temporal, spatial, hierarchical, or phylogenetic structure.
#' *Ecography* 40:913-929. \doi{10.1111/ecog.02881}
#'
#' @export
#' @examples
#' data(br_cerrado)
#' xy <- br_cerrado[seq(1, nrow(br_cerrado), by = 20), c("x", "y")]
#'
#' # Scale the buffer to the data. `br_cerrado` is a 0.3-degree demonstration
#' # grid whose widest separation is about 47 km, so the 68 km default -- set
#' # for the Cerrado-wide WoSIS extract -- would empty a fold, and the function
#' # says so rather than returning one silently.
#' try(edaphos_block_folds(xy, k = 5, buffer_km = 68, seed = 1))
#'
#' # Without a buffer, the nearest training neighbour of a test row can be
#' # arbitrarily close to it.
#' f0 <- edaphos_block_folds(xy, k = 5, buffer_km = 0, seed = 1)
#' round(min(f0$min_dist_km), 2)
#'
#' # With one, no training row is closer than the buffer, and the cost in
#' # discarded training data is reported rather than hidden.
#' f1 <- edaphos_block_folds(xy, k = 5, buffer_km = 10, seed = 1)
#' round(min(f1$min_dist_km), 2)
#' f1$n_buffered
#' f1
edaphos_block_folds <- function(coords, k = 5L, buffer_km = 68, seed = NULL) {
  coords <- as.matrix(coords[, 1:2, drop = FALSE])
  storage.mode(coords) <- "double"
  stopifnot(nrow(coords) >= k, all(is.finite(coords)),
            is.numeric(buffer_km), length(buffer_km) == 1L, buffer_km >= 0)
  k <- as.integer(k)

  if (!is.null(seed)) set.seed(seed)
  fold <- stats::kmeans(coords, centers = k, nstart = 10L)$cluster

  # Great-circle distance in km; see .gc_km() in core_utils.R for the
  # spherical-approximation accuracy budget.
  gc_dist <- .gc_km

  train <- test <- vector("list", k)
  n_buf <- min_d <- min_d0 <- numeric(k)
  for (i in seq_len(k)) {
    te <- which(fold == i)
    tr_all <- which(fold != i)
    d <- gc_dist(coords[tr_all, , drop = FALSE], coords[te, , drop = FALSE])
    nearest <- apply(d, 1L, min)
    keep <- nearest >= buffer_km
    train[[i]] <- tr_all[keep]
    test[[i]]  <- te
    n_buf[i]   <- sum(!keep)
    min_d[i]   <- if (any(keep)) min(nearest[keep]) else NA_real_
    # The same quantity WITHOUT the buffer -- what the split would have
    # allowed. Reporting only the buffered distance states that the buffer
    # worked; reporting both states what it was worth, which is the number a
    # reader needs and the one a caption otherwise has to hard-code.
    min_d0[i]  <- min(nearest)
  }
  if (any(lengths(train) < 2L)) {
    stop("buffer_km = ", buffer_km, " leaves fewer than two training rows in ",
         "at least one fold. Reduce the buffer or the number of folds.",
         call. = FALSE)
  }

  structure(list(fold = fold, train = train, test = test,
                 n_buffered = n_buf, min_dist_km = min_d,
                 min_dist_km_unbuffered = min_d0,
                 k = k, buffer_km = buffer_km, n = nrow(coords)),
            class = "edaphos_spatial_folds")
}

# The name this function had up to 2.1.3. It is no longer exported (it
# clashed with spatialcvR::spatial_block_folds), but the producer scripts in
# data-raw/ whose SHA-256 is recorded in the shipped result bundles call it
# under that name through load_all(), and editing them would break the
# recorded provenance. Keeping it internal lets them re-run unchanged.
spatial_block_folds <- edaphos_block_folds

#' @export
print.edaphos_spatial_folds <- function(x, ...) {
  cat("<edaphos_spatial_folds>\n")
  cat(sprintf("  %d rows, %d blocks, buffer %.0f km\n", x$n, x$k, x$buffer_km))
  cat(sprintf("  test rows per fold : %s\n",
              toString(lengths(x$test))))
  cat(sprintf("  training rows kept : %s\n",
              toString(lengths(x$train))))
  # A row is a candidate training row in every fold but its own, so the
  # denominator is sum(n - n_test) = (k - 1) * n, not n * k (which counted each
  # fold's test rows as if they could have been discarded).
  n_cand <- sum(x$n - lengths(x$test))
  cat(sprintf(
      "  discarded to buffer: %s (%.1f%% of %d candidate training rows)\n",
              toString(x$n_buffered),
              100 * sum(x$n_buffered) / n_cand, n_cand))
  cat(sprintf("  realised min train-test distance: %.1f km\n",
              min(x$min_dist_km, na.rm = TRUE)))
  if (x$buffer_km == 0) {
    cat("  NOTE: buffer_km = 0 reproduces unbuffered blocking, which\n",
        "        under-states generalisation error when the property is\n",
        "        autocorrelated at the realised distance above.\n", sep = "")
  }
  invisible(x)
}
