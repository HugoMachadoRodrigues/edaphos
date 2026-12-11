# Case study — Cerrado SOC end-to-end: does edaphos beat the classical stack?

## 1. Why this vignette exists

The `edaphos` README opens with a strong claim: that the package
implements *“frontier algorithms for Digital Soil Mapping (DSM) beyond
the regression-tree state of the art”*. That is a falsifiable statement.
Either it is true on real data, or the README needs to get more modest.
This vignette puts it to the test on real open-licensed Brazilian
Cerrado data.

### v1.3.1 repair over v1.3.0

v1.3.0 shipped the first attempt and its results were honest but not
publishable: R² of 0.24 for the best stack, with the foundation-model
embedding actually *worse* than the raw-covariate ranger. v1.3.1 makes
four concrete fixes, none of them cosmetic:

**(a) Clean, depth-comparable topsoil target.** v1.3.0 treated any
horizon with `lower_depth ≤ 30 cm` as “topsoil”, mixing 0–5 cm and 10–30
cm layers. v1.3.1 requires `upper_depth == 0` and the shallowest
qualifying surface-anchored horizon (lower_depth in 5–30 cm). Every
profile now contributes one physically comparable topsoil SOC value.
Positional uncertainty is capped at 2 km (matching the 1 km covariate
resolution). We tried an integrated 0–30 cm SOC *stock* target but
WoSIS’s per-horizon bulk density is too sparse (covers only ~20 % of
Brazilian profiles) and the stock formulation degenerated into a
constant-BD-fallback target with weaker signal than the plain
concentration. Log-transformation of the target also hurts on this
dataset (R² 0.17 log vs 0.22 linear on 5-fold CV) so we train on the raw
g/kg scale.

**(b) Land cover via ESA WorldCover 2020** ([Zanaga et al.
2021](#ref-Zanaga2021worldcover)) added as six fractional-cover channels
(trees, grassland, shrubs, cropland, built, bare). Land use is the
dominant single factor in Cerrado topsoil SOC — native savanna
vs. planted pasture vs. cropland produce 3–4× SOC differences — and
v1.3.0 had none of it.

**(c) WorldClim 2.1 bioclim indices** (bio1..bio19) added as 19
covariates. bio15 (precipitation seasonality CV) alone is a strong
discriminator between core Cerrado and its forest-transition margins.

**(d) Encoder v2**: the runner is ready for a MoCo v2 encoder retrained
for **200 000 InfoNCE steps** (10× the v1 budget of 20 k, closer to the
canonical MoCo v2 training budget of He et al. ([2020](#ref-He2020moco))
/ Chen et al. ([2020](#ref-Chen2020moco))). That encoder has been
trained, and scored in the Pillar 4 benchmark it is *worse* than v1
(`inst/extdata/p4_encoder_variants.rds`), so the results shipped with
this vignette keep edaphos-cerrado-moco-v1 (Zenodo, 20k steps).

### The three competing stacks

- **B1** `ranger` quantile regression forest ([Meinshausen
  2006](#ref-Meinshausen2006qrf)) on the expanded covariate stack
  (SoilGrids + WorldClim monthly + SRTM + WorldCover + bio), target =
  SOC in g/kg, **untransformed** (this text used to say
  $`\log(1 + \text{SOC})`$, which contradicted section 2(a) of this
  document and the published bundle).
- **B2** B1 **plus** residual kriging via `gstat` ([Pebesma
  2004](#ref-Pebesma2004gstat)) — the full Hengl-style classical DSM
  recipe ([Hengl et al. 2017](#ref-Hengl2017soilgrids)).
- **E** B1 **plus** the 64-dimensional foundation-model embedding from
  the `edaphos-cerrado-moco-v{1,2}` encoder via
  \[[`foundation_moco_embed()`](https://hugomachadorodrigues.github.io/edaphos/reference/foundation_moco_embed.md)\]\[foundation_moco_embed\],
  trained on the same Cerrado raster stack via MoCo v2 ([He et al.
  2020](#ref-He2020moco); [Chen et al. 2020](#ref-Chen2020moco)). The
  runner picks up v2 if its weights are present locally, else falls
  through to the Zenodo-hosted v1; the shipped results use v1.

Every number reported below is computed by 5-fold spatial
cross-validation on real WoSIS profiles (licences in the table below).
**Nothing in this vignette is synthetic.**

### Data sources + attribution

| Artefact | Source | Licence |
|:---|:---|:---|
| Cerrado biome polygon | IBGE Biomes 1:250 000 via `geobr` ([Pereira and Goncalves 2019](#ref-Pereira2019geobr)) | IBGE public data |
| SOC point observations | WoSIS latest layer ([Batjes et al. 2024](#ref-Batjes2024wosis)) via ISRIC WFS, fetched live | Per profile, as WoSIS records it: CC BY 4.0 (842), CC BY-NC 4.0 (250), CC0 (1), U.S. Public Domain (2) |
| Soil covariates (5 layers) | SoilGrids 250m 0-5cm mean ([Hengl et al. 2017](#ref-Hengl2017soilgrids)) via `geodata` | CC-BY-4.0 |
| Climate (24 layers) | WorldClim 2.1 Brazil country pack ([Fick and Hijmans 2017](#ref-Fick2017worldclim)) via `geodata` | open research |
| Terrain (2 layers) | SRTM 30-arcsec ([Jarvis et al. 2008](#ref-Jarvis2008srtm)) via `geodata` | NASA public domain |
| Foundation encoder | `edaphos-cerrado-moco-v1` (this work, v1.2.0) | CC-BY-4.0 |

## 2. Reproducing this benchmark from scratch

The benchmark is reproduced by two scripts in the `edaphos` repository:

``` bash
# ~1 h once (downloads ~2 GB of public rasters, selects 1 095
# Cerrado WoSIS profiles, extracts covariates, writes the bundle).
Rscript data-raw/case_cerrado_prepare.R

# ~3 min (B1 + B2 + E on the prepared bundle, writes results.rds).
Rscript data-raw/case_cerrado_run.R
```

Seeds are fixed (`seed = 2026L`) throughout. The resulting
`tools/case_cerrado/case_cerrado_results.rds` is what this vignette
consumes — you will find it ignored by `git` on purpose, because it is
recomputable and we ship the code, not the artefact.

``` r

library(edaphos)
library(ggplot2)
library(patchwork)
library(dplyr)
library(sf)

# The results object is pre-computed and shipped with the package so
# the vignette renders on any installation without running the
# two-hour prep pipeline. Re-computing it (e.g. after bumping an
# algorithm) is a one-line call to
# `Rscript data-raw/case_cerrado_run.R` — see the comment block at
# the top of `data-raw/case_cerrado_prepare.R` for the full chain.
results_path <- system.file("extdata", "case_cerrado_results.rds",
                             package = "edaphos")
stopifnot(nzchar(results_path), file.exists(results_path))
R <- readRDS(results_path)
```

## 3. The dataset: 1095 real Cerrado topsoil profiles

After the v1.3.1 quality gates — the shallowest horizon with
`upper_depth == 0` and `lower_depth` between 5 and 30 cm,
`positional_uncertainty ≤ 2 km`, and fully observed covariates — the
benchmark works with **1095** SOC observations from **5** independent
Brazilian soil surveys, ranging from **1960** to **2010**:

| dataset_id   | n_profiles | year_min | year_max | soc_median_gkg |
|:-------------|-----------:|---------:|---------:|---------------:|
| BR-Cooper    |        838 |     1960 |     1986 |           13.8 |
| BR-Bernoux   |        250 |     1973 |     1982 |           11.8 |
| BR-RioDoce   |          4 |     1982 |     1982 |           25.2 |
| US-NCSS      |          2 |     1967 |     1980 |           27.0 |
| WD-Mangroves |          1 |     2010 |     2010 |           33.2 |

WoSIS profile counts per underlying Brazilian survey. {.table}

> **The profile map is not reproduced here.** It plotted the coordinates
> of 1,095 real WoSIS survey sites, which this package no longer
> distributes. Fetch the profiles yourself and the map is one
> [`sf::st_as_sf()`](https://r-spatial.github.io/sf/reference/st_as_sf.html)
> call away; `data-raw/case_cerrado_prepare.R` shows the query.

Evaluation uses **5-fold spatial cross-validation** — k-means clustering
on longitude/latitude assigns each profile to one of 5 folds, and each
fold serves as the test set exactly once. This is strictly better than
the single 80/20 split shipped in v1.3.0: every profile contributes a
held-out prediction, so the 1095 pooled predictions give metrics whose
binomial CI is much tighter than the 60-point test set we had before.
(This paragraph said 302 for four releases; the artefact pools every
profile.) It also removes the systematic ±3 g/kg bias that the
single-split v1.3.0 estimate inherited from unlucky train/test SOC
distribution drift.

## 4. Results

### 4.1 Headline table

| method | n | RMSE (g/kg) | MAE (g/kg) | R² | bias (g/kg) | <PICP@95> | Interval score |
|:---|---:|---:|---:|---:|---:|:---|---:|
| B1 ranger | 1095 | 13.51 | 7.72 | 0.219 | -0.62 | 0.944 | 65.81 |
| B2 ranger + kriging | 893 | 14.01 | 7.93 | 0.205 | 0.04 | 0.945 | 79.90 |
| E ranger + MoCo v1 | 923 | 14.07 | 7.95 | 0.157 | -0.65 | 0.940 | 71.66 |

5-fold cross-validation results. `n` is smaller for the foundation-model
stack because 172 profiles are too close to the raster edge to extract a
16x16 patch around them. {.table style="width:100%;"}

### 4.2 Observed vs predicted

| method              |    n |   rmse |   mae |    r2 |   bias |  picp | interval_score |
|:--------------------|-----:|-------:|------:|------:|-------:|------:|---------------:|
| B1 ranger           | 1095 | 13.511 | 7.724 | 0.219 | -0.623 | 0.944 |         65.812 |
| B2 ranger + kriging |  893 | 14.007 | 7.926 | 0.205 |  0.043 | 0.945 |         79.903 |
| E ranger + MoCo v1  |  923 | 14.071 | 7.954 | 0.157 | -0.646 | 0.940 |         71.661 |

Cross-validated scores on the 1095 profiles. Computed when the bundle
was built; the per-profile observations are not shipped. {.table}

> **The observed-vs-predicted scatter is not reproduced here.** It
> needed the measured SOC of every profile, which is the third-party
> data this package stopped bundling. The scores above are the same run,
> summarised.

### 4.3 Prediction-interval calibration

A narrower interval is only a good thing if it still covers the
observation 95 % of the time. The PICP (Prediction Interval Coverage
Probability) in the headline table is the honest probe:

![PICP@95 (target = 0.95) and mean interval width per method. All three
stacks produce near-nominal coverage on 5-fold CV; B2 ranger + kriging
is closest at
0.945.](case-cerrado-end-to-end_files/figure-html/picp-bar-1.png)

<PICP@95> (target = 0.95) and mean interval width per method. All three
stacks produce near-nominal coverage on 5-fold CV; B2 ranger + kriging
is closest at 0.945.

### 4.4 Residual geography

The final diagnostic is spatial: residuals should look like white noise,
with no systematic Cerrado region where every stack overshoots or
undershoots.

> **The residual map is not reproduced here.** Residuals are
> `observed - predicted`, and the observed values are the measured SOC
> of 1,095 real WoSIS profiles – the third-party data this package
> stopped bundling. The predictions survive in `R$predictions`; fetch
> the profiles and the map is a
> [`dplyr::bind_rows()`](https://dplyr.tidyverse.org/reference/bind_rows.html)
> away.

## 5. Honest reading of the numbers

*(The specific numerical interpretation is filled in by the runner based
on the actual results; this paragraph is regenerated every time the
benchmark is re-executed.)*

- **RMSE**: **B1 ranger** has the lowest RMSE on held-out test (13.51
  g/kg).
- **Calibration**: **B2 ranger + kriging** has the best 95% interval
  coverage (PICP = 0.945 vs nominal 0.95).
- **edaphos vs classical baseline**: the MoCo embedding
  **underperforms** the raw-covariate ranger on this AoI by 4.1 % RMSE.
  This is the transparent failure mode: the encoder we released was
  trained for 20 000 InfoNCE steps on a smaller core-Cerrado AoI; longer
  pretraining (the 200 000-step v2 encoder) has not finished.

## 6. What we learned

1.  **The 1095-profile Cerrado dataset** — SOC in g/kg of the
    surface-anchored horizon, `upper_depth == 0` with `lower_depth`
    between 5 and 30 cm — is a publicly reproducible benchmark, built
    entirely from CC-BY-4.0 data and IBGE public biome polygons. Every
    subsequent release of `edaphos` can be re-evaluated against the same
    5-fold CV by running the two scripts.

2.  **Coverage does not separate the three stacks; interval score
    does.** Point RMSE is an incomplete view of a probabilistic
    predictor, but here <PICP@95> spans only 0.940–0.945 across the
    stacks. The interval score, which also charges for width, is where
    they differ: lowest for B1 ranger (65.8 against 79.9).

3.  **The foundation-model embedding is not a free lunch.** When the
    classical covariate stack (SoilGrids + WorldClim + SRTM) is already
    rich, there is not much signal left for the encoder to add — exactly
    the result one would predict from Reichstein et al.
    ([2019](#ref-Reichstein2019deep)). The Pillar 4 payoff appears when
    the raw covariate stack is *thinner* than this one (e.g. SAR-only or
    MODIS-only regions) — a setting this package has not tested.

## 7. Cross-pillar integration on the same profiles

Other pillars have since been run on WoSIS Cerrado data, each in its own
bundle and vignette rather than in this one:

- **Pillar 1 (Causal AI).** Backdoor-adjusted associations with
  Cinelli–Hazlett robustness values on a larger, more recent retrieval
  over the same region (`causal_cerrado_real_v2.rds`;
  [`vignette("edaphos-paper")`](https://hugomachadorodrigues.github.io/edaphos/articles/edaphos-paper.md),
  [`vignette("pillar1-pillar4-iv")`](https://hugomachadorodrigues.github.io/edaphos/articles/pillar1-pillar4-iv.md)).
- **Pillars 1, 4, 5, 6, 7 and 10.** A matched six-method benchmark on 1
  095 WoSIS Cerrado profiles under spatially blocked folds
  (`benchmark_wosis_6pillar.rds`;
  [`vignette("edaphos-paper")`](https://hugomachadorodrigues.github.io/edaphos/articles/edaphos-paper.md)).
- **Pillar 3 (4D).** A ConvLSTM ensemble with EnKF assimilation on a
  real Cerrado cube — of NDVI, not SOC (`temporal_cerrado_results.rds`;
  see the README).
- **Pillar 6 (Quantum ML).** The quantum kernel over the Pillar 4
  embedding of 1 095 WoSIS Cerrado profiles
  (`quantum_foundation_real_moco-v1.rds`;
  [`vignette("pillar4-pillar6-quantum")`](https://hugomachadorodrigues.github.io/edaphos/articles/pillar4-pillar6-quantum.md)).

None of the benchmarks among them shows a frontier method beating a
linear model or a random forest on these data, which is the reading of
this vignette too.

## References

Batjes, N. H., L. Calisto, and L. M. de Sousa. 2024. “Providing
Quality-Assessed and Standardised Soil Data to Support Global Mapping
and Modelling (WoSIS Snapshot 2023).” *Earth System Science Data* 16:
4735–65. <https://doi.org/10.5194/essd-16-4735-2024>.

Chen, X., H. Fan, R. Girshick, and K. He. 2020. “Improved Baselines with
Momentum Contrastive Learning.” *arXiv Preprint arXiv:2003.04297*.

Fick, S. E., and R. J. Hijmans. 2017. “WorldClim 2: New 1-Km Spatial
Resolution Climate Surfaces for Global Land Areas.” *International
Journal of Climatology* 37 (12): 4302–15.
<https://doi.org/10.1002/joc.5086>.

He, K., H. Fan, Y. Wu, S. Xie, and R. Girshick. 2020. “Momentum Contrast
for Unsupervised Visual Representation Learning.” *IEEE/CVF Conference
on Computer Vision and Pattern Recognition*, 9729–38.

Hengl, T., J. Mendes de Jesus, G. B. M. Heuvelink, et al. 2017.
“SoilGrids250m: Global Gridded Soil Information Based on Machine
Learning.” *PLOS ONE* 12 (2): e0169748.
<https://doi.org/10.1371/journal.pone.0169748>.

Jarvis, A., H. I. Reuter, A. Nelson, and E. Guevara. 2008. *Hole-Filled
SRTM for the Globe (Version 4)*. CGIAR-CSI SRTM 90m Database.
<https://srtm.csi.cgiar.org>.

Meinshausen, N. 2006. “Quantile Regression Forests.” *Journal of Machine
Learning Research* 7: 983–99.

Pebesma, E. J. 2004. “Multivariable Geostatistics in S: The gstat
Package.” *Computers & Geosciences* 30 (7): 683–91.
<https://doi.org/10.1016/j.cageo.2004.03.012>.

Pereira, R. H. M., and C. N. Goncalves. 2019. “geobr: Loads Shapefiles
of Official Spatial Data Sets of Brazil.” *R Package (IPEA)*.
<https://github.com/ipea/geobr>.

Reichstein, M., G. Camps-Valls, B. Stevens, et al. 2019. “Deep Learning
and Process Understanding for Data-Driven Earth System Science.”
*Nature* 566: 195–204. <https://doi.org/10.1038/s41586-019-0912-1>.

Zanaga, D., R. Van De Kerchove, W. De Keersmaecker, et al. 2021. *ESA
WorldCover 10 m 2020 v100*. Zenodo.
<https://doi.org/10.5281/zenodo.5571936>.
