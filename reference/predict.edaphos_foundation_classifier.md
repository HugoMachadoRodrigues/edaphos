# Predict class probabilities / labels from a fine-tuned classifier

Predict class probabilities / labels from a fine-tuned classifier

## Usage

``` r
# S3 method for class 'edaphos_foundation_classifier'
predict(object, x, type = c("class", "prob"), device = NULL, ...)
```

## Arguments

- object:

  An `edaphos_foundation_classifier`.

- x:

  A 4-D array `(N, C, H, W)` of new patches.

- type:

  `"class"` (default — factor of predicted labels) or `"prob"`
  (N-by-n_classes matrix of softmax probabilities).

- device:

  Optional override — defaults to the fit-time device.

- ...:

  Unused; S3 predict compatibility.

## Value

A factor (type = "class") or a numeric matrix (type = "prob").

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
y <- factor(ifelse(x[, 1, 4, 4] > 0, "high", "low"))
fit <- foundation_fit_classifier(enc, x, y, epochs = 5L,
                                 device = "cpu", seed = 1L)
predict(fit, x[1:3, , , , drop = FALSE])                 # labels
predict(fit, x[1:3, , , , drop = FALSE], type = "prob")  # probabilities
}
```
