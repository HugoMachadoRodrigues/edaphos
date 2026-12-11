# Getting started with edaphos

``` r

library(edaphos)
set.seed(1L)
```

## What this vignette is for

edaphos is organised around **ten research pillars**. This vignette is
the 200-line orientation tour: one minimal, self-contained example per
pillar and per cross-pillar bridge, all running on synthetic
Cerrado-like data that ships with the package.

Every function called here runs offline in seconds. For the full
treatment of each pillar – real WoSIS datasets, MCMC diagnostics,
head-to-head benchmarks – see the per-pillar vignettes in the sidebar.

## A shared toy dataset

A 60-profile synthetic data frame with pedological covariates and
topsoil soil-organic-carbon (SOC) as the regression target. Every pillar
below consumes this same object.

``` r

n <- 60L
dat <- data.frame(
  lon   = runif(n, -50, -48),
  lat   = runif(n, -16, -14),
  map   = runif(n, 900, 1500),   # mean annual precipitation
  mat   = runif(n, 21, 27),      # mean annual temperature
  clay  = runif(n, 10, 50),
  sand  = runif(n, 20, 70),
  trees = runif(n, 0, 50)
)
dat$soc <- with(dat,
  8 + 0.02 * map + 0.10 * clay - 0.15 * trees + rnorm(n, 0, 2))
head(dat)
#>         lon       lat      map      mat     clay     sand     trees      soc
#> 1 -49.46898 -14.17425 1495.103 22.76238 22.25773 53.68561  5.455048 38.98083
#> 2 -49.25575 -15.41279 1197.356 22.14756 33.13416 24.74289 16.663899 33.60234
#> 3 -48.85429 -15.08187 1190.610 26.31871 46.41481 44.62981 41.870828 29.37256
#> 4 -48.18358 -15.33521 1004.065 24.02004 15.70416 43.07759 13.842492 24.83493
#> 5 -49.59664 -14.69826 1352.893 26.26235 26.60191 38.76083 29.351757 35.29095
#> 6 -48.20322 -15.48397 1172.337 22.13516 18.43703 69.55496 41.836613 30.05445
```

Train / test split we will reuse throughout:

``` r

tr_ix <- sample.int(n, 45L)
tr    <- dat[tr_ix,  ]
te    <- dat[-tr_ix, ]
cov_cols <- c("map", "mat", "clay", "sand", "trees")
```

## Pillar 1 – Causal AI with backdoor adjustment

A pedogenetic DAG names the direct causes of SOC;
[`benchmark_fit_p1_causal()`](https://hugomachadorodrigues.github.io/edaphos/reference/benchmark_fit_p1_causal.md)
then runs a bootstrap OLS restricted to the covariates that are parents
of the outcome node (`soc_topsoil_gkg`) and produces a predictive
posterior. With `dag = NULL`, or without the `dagitty` package, no
selection happens and every covariate is used.

``` r

dag <- if (requireNamespace("dagitty", quietly = TRUE))
  dagitty::dagitty("dag { mat ; sand ; mat -> trees ;
                          map -> soc_topsoil_gkg ; clay -> soc_topsoil_gkg ;
                          trees -> soc_topsoil_gkg }")
post_p1 <- benchmark_fit_p1_causal(tr, te, cov_cols,
                                       dag = dag, n_boot = 100L)
uncertainty_calibrate(post_p1, truth = te$soc)$crps
#> [1] 1.239079
```

## Pillar 2 – Physics-Informed profile ODE

The pedogenetic ODE `dy/dz = -lambda0 exp(-mu z) (y - y_inf)` is fit to
a single pedon’s SOC profile with
[`piml_profile_fit()`](https://hugomachadorodrigues.github.io/edaphos/reference/piml_profile_fit.md).

``` r

depths <- c(5, 15, 30, 60, 100)
values <- c(25, 18, 12, 8, 6.5)
ode_fit <- piml_profile_fit(depths, values)
ode_fit$params
#> $lambda0
#>  log_kappa 
#> 0.05004378 
#> 
#> $mu
#>      log_mu 
#> 0.006045496 
#> 
#> $y_inf
#> log_y_asym 
#>   5.956281 
#> 
#> $y0
#>   log_y0 
#> 30.36438 
#> 
#> $kappa
#> log_kappa 
#>  8.277862 
#> 
#> $y_asym
#> log_y_asym 
#>   5.962483
```

## Pillar 3 – Temporal 4D cube (ConvLSTM)

``` r

# Skipped in the getting-started tour -- ConvLSTM training needs
# a temporal raster stack, covered in `pillar3-4d-soc.Rmd`.
```

## Pillar 4 – Foundation models (SimCLR / MoCo)

``` r

# Pre-trained MoCo weights live on Zenodo and are pulled by
# `foundation_weights_load()`; see `pillar4-simclr-embeddings.Rmd`.
```

## Pillar 5 – Active Learning

A hybrid uncertainty + diversity acquisition function selects the next 3
profiles to sample from a pool of candidates.

``` r

al_mod <- al_fit(labeled    = tr,
                   target     = "soc",
                   covariates = cov_cols,
                   coords     = c("lon", "lat"),
                   num.trees  = 200L)
pool <- dat[sample.int(n, 20L), c(cov_cols, "lon", "lat")]
picks <- al_query(al_mod, pool, n = 3L, strategy = "hybrid")
picks
#> [1]  9  6 10
```

## Pillar 6 – Quantum KRR

A 4-qubit ZZFeatureMap kernel ridge regression (one qubit per principal
component, `n_pcs = 4L`) trained on the PCA of the covariates, with a
bootstrap-ensemble posterior.

``` r

post_p6 <- benchmark_fit_p6_quantum(tr, te, cov_cols,
                                         n_pcs = 4L, reps = 1L,
                                         n_boot = 5L, lambda = 0.5)
uncertainty_calibrate(post_p6, truth = te$soc)$crps
#> [1] 3.140009
```

## Pillar 7 – Bayesian Hierarchical Spatial

``` r

fit7 <- bhs_fit(tr, soc ~ map + mat + clay + sand + trees,
                  coords = c("lon", "lat"),
                  nmcmc = 200L, burn = 100L,
                  phi_range = c(0.1, 5), verbose = FALSE)
#> Warning: bhs_fit(): the profile-MLE of phi (5) is at the upper end of phi_range
#> = c(0.1, 5), supplied. Widen phi_range and refit; the spatial variance fraction
#> is not trustworthy until phi is interior. phi is a rate (1/distance) in the
#> units of `coords`.
pr7 <- predict(fit7, te, n_draws = 80L)
head(pr7[, c("mean", "sd")])
#>       mean       sd
#> 1 29.68250 2.083006
#> 2 33.67515 1.945974
#> 3 25.35889 2.493003
#> 4 26.45289 2.270333
#> 5 34.10626 1.807740
#> 6 31.68502 2.007524
```

## Pillar 8 – Neural operators

``` r

depth_grid <- seq(5, 120, length.out = 8L)
targets   <- t(apply(tr[, cov_cols], 1L, function(r)
  10 + 5 * r[1] + 2 * runif(length(depth_grid))))
no_fit <- no_deeponet_fit(depth_grid, targets,
                              as.matrix(tr[, cov_cols]),
                              epochs = 50L, seed = 1L)
#> [no_deeponet_fit] backend = 'r' freezes the branch/trunk hidden layers and trains a random-feature readout; use backend = 'torch' (the default when libtorch is present) to train the full DeepONet.
no_pred <- predict(no_fit, as.matrix(te[, cov_cols]))
dim(no_pred)
#> [1] 15  8
```

## Pillar 9 – Diffusion models

A conditional DDPM trained on synthetic 6x6 patches;
[`dm_sample()`](https://hugomachadorodrigues.github.io/edaphos/reference/dm_sample.md)
draws 4 posterior maps.

``` r

patches <- array(rnorm(16L * 6L * 6L), dim = c(16L, 6L, 6L))
dm <- dm_fit(patches, T = 8L, epochs = 10L,
               hidden = 8L, lr = 0.05, seed = 1L)
#> [dm_fit] backend = 'r' is a reference sampler whose draws are over-dispersed and spatially incoherent (not calibrated to the field's spatial statistics); use backend = 'torch' (the default when libtorch is present) for coherent samples.
samps <- dm_sample(dm, n_samples = 4L, seed = 1L)
dim(samps)
#> [1] 4 6 6
```

## Pillar 10 – Graph Attention Network

A k-NN co-location graph on (lon, lat) with covariates as node features,
fit via
[`gnn_fit()`](https://hugomachadorodrigues.github.io/edaphos/reference/gnn_fit.md).

``` r

g <- gnn_build_graph(dat, k = 5L, feature_cols = cov_cols)
gat <- gnn_fit(g, targets = dat$soc,
                 hidden = 8L, n_heads = 2L, n_layers = 1L,
                 epochs = 30L, lr = 0.03, seed = 1L)
gat$history[c(1, 30)]
#> [1] 0.1830076 0.1183967
```

## Cross-pillar bridges

The **bridges** compose two pillars into a single API. Here we show a
representative pair per cluster.

### P10 x P1 – GAT embeddings as causal nuisance

``` r

# Requires `bnlearn`; run when that Suggests dependency is installed.
feat_df <- dat[, c(cov_cols, "soc")]
kg <- gnn_causal_discovery(gat, feat_df, method = "hc",
                              n_emb_cols = 3L, seed = 1L)
head(kg$edges_feature_only)
```

### P7 x P5 – Thompson-sampling AL

Posterior-sampling active learning over the BHS fit.

``` r

pool_df <- dat[1:8, c(cov_cols, "lon", "lat")]
q <- al_query_bhs(fit7, pool_df, n_select = 3L, n_draws = 50L)
q
#> <edaphos_al_bhs_query>  (Pillar 7 x Pillar 5)
#>   pool size : 8
#>   n_draws   : 50   n_select: 3
#>   top candidates by avg posterior variance:
#>   pool_index posterior_var posterior_sd
#> 7          7      3.810010     1.951925
#> 3          3      3.730268     1.931390
#> 1          1      3.224361     1.795651
```

## Head-to-head: unified uncertainty scoring

Every method that produces an `edaphos_posterior` object (seven of the
ten pillars carry an
[`as_edaphos_posterior()`](https://hugomachadorodrigues.github.io/edaphos/reference/as_edaphos_posterior.md)
method) can be scored side-by-side through
[`uncertainty_calibrate()`](https://hugomachadorodrigues.github.io/edaphos/reference/uncertainty_calibrate.md).
Here, the two point regressions fitted above:

``` r

crps <- c(
  P1_Causal   = uncertainty_calibrate(post_p1, te$soc)$crps,
  P6_Quantum  = uncertainty_calibrate(post_p6, te$soc)$crps
)
crps
#>  P1_Causal P6_Quantum 
#>   1.239079   3.140009
```

For the full 1 095-profile WoSIS Cerrado benchmark comparing all six
“static point regression” methods, load
`inst/extdata/benchmark_wosis_6pillar.rds` and inspect `cv_aggregate`
(vignette: `edaphos-paper.Rmd`).

## From a fitted model to a map

Everything above predicts at points. A soil map needs a prediction, and
its uncertainty, at every cell of a covariate raster.
[`edaphos_map()`](https://hugomachadorodrigues.github.io/edaphos/reference/edaphos_map.md)
does that for any of the supported models: it takes the fitted model and
a `terra` raster whose layer names match the covariates, and returns a
raster with `mean`, `sd` and quantile layers. Given an `sf` object or a
data frame, it returns the same kind of object.

`br_cerrado` is a **synthetic** 45 × 45 grid of covariates near
Brasília, shipped with the package so this runs offline. We pretend 80
cells were sampled, fit the Pillar 7 spatial model to them, and map the
whole grid.

``` r

data(br_cerrado)
samp <- br_cerrado[sample(nrow(br_cerrado), 80L), ]
fit_map <- bhs_fit(samp, soc ~ elev + slope + twi + map_mm + ndvi,
                   coords = c("x", "y"), nmcmc = 600L, seed = 1L)

covs <- terra::rast(br_cerrado[, c("x", "y", "elev", "slope", "twi",
                                   "map_mm", "ndvi")],
                    type = "xyz", crs = "EPSG:4326")
soc_map <- edaphos_map(fit_map, covs, n_draws = 200L)
soc_map
#> class       : SpatRaster
#> size        : 45, 45, 5  (nrow, ncol, nlyr)
#> resolution  : 0.007954545, 0.006818182  (x, y)
#> extent      : -47.95398, -47.59602, -16.00341, -15.69659  (xmin, xmax, ymin, ymax)
#> coord. ref. : lon/lat WGS 84 (EPSG:4326)
#> source(s)   : memory
#> names       :     mean,       sd,        q5,       q50,      q95
#> min values  : 5.428224, 1.676348, -0.610223,   5.34581, 9.561479
#> max values  : 38.08641, 4.292083, 32.781907, 38.241181, 43.22998
terra::plot(soc_map[[c("mean", "sd")]],
            main = c("SOC, posterior mean (g/kg)", "posterior sd (g/kg)"))
```

![](getting-started_files/figure-html/map-1.png)

The uncertainty comes from the model itself: for Pillar 7 it is the
posterior predictive, kriging variance included, so `sd` drops at the
sampled cells. Here it drops only there: the fitted spatial range is
shorter than the spacing between samples
([`bhs_fit()`](https://hugomachadorodrigues.github.io/edaphos/reference/bhs_fit.md)
warns about this), so a sample says nothing about the cell beside it.
Because the grid is synthetic, the true SOC is known, and we can check
how often the 90% interval (`q5` to `q95`) contains it, at the cells
that were not sampled:

``` r

out <- edaphos_map(fit_map, br_cerrado, n_draws = 200L)
unsampled <- !(seq_len(nrow(br_cerrado)) %in% as.integer(rownames(samp)))
cover90 <- mean(br_cerrado$soc[unsampled] >= out$q5[unsampled] &
               br_cerrado$soc[unsampled] <= out$q95[unsampled])
cover90
#> [1] 0.7953728
```

Here 80% of the unsampled cells fall inside their 90% interval. The
shortfall is the model’s, not the map’s: the synthetic SOC
(`data-raw/prepare_br_cerrado.R`) has noise that grows with slope and an
interaction between covariates, and the model above assumes neither, so
its intervals are too narrow where the noise is largest. On real data
the truth is not known everywhere, so run this check on held-out samples
before publishing a map.

Write the map to disk with `terra::writeRaster(soc_map, "soc.tif")`.

## Next steps

- **Per-pillar deep dives** – the other vignettes, at least one per
  pillar plus case studies, cover the full feature surface
  (`browseVignettes("edaphos")`).
- **[`?edaphos`](https://hugomachadorodrigues.github.io/edaphos/reference/edaphos-package.md)**
  – package-level help page with the complete function index.
- **Cross-pillar bridges** – see `pillar1-pillar4-iv.Rmd` (foundation
  embeddings as instruments) and `pillar4-pillar6-quantum.Rmd` (a
  quantum kernel over embeddings); `causal-discovery-trio.Rmd` compares
  expert, LLM and data-driven DAGs; `bridges.Rmd` walks through the
  other eleven bridge functions, one small example each.

## Citation

Please cite edaphos as:

> Rodrigues, H. (2026). *edaphos: Digital Soil Mapping with Causal,
> Physics-Informed and Generative Methods.* R package version 2.1.0.
> <https://github.com/HugoMachadoRodrigues/edaphos>
