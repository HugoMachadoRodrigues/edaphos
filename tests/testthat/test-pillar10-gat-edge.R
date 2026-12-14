## Edge-case tests for Pillar 10 GAT

.mk_net <- function(n = 30L, seed = 1L, p = 3L) {
  set.seed(seed)
  lon <- stats::runif(n, -50, -48); lat <- stats::runif(n, -16, -14)
  feats <- matrix(stats::rnorm(n * p), n, p,
                    dimnames = list(NULL, paste0("x", seq_len(p))))
  y <- rowSums(feats) + stats::rnorm(n, 0, 0.3)
  cbind(data.frame(lon = lon, lat = lat), feats, y = y)
}

test_that("gnn_build_graph: k = 1 gives one neighbour plus one self-loop", {
  d <- .mk_net(n = 20L)
  g <- gnn_build_graph(d, k = 1L,
                         feature_cols = c("x1", "x2", "x3"))
  # k neighbours + 1 self-loop per node.  Self-loops were added because k-NN
  # never returns a node as its own neighbour, so without one a profile's own
  # covariates never reach its own prediction.
  expect_identical(nrow(g$edge_index), 20L * 2L)
  expect_identical(sum(g$edge_index[, 1L] == g$edge_index[, 2L]), 20L)
  expect_identical(sort(unique(g$edge_index[, 1L])), 1:20)

  # opting out restores the historical shape
  g0 <- gnn_build_graph(d, k = 1L, feature_cols = c("x1", "x2", "x3"),
                          self_loops = FALSE)
  expect_identical(nrow(g0$edge_index), 20L)
  expect_identical(sum(g0$edge_index[, 1L] == g0$edge_index[, 2L]), 0L)
})

test_that("gnn_build_graph: k = n-1 turns into a complete graph", {
  d <- .mk_net(n = 10L)
  g <- gnn_build_graph(d, k = 9L,
                         feature_cols = c("x1", "x2", "x3"))
  # every ordered pair, self-loops included
  expect_identical(nrow(g$edge_index), 10L * 10L)
  expect_identical(nrow(gnn_build_graph(d, k = 9L,
                                      feature_cols = c("x1", "x2", "x3"),
                                      self_loops = FALSE)$edge_index),
                10L * 9L)
})

test_that("gnn_build_graph: rejects when no numeric feature columns exist", {
  d <- data.frame(lon = 1:5, lat = 1:5,
                    cat = letters[1:5])  # character column
  expect_error(gnn_build_graph(d, k = 2L,
                                   feature_cols = "cat"),
                # accept any error (character features can't be numeric)
                regexp = ".")
})

test_that(
    "gnn_build_graph: identical-coordinate rows handled without Inf weights", {
  d <- .mk_net(n = 15L)
  d$lon[c(1, 5)] <- d$lon[2]
  d$lat[c(1, 5)] <- d$lat[2]
  g <- gnn_build_graph(d, k = 3L,
                         feature_cols = c("x1", "x2", "x3"))
  expect_true(all(is.finite(g$edge_weight)))
  # Edges from duplicates still have weights that sum to 1 per source
  per_src <- tapply(g$edge_weight, g$edge_index[, 1L], sum)
  expect_true(all(abs(per_src - 1) < 1e-8))
})

test_that(
    "gnn_fit: NA feature rows propagated as 0 via standardisation fallback", {
  d <- .mk_net(n = 20L)
  d$x1[c(3, 7)] <- NA
  g <- gnn_build_graph(d, k = 3L,
                         feature_cols = c("x1", "x2", "x3"))
  # The standardiser replaces NAs with 0 after scaling
  expect_false(anyNA(g$features))
})

test_that("gnn_fit: n_heads = 1 still produces coherent embedding dim", {
  d <- .mk_net(n = 20L)
  g <- gnn_build_graph(d, k = 3L,
                         feature_cols = c("x1", "x2", "x3"))
  fit <- gnn_fit(g, d$y,
                   hidden = 5L, n_heads = 1L, n_layers = 2L,
                   epochs = 10L, seed = 1L)
  # heads are averaged on the output layer, so the learned representation is
  # `hidden` wide; the head additionally sees the 3 raw features through the
  # readout skip, which is why emb_dim exceeds it.
  expect_identical(ncol(gnn_embed(fit)), 5L)
  expect_identical(fit$emb_dim, 5L + 3L)
})

test_that("gnn_fit: n_layers = 1 (single GAT layer) works", {
  d <- .mk_net(n = 20L)
  g <- gnn_build_graph(d, k = 3L,
                         feature_cols = c("x1", "x2", "x3"))
  fit <- gnn_fit(g, d$y,
                   hidden = 4L, n_heads = 2L, n_layers = 1L,
                   epochs = 10L, seed = 1L)
  expect_s3_class(fit, "edaphos_gnn_gat")
  expect_identical(fit$n_layers, 1L)
})

test_that("gnn_fit: reproducibility with same seed", {
  d <- .mk_net(n = 15L)
  g <- gnn_build_graph(d, k = 3L,
                         feature_cols = c("x1", "x2", "x3"))
  f1 <- gnn_fit(g, d$y, hidden = 4L, n_heads = 2L, n_layers = 1L,
                  epochs = 10L, seed = 42L)
  f2 <- gnn_fit(g, d$y, hidden = 4L, n_heads = 2L, n_layers = 1L,
                  epochs = 10L, seed = 42L)
  # ELM-style: hidden layers are fixed at random init under same seed
  expect_equal(f1$emb, f2$emb, tolerance = 1e-10)
})

test_that("gnn_fit(backend='torch'): n_heads = 1 still works", {
  .skip_if_no_torch()
  d <- .mk_net(n = 15L)
  g <- gnn_build_graph(d, k = 3L,
                         feature_cols = c("x1", "x2", "x3"))
  fit <- gnn_fit(g, d$y,
                   hidden = 4L, n_heads = 1L, n_layers = 2L,
                   epochs = 5L, seed = 1L,
                   backend = "torch", device = "cpu")
  expect_identical(fit$backend, "torch")
  expect_true(all(is.finite(fit$history)))
})

test_that("gnn_fit: very small graph (n = 5) does not crash", {
  set.seed(1L)
  d <- .mk_net(n = 5L)
  g <- gnn_build_graph(d, k = 2L,
                         feature_cols = c("x1", "x2", "x3"))
  fit <- gnn_fit(g, d$y,
                   hidden = 4L, n_heads = 2L, n_layers = 1L,
                   epochs = 5L, seed = 1L)
  expect_s3_class(fit, "edaphos_gnn_gat")
  expect_length(predict(fit), 5L)
})
