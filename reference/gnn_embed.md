# Node-level embeddings from a fitted GAT

Returns the output of the last attention layer of a fitted GAT, before
the readout skip and the regression head: a learned summary of each node
and its neighbourhood that can feed another model (for example
[`qf_krr_on_gat_embeddings()`](https://hugomachadorodrigues.github.io/edaphos/reference/qf_krr_on_gat_embeddings.md)).

## Usage

``` r
gnn_embed(object)
```

## Arguments

- object:

  An `edaphos_gnn_gat` fit. A
  [`gnn_fit_ensemble()`](https://hugomachadorodrigues.github.io/edaphos/reference/gnn_fit_ensemble.md)
  result is not accepted; pass one of its `members` instead.

## Value

A matrix with one row per node in the graph – every node, not only the
training ones, since message passing runs over the whole graph. The
column count follows the `average_heads` argument of
[`gnn_fit()`](https://hugomachadorodrigues.github.io/edaphos/reference/gnn_fit.md):
`hidden` columns when it is `TRUE` (the default, heads averaged) and
`hidden * n_heads` when it is `FALSE` (heads concatenated).

## Examples

``` r
data(br_cerrado)
set.seed(10)

sub <- br_cerrado[sample(nrow(br_cerrado), 150L), ]
names(sub)[names(sub) == "x"] <- "lon"
names(sub)[names(sub) == "y"] <- "lat"
g <- gnn_build_graph(sub, k = 6L,
                     feature_cols = c("elev", "slope", "twi", "map_mm"))

test  <- rep(c(FALSE, FALSE, TRUE), length.out = nrow(sub))
y_obs <- sub$soc; y_obs[test] <- NA
fit <- gnn_fit(g, y_obs, hidden = 8L, n_heads = 2L, n_layers = 2L,
               epochs = 60L, seed = 1L)
emb <- gnn_embed(fit)

# One row per NODE, not per training node: message passing ran over
# the whole graph, so the 50 held-out profiles carry embeddings too.
c(rows = nrow(emb), cols = ncol(emb),
  nodes = g$n, trained_on = fit$n_train)
#>       rows       cols      nodes trained_on 
#>        150          8        150        100 

# The embedding is NOT the design the head was fitted on.  With
# `readout_skip` (the default) the head also saw the raw features
# un-smoothed, so a downstream model fed `emb` alone is missing
# four columns -- and the readout_skip comparison in [gnn_fit()]
# shows how much of the score lives in them.
c(emb = ncol(emb), design = ncol(fit$head_design),
  raw_features = ncol(g$features))
#>          emb       design raw_features 
#>            8           12            4 
isTRUE(all.equal(fit$head_design, cbind(emb, g$features),
                 check.attributes = FALSE))
#> [1] TRUE

# The column count follows `average_heads`: averaged (the default)
# gives `hidden`, concatenated gives hidden * n_heads.
fit_cat <- gnn_fit(g, y_obs, hidden = 8L, n_heads = 2L, n_layers = 2L,
                   epochs = 60L, seed = 1L, average_heads = FALSE)
c(averaged = ncol(emb), concatenated = ncol(gnn_embed(fit_cat)))
#>     averaged concatenated 
#>            8           16 
```
