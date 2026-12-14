# Predict with an edaphos_foundation_ensemble

Returns the per-member prediction stack. For regression this is a
`(K_ens, N)` matrix; for classification this is a
`(K_ens, N, n_classes)` array of softmax probabilities.

## Usage

``` r
# S3 method for class 'edaphos_foundation_ensemble'
predict(object, x, ...)
```

## Arguments

- object:

  An `edaphos_foundation_ensemble`.

- x:

  New patches `(N, C, H, W)`.

- ...:

  Forwarded to the member-wise
  [`predict()`](https://rdrr.io/r/stats/predict.html) methods.

## Value

A per-member prediction array (see above).

## Examples

``` r
if (FALSE) { # interactive() && requireNamespace("torch", quietly = TRUE) && torch::torch_is_installed()
# Synthetic patches and an encoder trained for five steps: this shows
# the call and the shape of the result, not a soil model.
set.seed(1)
x <- array(stats::rnorm(40 * 4 * 8 * 8), dim = c(40, 4, 8, 8))
enc <- foundation_moco_pretrain(x, feature_dim = 16L, proj_dim = 8L,
                                queue_size = 16L, batch_size = 8L,
                                epochs = 5L, seed = 1L)
y <- x[, 1, 4, 4] + stats::rnorm(40, sd = 0.1)
ens <- foundation_finetune_ensemble(enc, x, y, task = "regression",
                                    K_ens = 2L, epochs = 5L,
                                    device = "cpu")
preds <- predict(ens, x[1:3, , , , drop = FALSE])
dim(preds)   # (K_ens, N): one row per member
}
```
