# Bridges between pillars

``` r

library(edaphos)
data(br_cerrado)
```

## What a bridge is

Each pillar of edaphos answers its own question. A *bridge* is a
function that takes the fitted object of one pillar and uses it to
answer a question of another: which site to sample next, which
constraint a forecast should respect, which variables to condition on in
a causal search. Two of them have vignettes of their own,
`pillar1-pillar4-iv` (foundation embeddings as instruments) and
`pillar4-pillar6-quantum` (a quantum kernel over embeddings). This
vignette covers the other eleven functions:

| Bridge | Pillars | Question it answers |
|:---|:---|:---|
| [`al_query_neural_operator()`](https://hugomachadorodrigues.github.io/edaphos/reference/al_query_neural_operator.md) | 8 × 5 | Where do the neural operator and the pedogenetic ODE disagree most? |
| [`al_query_diffusion()`](https://hugomachadorodrigues.github.io/edaphos/reference/al_query_diffusion.md) | 9 × 5 | Where is the diffusion model’s map most uncertain? |
| [`al_query_bhs()`](https://hugomachadorodrigues.github.io/edaphos/reference/al_query_bhs.md) | 7 × 5 | Where is the Bayesian hierarchical model’s predictive variance highest? |
| [`temporal_piml_loss()`](https://hugomachadorodrigues.github.io/edaphos/reference/temporal_piml_loss.md) | 2 × 3 | Does a forecast cube respect the ODE’s kinetics? |
| [`qf_krr_on_gat_embeddings()`](https://hugomachadorodrigues.github.io/edaphos/reference/qf_krr_on_gat_embeddings.md) | 6 × 10 | Can a quantum kernel regress on graph-attention embeddings? |
| [`causal_effect_time_varying()`](https://hugomachadorodrigues.github.io/edaphos/reference/causal_effect_time_varying.md) | 1 × 3 | Does a causal effect change over time? |
| [`causal_effect_trend_test()`](https://hugomachadorodrigues.github.io/edaphos/reference/causal_effect_trend_test.md) | 1 × 3 | Is that change a monotone trend? |
| [`causal_4d_plot()`](https://hugomachadorodrigues.github.io/edaphos/reference/causal_4d_plot.md) | 1 × 3 | Plot of the same trajectory |
| [`piml_quantum_kernel()`](https://hugomachadorodrigues.github.io/edaphos/reference/piml_quantum_kernel.md) | 2 × 6 | A quantum kernel that also sees ODE residuals |
| [`piml_qkrr_fit()`](https://hugomachadorodrigues.github.io/edaphos/reference/piml_qkrr_fit.md) | 2 × 6 | Kernel ridge regression on that kernel |
| [`gnn_causal_discovery()`](https://hugomachadorodrigues.github.io/edaphos/reference/gnn_causal_discovery.md) | 10 × 1 | Structure learning with graph embeddings as spatial conditioners |

Every example below is small and runs on simulated data or on
`br_cerrado`, whose `soc` and `ndvi` columns are synthetic. They show
how the hand-off works, not a soil result. Several bridges have a
limitation that the example makes visible; it is stated next to the
output, because a bridge that runs is not yet a bridge that helps. The
help page of each function goes further.

All fits are pinned to the pure-R backends, so nothing here needs
`torch` or Python and the output is the same on every machine.

## Pillar 8 × Pillar 5: neural-operator disagreement

A neural operator (Pillar 8) predicts a whole depth profile from site
covariates; the pedogenetic ODE (Pillar 2) predicts a profile from
kinetics. Where the two disagree, relative to the operator’s own spread
under small covariate perturbations, a new pedon is most informative.
[`al_query_neural_operator()`](https://hugomachadorodrigues.github.io/edaphos/reference/al_query_neural_operator.md)
turns that disagreement into an active-learning score (Pillar 5).

`br_cerrado` is a surface grid, so each pixel is expanded into a
synthetic exponential profile whose decay rate depends on its TWI.

``` r

set.seed(11)
sub  <- br_cerrado[sample(nrow(br_cerrado), 90L), ]
zz   <- c(5, 15, 30, 60, 100)
covs <- c("elev", "slope", "twi", "map_mm", "ndvi")
Xc   <- scale(as.matrix(sub[, covs]))
rate <- 0.015 + 0.0015 * as.numeric(scale(sub$twi))
prof <- t(vapply(seq_len(nrow(sub)), function(i)
  4 + (sub$soc[i] - 4) * exp(-rate[i] * zz), numeric(5L)))
tr <- 1:60; po <- 61:90

no  <- no_deeponet_fit(zz, prof[tr, ], Xc[tr, ], branch_hidden = 12L,
                       trunk_hidden = 12L, output_dim = 6L,
                       epochs = 300L, lr = 0.02, seed = 1L, backend = "r")
ode <- piml_profile_fit(zz, colMeans(prof[tr, ]))

q_no <- al_query_neural_operator(no, ode, Xc[po, ], pool_depths = zz,
                                 n_select = 5L, n_pert = 20L, seed = 1L)
q_no
#> <edaphos_al_neural_operator_query>  (Pillar 8 x Pillar 5)
#>   pool size : 30
#>   n_select  : 5
#>   top candidates (NO vs ODE disagreement, normalised):
#>      pool_index    score no_ode_disagreement no_uncertainty_sd
#> 1265         10 51.81502            5.089076        0.09821623
#> 1953          9 29.11624            4.921663        0.16903496
#> 1949          6 24.06964            4.135874        0.17182951
#> 1286         19 23.15280            4.229985        0.18269863
#> 86            3 22.75024            3.499572        0.15382574
```

`n_select` only sets how many rows the print method shows; the returned
frame holds the whole pool (30 rows). The ODE contributes one curve for
the whole pool, because
[`predict()`](https://rdrr.io/r/stats/predict.html) on a
[`piml_profile_fit()`](https://hugomachadorodrigues.github.io/edaphos/reference/piml_profile_fit.md)
is a function of depth alone, so the disagreement is in effect the
operator’s distance from the regional mean profile.

## Pillar 9 × Pillar 5: diffusion-posterior uncertainty

A diffusion model (Pillar 9) generates whole map patches. Drawing many
of them and taking the per-cell standard deviation gives an uncertainty
map, and
[`al_query_diffusion()`](https://hugomachadorodrigues.github.io/edaphos/reference/al_query_diffusion.md)
ranks cells by it.

``` r

soc_grid <- matrix(br_cerrado$soc, 45L, 45L)
stack <- array(0, c(25L, 9L, 9L))
k <- 0L
for (i in 0:4) for (j in 0:4) {
  k <- k + 1L
  stack[k, , ] <- soc_grid[(i * 9L + 1L):(i * 9L + 9L),
                           (j * 9L + 1L):(j * 9L + 9L)]
}
dm <- dm_fit(stack, n_steps = 40L, epochs = 200L, hidden = 24L,
             lr = 0.01, seed = 1L, backend = "r")
q_dm <- al_query_diffusion(dm, n_samples = 16L, n_select = 8L, seed = 1L)
q_dm
#> <edaphos_al_diffusion_query>  (Pillar 9 x Pillar 5)
#>   pool size : 81
#>   combine   : sd
#>   top-8 cells:
#>    row col posterior_mean posterior_sd    score
#> 29   2   4       18.84420     24.48650 24.48650
#> 69   6   8       24.79846     23.33976 23.33976
#> 33   6   4       12.79572     22.92125 22.92125
#> 24   6   3       20.74453     22.60002 22.60002
#> 31   4   4       16.93331     22.14337 22.14337
#> 49   4   6       13.54385     21.96488 21.96488
#> 14   5   2       21.88096     21.65317 21.65317
#> 63   9   7       22.24724     21.60520 21.60520
```

Check the width of the draws against the variability of the patches they
model before reading the ranking:

``` r

emp_sd <- apply(stack, c(2L, 3L), sd)
c(posterior_sd = mean(q_dm$posterior_sd), data_sd = mean(emp_sd))
#> posterior_sd      data_sd 
#>    19.312258     6.478365
q_dm2 <- al_query_diffusion(dm, n_samples = 16L, n_select = 8L, seed = 2L)
a <- q_dm[order(q_dm$row, q_dm$col), ]
b <- q_dm2[order(q_dm2$row, q_dm2$col), ]
cor(a$posterior_sd, b$posterior_sd)   # same model, another seed
#> [1] 0.06958497
```

The pure-R denoiser trains a readout over frozen random features, and on
this small stack its samples are wider than the patches. When the
standard-deviation map changes this much between seeds, most of it is
sampler noise; raise `n_samples`, or use the torch backend, before
acting on the ranking.

## Pillar 7 × Pillar 5: Bayesian hierarchical variance

The Bayesian hierarchical model (Pillar 7) carries a spatial Gaussian
process, so its predictive variance falls near measured sites.
[`al_query_bhs()`](https://hugomachadorodrigues.github.io/edaphos/reference/al_query_bhs.md)
averages that variance over posterior draws and ranks candidates by it.

``` r

gx <- sort(unique(br_cerrado$x)); gy <- sort(unique(br_cerrado$y))
blk <- br_cerrado[br_cerrado$x %in% gx[1:15] & br_cerrado$y %in% gy[1:15], ]
names(blk)[names(blk) == "x"] <- "lon"
names(blk)[names(blk) == "y"] <- "lat"
set.seed(4)
idx  <- sort(sample(nrow(blk), 150L))
trn  <- blk[idx, ]; pool <- blk[-idx, ]

bh <- bhs_fit(trn, soc ~ elev + twi + map_mm, coords = c("lon", "lat"),
              backend = "gibbs", nmcmc = 600L, burn = 300L,
              phi_range = c(0.1, 500), seed = 1L)
set.seed(7)            # al_query_bhs() samples draws from the ambient RNG
q_bh <- al_query_bhs(bh, pool, n_select = 5L, n_draws = 50L)
q_bh
#> <edaphos_al_bhs_query>  (Pillar 7 x Pillar 5)
#>   pool size : 75
#>   n_draws   : 50   n_select: 5
#>   top candidates by avg posterior variance:
#>     pool_index posterior_var posterior_sd
#> 276         31      29.91711     5.469654
#> 549         63      29.91651     5.469599
#> 15           3      29.88958     5.467136
#> 330         43      29.88881     5.467066
#> 645         75      29.88445     5.466667
c(range_deg = 1 / bh$phi_hat, grid_step = gx[2L] - gx[1L])
#>   range_deg   grid_step 
#> 0.002590180 0.007954545
```

Read the ranking against the last line. When the estimated correlation
range is shorter than the grid step, no candidate borrows from its
neighbours and every predictive variance sits near σ² + τ², the variance
at a site the model knows nothing about. The ranking that remains
reflects distance to the nearest measurement, and the covariates in
`pool` do not enter it.

## Pillar 2 × Pillar 3: a kinetics penalty for forecasts

A forecast cube from Pillar 3 should not let carbon change faster than
the kinetics fitted in Pillar 2 allow.
[`temporal_piml_loss()`](https://hugomachadorodrigues.github.io/edaphos/reference/temporal_piml_loss.md)
turns an ODE fit into a penalty on the per-step change of a (time, row,
col) cube.

``` r

ode1 <- piml_profile_fit(c(5, 15, 30, 60, 100), c(27.6, 21.2, 15.4, 10.1, 7.8))
pl   <- temporal_piml_loss(ode1, weight = 0.1)

set.seed(2)
y0 <- matrix(runif(16, 15, 30), 4L, 4L)
obey <- walk <- array(0, c(6L, 4L, 4L))
obey[1L, , ] <- walk[1L, , ] <- y0
for (t in 2:6) {
  obey[t, , ] <- obey[t - 1L, , ] -
    ode1$params$lambda0 * (obey[t - 1L, , ] - predict(ode1, Inf))
  walk[t, , ] <- walk[t - 1L, , ] + rnorm(16)
}
c(kinetic = pl(obey, obey, NULL), random_walk = pl(walk, walk, NULL))
#>      kinetic  random_walk 
#> 1.027522e-31 1.725296e-01
```

A cube that follows the kinetics costs nothing; a random walk does not.
Two cautions. `lambda0` is a rate per centimetre of depth and the
penalty applies it per time step, so rescale it to the cube’s step
before reading the term as physics. And
[`temporal_convlstm_fit()`](https://hugomachadorodrigues.github.io/edaphos/reference/temporal_convlstm_fit.md)
does not take this closure: use it in a training loop of your own or as
a diagnostic on a predicted cube.

## Pillar 6 × Pillar 10: quantum kernel on graph embeddings

A graph attention network (Pillar 10) learns node embeddings that
summarise each site’s neighbourhood.
[`qf_krr_on_gat_embeddings()`](https://hugomachadorodrigues.github.io/edaphos/reference/qf_krr_on_gat_embeddings.md)
reduces them by PCA and fits quantum kernel ridge regression (Pillar 6)
on the result.

``` r

set.seed(1)
sg <- br_cerrado[sample(nrow(br_cerrado), 150L), ]
names(sg)[names(sg) == "x"] <- "lon"
names(sg)[names(sg) == "y"] <- "lat"
g <- gnn_build_graph(sg, k = 6L, feature_cols = covs)

tr_g <- 1:100; te_g <- 101:150
y_obs <- sg$soc; y_obs[te_g] <- NA
gat <- gnn_fit(g, y_obs, hidden = 8L, n_heads = 2L, n_layers = 1L,
               epochs = 40L, seed = 1L)

qk <- qf_krr_on_gat_embeddings(gat, sg$soc, n_pcs = 5L, reps = 1L,
                               lambda = 0.5)
c(nodes = nrow(gat$emb), gat_trained_on = gat$n_train,
  krr_trained_on = qk$n_train)
#>          nodes gat_trained_on krr_trained_on 
#>            150            100            150
```

The bridge needs one response per node and fits the kernel on all of
them, including the 50 nodes the GAT never saw, so any score computed on
those nodes from `qk` is in-sample. The held-out comparison refits on
the training nodes only:

``` r

qk_tr <- qf_krr_fit(gat$emb[tr_g, ], sg$soc[tr_g], n_pcs = 5L,
                    reps = 1L, lambda = 0.5)
p_te  <- predict(qk_tr, gat$emb[te_g, ])
rm_g <- c(gat        = edaphos_rmse(sg$soc[te_g], predict(gat)[te_g]),
          qf_krr     = edaphos_rmse(sg$soc[te_g], p_te),
          train_mean = edaphos_rmse(sg$soc[te_g],
                                    rep(mean(sg$soc[tr_g]), length(te_g))))
rm_g
#>        gat     qf_krr train_mean 
#>   4.740551   6.526315   6.271455
round(qk$reduction$variance_explained, 3)
#>   PC1   PC2   PC3   PC4   PC5 
#> 0.622 0.324 0.040 0.013 0.002
```

On these held-out nodes the quantum KRR on the embeddings does not beat
the training mean, and does not beat the GAT whose embeddings it uses.
The last line shows how much of the embedding’s variance each principal
component, and so each qubit, carries: the first two hold 95%.

## Pillar 1 × Pillar 3: a causal effect that changes in time

Pillar 1 estimates a causal effect with backdoor adjustment; Pillar 3
works with time series.
[`causal_effect_time_varying()`](https://hugomachadorodrigues.github.io/edaphos/reference/causal_effect_time_varying.md)
repeats the adjusted estimate in sliding windows to give a trajectory
β(t),
[`causal_effect_trend_test()`](https://hugomachadorodrigues.github.io/edaphos/reference/causal_effect_trend_test.md)
applies a Mann-Kendall test to it, and
[`causal_4d_plot()`](https://hugomachadorodrigues.github.io/edaphos/reference/causal_4d_plot.md)
draws it. The panel below is simulated: elevation confounds a rainfall
anomaly and topsoil carbon, and the true effect of the anomaly decays
over 36 time slices.

``` r

set.seed(11)
panel <- expand.grid(site = 1:10, t = 1:36)
elev  <- runif(10, 400, 1100)
panel$elev     <- elev[panel$site]
panel$map_anom <- -0.10 * (panel$elev - 750) + rnorm(nrow(panel), 0, 60)
panel$soc      <- 22 + 0.006 * panel$elev +
  (0.022 - 0.0006 * panel$t) * panel$map_anom + rnorm(nrow(panel), 0, 0.8)

dag <- dagitty::dagitty("dag { elev -> map_anom; elev -> soc; map_anom -> soc }")
bt <- causal_effect_time_varying(panel, dag, exposure = "map_anom",
                                 outcome = "soc", window = 6L, step = 6L,
                                 B = 100L, seed = 42)
bt
#> <edaphos_causal_4d>  (Pillar 1 x Pillar 3 bridge)
#>   target effect : map_anom -> soc
#>   adjustment    : elev
#>   window / step : 6 / 6
#>   n windows     : 6
#>   beta_hat mean : 0.0101 (range [0.0026, 0.0163])
#>   Mann-Kendall  : S=-15, tau=-1, p=0.00853, trend=decreasing
causal_effect_trend_test(bt)
#> $S
#> [1] -15
#> 
#> $tau
#> [1] -1
#> 
#> $p_value
#> [1] 0.00853492
#> 
#> $trend_direction
#> [1] "decreasing"
#> 
#> $z
#> [1] -2.630142
#> 
#> $n
#> [1] 6
```

The adjustment set (`elev`) is derived from the DAG. Here
`step = window`, so the windows do not overlap; the Mann-Kendall normal
approximation assumes independent windows, and with overlapping windows
its p-value is too small. With fewer than four finite windows the test
returns `p_value = NA` and direction `"none"`, which is silence rather
than evidence of a stable effect. A finer, overlapping trajectory is
fine for a picture:

``` r

bt_fine <- causal_effect_time_varying(panel, dag, "map_anom", "soc",
                                      window = 12L, step = 3L,
                                      B = 100L, seed = 42)
causal_4d_plot(bt_fine)
```

![](bridges_files/figure-html/causal-4d-plot-1.png)

The plot’s subtitle is a trend test on the overlapping windows drawn, so
read it as a label for the curve, not as an independent test. Dropping
the confounder (`adjustment = character(0)`) shifts the whole trajectory
while keeping its shape, so a declining β(t) on its own is no evidence
that the backdoor was closed.

## Pillar 2 × Pillar 6: a physics-informed quantum kernel

[`piml_quantum_kernel()`](https://hugomachadorodrigues.github.io/edaphos/reference/piml_quantum_kernel.md)
mixes the Pillar 6 ZZFeatureMap kernel on the covariates with a Gaussian
kernel on the residuals from a Pillar 2 ODE, so that sites whose
observations depart from the kinetics in the same way count as similar.
[`piml_qkrr_fit()`](https://hugomachadorodrigues.github.io/edaphos/reference/piml_qkrr_fit.md)
solves kernel ridge regression on that mixture. The residuals need
observations at several depths, so each `br_cerrado` site is again
extended downward with a synthetic profile.

``` r

set.seed(4)
sit <- br_cerrado[sample(nrow(br_cerrado), 16L), ]
zh  <- c(5, 15, 30, 60, 100)
gr  <- expand.grid(h = seq_along(zh), s = seq_len(16L))
z   <- zh[gr$h]
lam <- 0.010 + 0.030 * (1 - (sit$twi - min(sit$twi)) / diff(range(sit$twi)))
soc <- 6 + (sit$soc[gr$s] - 6) * exp(-lam[gr$s] * z) + rnorm(80L, sd = 1)
Xa  <- quantum_scale(cbind(twi = sit$twi[gr$s], ndvi = sit$ndvi[gr$s],
                           elev = sit$elev[gr$s], depth = z))

set.seed(5)
tr_p <- sample(80L, 55L); te_p <- setdiff(seq_len(80L), tr_p)
mean_prof <- vapply(zh, function(d) mean(soc[tr_p][z[tr_p] == d]), 0)
ref <- piml_profile_fit(zh, mean_prof)

K <- piml_quantum_kernel(Xa[tr_p, ], soc[tr_p], depths = z[tr_p],
                         ode_fit = ref, alpha = 0.7)
c(n = nrow(K), min_eigen = min(eigen(unclass(K), symmetric = TRUE,
                                     only.values = TRUE)$values))
#>          n  min_eigen 
#> 55.0000000  0.1043693

pq <- piml_qkrr_fit(Xa[tr_p, ], soc[tr_p], z[tr_p], ref,
                    alpha = 0.7, lambda = 0.1)
rm_p <- c(pi_qkrr    = edaphos_rmse(soc[te_p], predict(pq, Xa[te_p, ],
                                                    newdepths = z[te_p])),
          ode_only   = edaphos_rmse(soc[te_p],
                                    predict(ref, newdepths = z[te_p])),
          train_mean = edaphos_rmse(soc[te_p],
                                    rep(mean(soc[tr_p]), length(te_p))))
rm_p
#>    pi_qkrr   ode_only train_mean 
#>   5.709755   3.476389   4.791895
```

At prediction time the test residual is unknown, so the physics half of
the kernel sees no new information about the test site. On these 25
held-out horizons the bridge does not beat the reference ODE on its own
and does not beat the training mean; compare it with both before using
it. If every site is sampled at a single depth, the ODE prediction is a
single number and the residual kernel becomes a kernel on the response
itself.

## Pillar 10 × Pillar 1: graph embeddings as spatial conditioners

Structure learning (Pillar 1) assumes the rows are independent;
neighbouring soil sites are not.
[`gnn_causal_discovery()`](https://hugomachadorodrigues.github.io/edaphos/reference/gnn_causal_discovery.md)
adds GAT embeddings (Pillar 10) to the variables as extra nodes, so that
spatial dependence can be absorbed by them instead of appearing as
spurious arcs between the covariates. Arcs from a covariate into an
embedding node are always blacklisted.

``` r

gat_all <- gnn_fit(g, sg$soc, hidden = 8L, n_heads = 2L, n_layers = 1L,
                   epochs = 40L, seed = 1L)
feats <- sg[, c(covs, "soc")]
kg <- gnn_causal_discovery(gat_all, feats, method = "hc",
                           n_emb_cols = 4L, seed = 1L)
c(vertices = igraph::vcount(kg$graph), arcs = igraph::ecount(kg$graph),
  feature_only_arcs = nrow(kg$edges_feature_only))
#>          vertices              arcs feature_only_arcs 
#>                10                23                 6
kg$edges_feature_only
#>      [,1]    [,2]    
#> [1,] "elev"  "twi"   
#> [2,] "ndvi"  "soc"   
#> [3,] "slope" "ndvi"  
#> [4,] "twi"   "ndvi"  
#> [5,] "slope" "soc"   
#> [6,] "elev"  "map_mm"
```

`kg$graph` is the full augmented DAG, embedding nodes included, and so
is anything that reads it downstream, such as backdoor adjustment. The
arcs among your own variables are in `kg$edges_feature_only`.

## What to take from this

The bridges compose fitted objects; they do not make either pillar
better than it is. Each section above has a check that says whether the
composition adds anything on the data at hand: seed stability for the
diffusion ranking, correlation range against sampling interval for the
BHS ranking, a held-out refit for the quantum-on-GAT regression, the ODE
alone for the physics-informed kernel, and non-overlapping windows for
the trend test. Run that check before reporting a bridge’s output.

For the pillars themselves, see the per-pillar vignettes
(`browseVignettes("edaphos")`); for the two bridges with vignettes of
their own, `pillar1-pillar4-iv` and `pillar4-pillar6-quantum`.
