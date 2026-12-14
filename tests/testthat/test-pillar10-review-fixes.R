# Regression tests for the Pillar 10 review fixes (December 2026).

.p10_sub <- function(n = 80L, seed = 3L) {
  data(br_cerrado, package = "edaphos", envir = environment())
  set.seed(seed)
  sub <- br_cerrado[sample(nrow(br_cerrado), n), ]
  names(sub)[names(sub) == "x"] <- "lon"
  names(sub)[names(sub) == "y"] <- "lat"
  sub
}

test_that("hybrid edges keep one edge per (src, dst) pair", {
  sub <- .p10_sub()
  fc <- c("elev", "slope", "twi", "map_mm")
  g <- gnn_build_graph(sub, k = 8L, feature_cols = fc, edges = "hybrid")
  e <- as.data.frame(g$edge_index)
  expect_false(anyDuplicated(e) > 0L)
  # the union of the two neighbour sets, plus one self-loop per node
  gs <- gnn_build_graph(sub, k = 8L, feature_cols = fc, edges = "spatial",
                        self_loops = FALSE)
  gf <- gnn_build_graph(sub, k = 8L, feature_cols = fc, edges = "feature",
                        self_loops = FALSE)
  key <- function(m) paste(m[, 1], m[, 2])
  n_union <- length(union(key(gs$edge_index), key(gf$edge_index)))
  expect_identical(nrow(e), n_union + g$n)
  # weights still sum to one per source node
  expect_equal(as.vector(tapply(g$edge_weight, g$edge_index[, 1], sum)),
               rep(1, g$n), tolerance = 1e-12)
})

test_that("gnn_build_graph refuses missing coordinates", {
  sub <- .p10_sub()
  sub$lon[3] <- NA
  expect_error(gnn_build_graph(sub, k = 5L,
                               feature_cols = c("elev", "slope")),
               "missing lon/lat")
})

test_that("gnn_fit_ensemble(seed = NULL) is not silently seed 0", {
  sub <- .p10_sub(60L)
  g <- gnn_build_graph(sub, k = 5L, feature_cols = c("elev", "slope", "twi"))
  y <- as.numeric(scale(sub$elev)) + stats::rnorm(nrow(sub), sd = 0.1)
  set.seed(1); a <- gnn_fit_ensemble(g, y, n_ensemble = 2L, epochs = 5L,
                                     hidden = 4L, n_heads = 1L)
  set.seed(2); b <- gnn_fit_ensemble(g, y, n_ensemble = 2L, epochs = 5L,
                                     hidden = 4L, n_heads = 1L)
  expect_false(isTRUE(all.equal(predict(a), predict(b))))
  # an explicit seed still reproduces
  c1 <- gnn_fit_ensemble(g, y, n_ensemble = 2L, epochs = 5L, hidden = 4L,
                         n_heads = 1L, seed = 7L)
  c2 <- gnn_fit_ensemble(g, y, n_ensemble = 2L, epochs = 5L, hidden = 4L,
                         n_heads = 1L, seed = 7L)
  expect_identical(predict(c1), predict(c2))
})

test_that("torch GAT honours weight_decay, residual and average_heads", {
  .skip_if_no_torch()   # skips on CRAN; see helper-torch.R
  sub <- .p10_sub(60L)
  g <- gnn_build_graph(sub, k = 5L, feature_cols = c("elev", "slope", "twi"))
  y <- as.numeric(scale(sub$elev))
  fit <- function(...) gnn_fit(g, y, hidden = 4L, n_heads = 2L,
                               n_layers = 3L, epochs = 15L, seed = 11L,
                               backend = "torch", device = "cpu", ...)
  base <- predict(fit())
  expect_false(isTRUE(all.equal(base, predict(fit(weight_decay = 0.5)))))
  expect_false(isTRUE(all.equal(base, predict(fit(residual = FALSE)))))
  concat <- fit(average_heads = FALSE)
  expect_identical(ncol(gnn_embed(concat)), 4L * 2L)
  expect_identical(ncol(gnn_embed(fit())), 4L)
})
