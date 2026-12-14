# Reference implementations that only the tests use.
#
# `.gnn_gat_layer()` is the sparse single-layer GAT forward pass that the
# per-node reference in test-pillar10-gat-sparse.R is checked against, and
# `.piml_dydz()` is the right-hand side of the profile ODE that
# test-piml-closed-form.R integrates numerically to check the closed form.
# Neither is called by the package, so they live here rather than in R/.

# Vectorised, sparse-matrix GAT layer.  Replaces the original
# per-node `for (i in seq_len(n))` softmax loop with a single
# group-wise softmax on the edge vector + a sparse matrix multiply.
#
# Equivalent to the original per-node implementation up to floating-point
# round-off (verified in tests/testthat/test-pillar10-gat-sparse.R).
# Performance: ~10-30x faster on n in [100, 1000] thanks to one
# `Matrix::sparseMatrix` build + one `A %*% Wh` matmul per layer
# instead of n linear scans through `edge_idx`.
.gnn_gat_layer <- function(h_in, edge_idx, edge_w, W, a_l, a_r,
                             leaky_slope = 0.2) {
  # h_in : (n x d_in)
  # W    : (d_in x d_out)
  # a_l, a_r : attention vectors, each length d_out
  n   <- nrow(h_in)
  Wh  <- h_in %*% W                      # (n x d_out)
  s_l <- as.numeric(Wh %*% a_l)
  s_r <- as.numeric(Wh %*% a_r)

  src <- edge_idx[, 1L]
  dst <- edge_idx[, 2L]
  e   <- s_l[src] + s_r[dst]
  e   <- pmax(e, leaky_slope * e)        # leaky-ReLU

  # Group-wise softmax over edges sharing a source node.  Match the
  # original per-node ordering: edge_w (the inverse-distance prior) MULTIPLIES
  # the score INSIDE the exponent, not the post-softmax alpha.
  scores     <- e * edge_w
  scores_max <- stats::ave(scores, src, FUN = max)
  e_exp      <- exp(scores - scores_max)
  e_sum      <- stats::ave(e_exp, src, FUN = sum)
  alpha      <- e_exp / pmax(e_sum, .Machine$double.eps)

  # Sparse aggregation: A[i, j] = alpha_{ij}.  Out = A %*% Wh.
  if (requireNamespace("Matrix", quietly = TRUE)) {
    A <- Matrix::sparseMatrix(i = src, j = dst, x = alpha,
                                dims = c(n, n))
    out <- as.matrix(A %*% Wh)
  } else {
    # Dense fallback when `Matrix` is not available (defensive --
    # `Matrix` ships with R-recommended).
    A <- matrix(0, n, n)
    A[cbind(src, dst)] <- alpha
    out <- A %*% Wh
  }

  # Isolated nodes (no outgoing edges) keep their pre-aggregation Wh.
  has_edge <- tabulate(src, nbins = n) > 0L
  if (!all(has_edge)) out[!has_edge, ] <- Wh[!has_edge, , drop = FALSE]
  out
}

.piml_dydz <- function(z, y, parms) {
  lambda <- parms$lambda0 * exp(-parms$mu * z)
  list(-lambda * (y - parms$y_inf))
}
