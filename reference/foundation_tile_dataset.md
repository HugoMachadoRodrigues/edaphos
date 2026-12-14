# Build a lazy patch dataset over a `terra::SpatRaster`

Returns an `edaphos_tile_dataset` S3 object that knows how to sample
batched `(B, C, H, W)` tensors from the underlying raster on demand –
without ever loading the whole mosaic into memory. The dataset is what
[`foundation_moco_pretrain_tiles()`](https://hugomachadorodrigues.github.io/edaphos/reference/foundation_moco_pretrain_tiles.md)
consumes.

## Usage

``` r
foundation_tile_dataset(
  stack,
  patch_size = 16L,
  n_patches = 1000L,
  valid_mask = NULL,
  normalise = TRUE,
  seed = NULL
)
```

## Arguments

- stack:

  A
  [`terra::SpatRaster`](https://rspatial.github.io/terra/reference/SpatRaster-class.html)
  with the channels to sample.

- patch_size:

  Integer – spatial side of each patch.

- n_patches:

  Integer – total number of patches the dataset should expose. Sampling
  is with replacement when `n_patches > total valid cells`.

- valid_mask:

  Optional
  [`terra::SpatRaster`](https://rspatial.github.io/terra/reference/SpatRaster-class.html)
  of 0/1 defining which cells are eligible as patch centres.

- normalise:

  Logical – if `TRUE` (default) each channel is standardised to zero
  mean / unit standard deviation based on the raster's global
  statistics.

- seed:

  Optional integer for reproducibility.

## Value

A list of class `edaphos_tile_dataset` with slots `stack`, `patch_size`,
`n_patches`, `n_channels`, `means`, `sds`, `patch_cells` (the raster
cell indices of the `n_patches` sampled patch centres); and a
`sample(batch_size)` function that returns a `(batch_size, C, H, W)` R
array.

## Details

Patch centres are drawn uniformly within the AoI, optionally constrained
to a `valid_mask` (e.g. a land-sea mask or a biome polygon). Each patch
is a `patch_size x patch_size` window extracted from the raster; missing
values are replaced by the per-layer mean.

## Examples

``` r
# \donttest{
if (requireNamespace("terra", quietly = TRUE)) {
  data(br_cerrado, package = "edaphos")
  # br_cerrado is a complete 45 x 45 grid, so it converts straight to
  # a SpatRaster; x and y have to be the first two columns.
  cerr <- terra::rast(br_cerrado[, c("x", "y", "soc", "elev", "twi")],
                      type = "xyz", crs = "EPSG:4326")

  ds <- foundation_tile_dataset(cerr, patch_size = 8L,
                                  n_patches = 200L, seed = 1L)
  print(ds)
  # (B, C, H, W) -- channel-first, the layout torch conv layers want.
  print(dim(ds$sample(batch_size = 4L)))

  # Normalisation uses GLOBAL raster statistics computed once at
  # construction, never per-batch ones. They are the column statistics
  # of the source table -- to floating-point tolerance, not bit for
  # bit, because terra accumulates in a different order:
  print(c(ds$means[1], mean(br_cerrado$soc)))
  print(c(ds$sds[1], stats::sd(br_cerrado$soc)))
  print(isTRUE(all.equal(ds$means[1], mean(br_cerrado$soc))))    # TRUE
  print(identical(ds$means[1], mean(br_cerrado$soc)))            # FALSE

  # `seed` fixes WHICH patches the dataset owns, not which ones a
  # call draws. Two datasets built with the same seed agree on
  # patch_cells and still disagree on their batches, so seed the RNG
  # immediately before sample() when you need a reproducible batch.
  d2 <- foundation_tile_dataset(cerr, patch_size = 8L,
                                  n_patches = 200L, seed = 1L)
  print(identical(ds$patch_cells, d2$patch_cells))   # TRUE
  print(identical(ds$sample(4L), d2$sample(4L)))     # FALSE
  set.seed(99); b1 <- ds$sample(4L)
  set.seed(99); b2 <- d2$sample(4L)
  print(identical(b1, b2))                           # TRUE

  # normalise = FALSE returns raw units, which is what you want when
  # inspecting a patch and not what you want in a contrastive loss:
  # elevation in metres would swamp TWI.
  raw <- foundation_tile_dataset(cerr, patch_size = 8L,
                                   n_patches = 200L, normalise = FALSE,
                                   seed = 1L)
  set.seed(7); print(round(colMeans(raw$sample(8L)), 2))
  set.seed(7); print(round(colMeans(ds$sample(8L)),  2))

  # Patch CENTRES must sit at least patch_size %/% 2 cells from every
  # edge, so a large patch on a small grid leaves very few of them.
  # On 45 x 45 with patch_size = 40 only rows and columns 21 to 25
  # qualify -- 25 centres -- and n_patches = 200 is then drawn WITH
  # replacement. The dataset reports 200 patches and owns 25 windows.
  crowded <- foundation_tile_dataset(cerr, patch_size = 40L,
                                       n_patches = 200L, seed = 1L)
  print(crowded$n_patches)                          # 200 reported
  print(length(unique(crowded$patch_cells)))        # 25 distinct
  print(apply(terra::rowColFromCell(cerr,
                                    unique(crowded$patch_cells)),
              2, range))                            # rows/cols 21..25

  # Ask for a patch the grid cannot hold at all and it is an error,
  # not a silent shrink.
  try(foundation_tile_dataset(cerr, patch_size = 46L, n_patches = 10L))

  # A valid_mask restricts eligible centres -- here to the cells above
  # mean TWI, which is a bit over half the grid, not exactly half. It
  # is resampled onto the stack with method "near", so a coarser mask
  # is allowed.
  wet <- cerr[["twi"]] > terra::global(cerr[["twi"]], "mean")[1, 1]
  print(mean(terra::values(wet)[, 1]))   # fraction of cells kept
  dw <- foundation_tile_dataset(cerr, patch_size = 8L, n_patches = 100L,
                                  valid_mask = wet, seed = 1L)
  print(all(terra::values(wet)[dw$patch_cells, 1] > 0))

  # Only the FIRST layer decides eligibility. A gap in any other
  # channel is invisible to the sampler; those cells are imputed to
  # the channel mean instead, which after normalisation is an exact
  # zero. Put the layer with the honest coverage first.
  gappy <- cerr
  v <- terra::values(gappy[[2]]); v[1:900] <- NA   # the top 20 rows
  terra::values(gappy[[2]]) <- v
  dg <- foundation_tile_dataset(gappy, patch_size = 8L,
                                  n_patches = 200L, seed = 1L)
  print(identical(dg$patch_cells, ds$patch_cells))   # TRUE
  # Numerator and denominator, plus the gap-free control that shows
  # the zeros are imputation and not coincidence:
  set.seed(5); print(sum(dg$sample(16L)[, 2, , ] == 0))   # hundreds
  print(16L * 8L * 8L)                                    # of 1024
  set.seed(5); print(sum(ds$sample(16L)[, 2, , ] == 0))   # 0

  # batch_size is capped by n_patches, not by memory.
  try(ds$sample(batch_size = 1000L))
}
#> <edaphos_tile_dataset>
#>   stack       : 45 x 45 x 3 (rows x cols x channels)
#>   patch_size  : 8 x 8
#>   n_patches   : 200
#>   channels    : soc, elev, twi
#> [1] 4 3 8 8
#> [1] 19.50303 19.50303
#> [1] 6.510679 6.510679
#> [1] TRUE
#> [1] FALSE
#> [1] TRUE
#> [1] FALSE
#> [1] TRUE
#> , , 1
#> 
#>        [,1]    [,2]   [,3]   [,4]   [,5]   [,6]   [,7]   [,8]
#> [1,]  19.11   19.36  16.59  23.39  17.12  22.86  19.25  19.77
#> [2,] 974.28 1002.79 995.59 986.21 979.10 960.15 960.70 951.02
#> [3,]   8.94    8.43   8.84   9.79   8.17   9.43   9.09   9.82
#> 
#> , , 2
#> 
#>        [,1]   [,2]   [,3]   [,4]   [,5]   [,6]   [,7]   [,8]
#> [1,]  18.54  18.43  18.13  17.61  17.86  18.88  19.18  21.73
#> [2,] 997.01 993.49 972.64 982.60 978.09 969.96 950.38 970.02
#> [3,]   8.72   8.73   9.05   8.64   8.52   8.86   9.39   9.41
#> 
#> , , 3
#> 
#>        [,1]   [,2]    [,3]   [,4]   [,5]   [,6]   [,7]   [,8]
#> [1,]  18.41  18.82   17.64  16.69  21.08  16.85  18.08  20.05
#> [2,] 998.15 992.34 1014.19 997.28 972.02 976.74 971.07 954.68
#> [3,]   8.22   8.56    8.38   8.61   9.67   8.97   9.09   9.89
#> 
#> , , 4
#> 
#>         [,1]    [,2]    [,3]    [,4]   [,5]   [,6]   [,7]   [,8]
#> [1,]   15.97   17.26   15.02   19.61  17.55  20.04  17.42  18.26
#> [2,] 1004.55 1009.51 1006.76 1011.74 993.15 991.01 968.02 971.75
#> [3,]    7.98    7.70    7.94    8.16   8.45   9.39   9.55   9.56
#> 
#> , , 5
#> 
#>         [,1]    [,2]    [,3]    [,4]    [,5]    [,6]   [,7]   [,8]
#> [1,]   16.33   20.24   18.94   17.06   13.15   16.57  17.81  22.06
#> [2,] 1010.31 1016.09 1009.78 1003.39 1000.72 1002.54 990.05 958.74
#> [3,]    8.52    7.55    8.32    8.84    7.79    8.46   8.38   9.36
#> 
#> , , 6
#> 
#>         [,1]    [,2]    [,3]    [,4]    [,5]   [,6]   [,7]   [,8]
#> [1,]   22.55   22.81   17.37   14.86   17.38  17.42  16.56  20.68
#> [2,] 1016.21 1018.70 1026.54 1012.92 1008.94 968.00 975.25 982.05
#> [3,]    8.78    7.86    7.35    6.95    7.94   8.95   8.90   8.18
#> 
#> , , 7
#> 
#>         [,1]    [,2]    [,3]   [,4]    [,5]    [,6]    [,7]   [,8]
#> [1,]   17.48   16.89   19.13  19.99   17.35   22.99   18.90  18.91
#> [2,] 1020.98 1023.04 1014.09 993.45 1010.69 1009.38 1000.20 997.24
#> [3,]    8.44    7.46    7.51   9.29    7.60    8.04    8.74   8.47
#> 
#> , , 8
#> 
#>         [,1]    [,2]    [,3]    [,4]    [,5]   [,6]    [,7]   [,8]
#> [1,]   19.95   23.71   18.65   12.27   17.48  19.67   20.25  19.01
#> [2,] 1041.47 1033.45 1033.84 1014.85 1012.96 996.54 1009.48 985.94
#> [3,]    7.40    7.66    7.43    7.36    8.53   8.55    8.53   8.82
#> 
#> , , 1
#> 
#>       [,1]  [,2]  [,3]  [,4]  [,5]  [,6]  [,7]  [,8]
#> [1,] -0.06 -0.02 -0.45  0.60 -0.37  0.51 -0.04  0.04
#> [2,]  0.34  0.60  0.53  0.45  0.38  0.21  0.21  0.12
#> [3,] -0.35 -0.53 -0.38 -0.05 -0.62 -0.18 -0.29 -0.04
#> 
#> , , 2
#> 
#>       [,1]  [,2]  [,3]  [,4]  [,5]  [,6]  [,7]  [,8]
#> [1,] -0.15 -0.16 -0.21 -0.29 -0.25 -0.10 -0.05  0.34
#> [2,]  0.54  0.51  0.32  0.41  0.37  0.30  0.12  0.30
#> [3,] -0.42 -0.42 -0.31 -0.45 -0.50 -0.38 -0.19 -0.18
#> 
#> , , 3
#> 
#>       [,1]  [,2]  [,3]  [,4]  [,5]  [,6]  [,7]  [,8]
#> [1,] -0.17 -0.10 -0.29 -0.43  0.24 -0.41 -0.22  0.08
#> [2,]  0.55  0.50  0.70  0.55  0.32  0.36  0.31  0.16
#> [3,] -0.60 -0.48 -0.54 -0.46 -0.09 -0.33 -0.30 -0.01
#> 
#> , , 4
#> 
#>       [,1]  [,2]  [,3]  [,4]  [,5]  [,6]  [,7]  [,8]
#> [1,] -0.54 -0.35 -0.69  0.02 -0.30  0.08 -0.32 -0.19
#> [2,]  0.61  0.66  0.63  0.68  0.51  0.49  0.28  0.31
#> [3,] -0.68 -0.78 -0.70 -0.62 -0.52 -0.19 -0.13 -0.13
#> 
#> , , 5
#> 
#>       [,1]  [,2]  [,3]  [,4]  [,5]  [,6]  [,7]  [,8]
#> [1,] -0.49  0.11 -0.09 -0.38 -0.98 -0.45 -0.26  0.39
#> [2,]  0.67  0.72  0.66  0.60  0.58  0.59  0.48  0.19
#> [3,] -0.49 -0.83 -0.56 -0.38 -0.75 -0.51 -0.54 -0.20
#> 
#> , , 6
#> 
#>       [,1]  [,2]  [,3]  [,4]  [,5]  [,6]  [,7]  [,8]
#> [1,]  0.47  0.51 -0.33 -0.71 -0.33 -0.32 -0.45  0.18
#> [2,]  0.72  0.74  0.81  0.69  0.65  0.28  0.35  0.41
#> [3,] -0.40 -0.72 -0.90 -1.04 -0.70 -0.34 -0.36 -0.61
#> 
#> , , 7
#> 
#>       [,1]  [,2]  [,3]  [,4]  [,5]  [,6]  [,7]  [,8]
#> [1,] -0.31 -0.40 -0.06  0.08 -0.33  0.54 -0.09 -0.09
#> [2,]  0.76  0.78  0.70  0.51  0.67  0.66  0.57  0.55
#> [3,] -0.52 -0.87 -0.85 -0.23 -0.81 -0.66 -0.42 -0.51
#> 
#> , , 8
#> 
#>       [,1]  [,2]  [,3]  [,4]  [,5]  [,6]  [,7]  [,8]
#> [1,]  0.07  0.65 -0.13 -1.11 -0.31  0.03  0.11 -0.08
#> [2,]  0.95  0.88  0.88  0.71  0.69  0.54  0.66  0.44
#> [3,] -0.89 -0.80 -0.87 -0.90 -0.49 -0.48 -0.49 -0.39
#> 
#> [1] 200
#> [1] 25
#>      [,1] [,2]
#> [1,]   21   21
#> [2,]   25   25
#> Error : No valid cells leave enough margin for patch_size = 46.
#> [1] 0.517037
#> [1] TRUE
#> [1] TRUE
#> [1] 448
#> [1] 1024
#> [1] 0
#> Error in ds$sample(batch_size = 1000L) : 
#>   batch_size <= n_patches is not TRUE
# }
```
