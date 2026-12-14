# Predict numeric targets from a fine-tuned regressor

Predict numeric targets from a fine-tuned regressor

## Usage

``` r
# S3 method for class 'edaphos_foundation_regressor'
predict(object, x, device = NULL, ...)
```

## Arguments

- object:

  An `edaphos_foundation_regressor`.

- x:

  A 4-D array `(N, C, H, W)` of new patches.

- device:

  Optional override — defaults to the fit-time device.

- ...:

  Unused.

## Value

Numeric vector of predicted targets, back-transformed to the original
scale of `y`.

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
fit <- foundation_fit_regressor(enc, x, y, epochs = 5L,
                                device = "cpu", seed = 1L)
predict(fit, x[1:3, , , , drop = FALSE])
}
```
