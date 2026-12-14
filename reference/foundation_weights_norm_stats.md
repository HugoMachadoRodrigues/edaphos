# Training normalisation statistics of a pretrained encoder

An encoder sees its inputs standardised, channel by channel, with the
mean and standard deviation of the stack it was trained on. Using it on
inputs standardised any other way changes what it computes. This
function returns those statistics so they can be passed to
[`foundation_embed_at_coords()`](https://hugomachadorodrigues.github.io/edaphos/reference/foundation_embed_at_coords.md)
(as `dataset`) or applied by hand.

## Usage

``` r
foundation_weights_norm_stats(source, cache_dir = NULL)
```

## Arguments

- source:

  A registry name from
  [`foundation_weights_list()`](https://hugomachadorodrigues.github.io/edaphos/reference/foundation_weights_list.md)
  (the statistics are read from the published `metadata.json` and
  cached), or the path to a local encoder directory holding a
  `metadata.json` written by the training script.

- cache_dir:

  The same cache root as
  [`foundation_weights_download()`](https://hugomachadorodrigues.github.io/edaphos/reference/foundation_weights_download.md):
  the file is kept in `<cache_dir>/weights/<name>/`, next to the
  weights, and is not downloaded again if the weights were. Defaults to
  the package's user cache.

## Value

A list with `means`, `sds` and `layer_names` (one entry per input
channel), `patch_size`, `n_channels`, the training `aoi` and
`target_res`, `normalisation_source = "training"`, and `source`.

## Examples

``` r
if (FALSE) { # interactive()
# Needs network access to Zenodo; cached in the session's temporary
# directory here.
ns <- foundation_weights_norm_stats("edaphos-cerrado-moco-v1",
                                    cache_dir = file.path(tempdir(),
                                                          "edaphos-cache"))
head(data.frame(layer = ns$layer_names, mean = ns$means, sd = ns$sds))
}
```
