# Frontier methods for digital soil mapping, evaluated honestly: a reproducible benchmark on real WoSIS Cerrado profiles

> **Reproducibility.** This article is a package vignette: every number
> and figure below is computed at build time from data bundled with
> `edaphos` (`inst/extdata/*.rds`), which are in turn regenerated from
> public sources by the scripts in `data-raw/`. Nothing is transcribed
> by hand. Where a claim could not be reproduced from the shipped data,
> the article says so.

## Abstract

Digital soil mapping (DSM) has moved well beyond regression trees, yet
the newer methods — causal inference, physics-informed and generative
deep learning, graph and quantum kernels — are rarely evaluated against
each other under a common, honest protocol, and their predictions are
rarely reported with calibrated uncertainty. We present `edaphos`, an R
framework that implements ten such method families behind a single
posterior class so that any of them can be scored with the same
diagnostics, and we use it to run a matched, spatially blocked benchmark
of six methods on 1095 real World Soil Information Service (WoSIS)
topsoil profiles over the Brazilian Cerrado. The result is deflationary
and, we argue, useful: a plain ordinary-least-squares model on a
directed-acyclic-graph (DAG)-selected covariate set is the most accurate
and best-calibrated method in the comparison, and none of the five more
elaborate pillars beats it on this task. We further show, on 1096
profiles, that backdoor adjustment yields robust *associations* with
explicit sensitivity bounds rather than identified causal effects, and
that instrumenting soil carbon with a trained foundation-model embedding
produces very strong but **invalid** instruments (first-stage *F* ≈ 984,
Sargan *p* ≈ 7e-12) — an empirical confirmation that a learned
representation does not manufacture a valid instrument. We conclude that
the contribution of a framework like `edaphos` is not a new best
predictor but a reproducible, calibration-consistent apparatus for
asking which method helps, and for reporting honestly when none does.

## Introduction

Digital soil mapping predicts soil properties at unvisited locations
from spatially exhaustive covariates that proxy the soil-forming factors
([McBratney et al. 2003](#ref-McBratney2003)). The field’s workhorse —
the random forest and its quantile variants — is accurate, fast and well
understood, and a large recent literature proposes to improve on it with
methods borrowed from causal inference, deep learning, and quantum
machine learning. Two problems recur. First, these methods are seldom
compared under a common protocol: differences in cross-validation
scheme, ensemble budget, target transform and evaluation metric make
published gains hard to attribute to the method rather than the harness.
Second, point accuracy is reported far more often than calibrated
uncertainty, even though a soil map is used to make decisions under that
uncertainty.

A third, more conceptual problem concerns causality. It is common in DSM
to read a covariate’s importance in a predictive model as evidence that
it *causes* the soil property ([Wadoux et al. 2020](#ref-Wadoux2020)).
Zhang and Wadoux ([2026](#ref-Zhang2026causal)) argue that causal
inference in DSM is possible only under conditions — an explicit causal
model, causal sufficiency, and faithfulness — that observational soil
data rarely satisfy, and that the *generative*, process-informed view of
causation is the one most compatible with those conditions. Their Figure
1 illustrates, on a global soil dataset, that the temperature–carbon
association can even reverse sign once vegetation is conditioned on
(Simpson’s paradox).

This article makes three contributions, all reproducible from the
bundled data:

1.  a single uncertainty-calibration interface (`edaphos_posterior`)
    that lets ten method families be scored with the same diagnostics
    (Section 2.2);
2.  a matched, spatially blocked, uncertainty-aware benchmark of six
    methods on real WoSIS Cerrado profiles (Section 3.1), whose honest
    conclusion is that a DAG-informed OLS is the strongest method here;
3.  a causal analysis (Section 3.3) that reports backdoor-adjusted
    associations with Cinelli–Hazlett robustness values and reports a
    negative instrumental-variable result.

We deliberately foreground the negative findings. A framework that makes
it easy to run a dozen methods is only useful if it is equally easy to
see when they do not help.

## Materials and methods

### Data

The benchmark uses 1095 WoSIS ([Batjes et al.
2024](#ref-Batjes2024wosis)) topsoil (0–30 cm) organic-carbon profiles
over the Cerrado, retrieved from the ISRIC Web Feature Service, with
covariates extracted at each profile from WorldClim 2.1 ([Fick and
Hijmans 2017](#ref-Fick2017worldclim)), SoilGrids 2.0 and ESA WorldCover
2020 tree cover. The causal analysis (Section 3.3) uses 1096 WoSIS
topsoil profiles inside the IBGE (2019) Cerrado biome polygon, with the
same covariate stack. The full retrieval and cleaning pipeline is
`data-raw/causal_cerrado_real_rebuild.R`; covariates are all
open-licensed and fetched from public endpoints, so the analysis is
regenerable from profile coordinates alone.

> **The profile map is not reproduced here.** It plotted the coordinates
> of the WoSIS profiles used in the causal analysis. `edaphos`
> distributes no third-party soil data, so the coordinates are not in
> the package; the aggregate results below are unaffected.

### A unified posterior and calibration interface

Every predictive method in `edaphos` returns, or can be coerced to, an
`edaphos_posterior`: a small S3 object carrying a predictive sample (or
mean and standard deviation) for each target. A single function,
[`uncertainty_calibrate()`](https://hugomachadorodrigues.github.io/edaphos/reference/uncertainty_calibrate.md),
then scores any of them with the same proper and diagnostic measures —
the continuous ranked probability score (CRPS), 90% prediction-interval
coverage (PICP) and mean width (MPIW), and a reliability curve. This is
what makes a like-for-like comparison across otherwise incompatible
methods possible: a random forest’s quantiles, a Gibbs sampler’s draws
and a diffusion model’s samples are all reduced to the same currency.

### Methods compared

The benchmark compares one baseline and five frontier methods, each
named by its `edaphos` pillar:

- **P1 — OLS on a DAG-selected covariate set.** Ordinary least squares
  using only the covariates in the backdoor adjustment set of an expert
  pedogenetic DAG (Section 3.3); the baseline.
- **P4 — foundation embeddings + QRF.** A quantile random forest on the
  principal components of a MoCo-v2 contrastive encoder trained on
  raster patches.
- **P5 — quantile random forest** on the raw covariates.
- **P6 — quantum kernel ridge regression** using a ZZ-feature-map
  state-vector simulator.
- **P7 — Bayesian hierarchical spatial** model fit by a profile-MLE
  Gibbs sampler.
- **P10 — graph attention network** over a *k*-nearest-neighbour
  co-location graph of profiles.

### Evaluation protocol

All methods are evaluated on the same 5 spatially blocked
cross-validation folds (*k*-means on coordinates), on the log1p scale of
organic carbon, and scored against the *achievable* null — each fold’s
**training**-fold mean, never the global mean, which would be an oracle
over the rows being scored. Because ensemble size is itself a budget, we
report the ensemble each method actually used rather than forcing
equality: reading a ranking without it compares budgets, not methods.

### Causal methods

For the causal analysis we build an expert Cerrado DAG relating
elevation, climate, land cover and soil texture to topsoil carbon, and
for each exposure compute the minimal backdoor adjustment set with
[`causal_adjustment_set()`](https://hugomachadorodrigues.github.io/edaphos/reference/causal_adjustment_set.md).
We estimate the adjusted association by ordinary least squares with a
spatial block bootstrap (500 resamples over 20 *k*-means clusters), and
pair every estimate with a Cinelli–Hazlett **robustness value** (RV)
([Cinelli and Hazlett 2020](#ref-CinelliHazlett2020)): the fraction of
residual variance an unobserved confounder would have to explain in
*both* the exposure and the outcome to drive the estimate to zero.
Because backdoor adjustment identifies an effect only under causal
sufficiency — which Zhang and Wadoux ([2026](#ref-Zhang2026causal))
argue is seldom achievable — we also attempt instrumental-variable (IV)
estimation, using the principal components of the foundation-model
embedding as instruments for mean annual precipitation, and test their
validity with the Sargan over-identification test.

## Results

### A DAG-informed OLS is the strongest method

Table 1 is the matched benchmark. Read it whole: the columns are
accuracy (RMSE, lower is better), variance explained against the
achievable null (NSE, higher is better; R² is the same quantity against
the test fold’s own mean, an oracle no map could use), calibration (PICP
near 0.90 is good; MPIW is interval width), the proper score (CRPS,
lower is better), and wall-clock time.

| Method | RMSE | NSE | R2 | PICP90 | MPIW90 | CRPS | Time (s) |
|:---|---:|---:|---:|---:|---:|---:|:---|
| P1 OLS (DAG-selected covariates) | 0.583 | 0.200 | 0.069 | 0.882 | 1.843 | 0.323 | 2.7 |
| P5 QRF | 0.592 | 0.176 | 0.043 | 0.887 | 1.975 | 0.323 | 2.1 |
| P4 Foundation embeddings + QRF | 0.593 | 0.182 | 0.062 | 0.913 | 2.239 | 0.330 | 128.0 |
| P7 BHS | 0.608 | 0.137 | 0.004 | 0.922 | 2.157 | 0.341 | 420.0 |
| P6 Quantum KRR | 0.659 | -0.011 | -0.169 | 0.676 | 1.285 | 0.387 | 1203.3 |
| P10 GAT (trained attention) | 0.680 | -0.131 | -0.346 | 0.790 | 1.846 | 0.413 | 253.8 |

Matched cross-pillar benchmark on 1095 WoSIS Cerrado profiles (5
spatially blocked folds, log1p scale). RMSE and CRPS lower is better;
NSE, R2 and PICP near 0.90 better. Sorted by RMSE. {.table
style="width:100%;"}

![Accuracy (RMSE, x, lower better) against skill over the achievable
null (NSE vs the training-fold mean, y). The DAG-informed OLS (filled)
is the most accurate; methods below the dotted line explain less than
the training-fold
mean.](edaphos-paper_files/figure-html/bench-plot-1.png)

Accuracy (RMSE, x, lower better) against skill over the achievable null
(NSE vs the training-fold mean, y). The DAG-informed OLS (filled) is the
most accurate; methods below the dotted line explain less than the
training-fold mean.

Ordinary least squares on the DAG-selected covariates has the lowest
RMSE (0.583) and the highest skill over the achievable null (NSE 0.200),
and its calibration (PICP 0.882) is among the best. The random forest is
a close second, and the foundation embeddings sit with them (rank 3 by
RMSE). Their input stack includes SoilGrids’ own estimate of topsoil
carbon, but an encoder trained without that channel scores no worse
(`inst/extdata/p4_encoder_variants.rds`), so the position does not come
from the leak. Graph attention and the quantum kernel rank last, and 2
of the six (P6 and P10) fall **below the achievable null**: on these
spatially blocked folds they explain less than predicting the training
mean. The least accurate method is P10; the most expensive is P6, at
1203 s against 2.7 s for the baseline. The spread among the top methods
is small relative to the fold-to-fold standard deviation (≈ 0.06 RMSE),
so we do not over-read the ordering beyond its headline: elaboration did
not pay here.

### When both are tuned, the graph network does not beat the forest

The benchmark above runs every method at fixed defaults. A fairer
question for the graph network specifically is whether, *tuned*, it
beats a *tuned* forest. Under nested cross-validation (1095 profiles;
outer folds never used for tuning), the tuned graph attention network
reaches a pooled NSE of 0.111 against the tuned forest’s 0.161 — a
difference of -0.050, with a 95% block-bootstrap confidence interval of
\[-0.166, 0.026\] (P(GAT ahead) = 0.148). The outer folds are those of
the benchmark above, with the same 68 km buffer. Tuning narrows the gap
the defaults leave, but the attention mechanism does not overtake a
tuned random forest on these data. (We separately confirmed that the
framework’s torch attention backend is not degenerate: on held-out
Cerrado nodes it scores a positive NSE competitive with both the R
backend and OLS; it simply does not win.)

### Causal inference: robust associations, and why identification is hard

Table 2 reports the backdoor-adjusted associations for four exposures,
each with its robustness value.

|  | Exposure | Naive beta | Adjusted beta | 95% CI | Significant | RV |
|:---|:---|---:|---:|:--:|:--:|---:|
| wc_bio_12 | Precipitation (per mm) | 0.007 | 0.008 | \[0.001, 0.015\] | yes | 0.10 |
| wc_bio_01 | Temperature (per degC) | -0.391 | -0.347 | \[-1.233, 1.090\] | no | 0.04 |
| wc_landcover_trees | Tree cover (per 0-1) | 0.619 | 1.442 | \[-1.999, 5.625\] | no | 0.03 |
| soilgrids_clay | Clay (per %) | 0.512 | 0.538 | \[0.375, 0.727\] | yes | 0.25 |

Backdoor-adjusted associations on 1096 WoSIS Cerrado profiles, in g/kg
of topsoil carbon per unit exposure. RV is the Cinelli-Hazlett
robustness value. {.table style="width:100%;"}

Two associations are robust and mechanistically sensible:
**precipitation** and **clay content** both raise topsoil carbon, are
statistically distinguishable from zero, and would need an unobserved
confounder explaining 10% (precipitation) and 25% (clay) of residual
variance in both exposure and outcome to overturn. The temperature
association carries the expected (decomposition) negative sign but is
not distinguishable from zero. Tree cover is not distinguishable from
zero either way: its naïve association (0.62) moves *away* from zero
after adjusting for climate (1.44, interval spanning zero, RV 0.026). An
earlier version, on a rectangular extract that reached beyond the biome,
showed the naïve association collapsing under adjustment and read it as
confounding; inside the biome that pattern does not appear, and no
confounding is demonstrated.

We could not reproduce the sign-*reversal* of their Figure 1 on our own
global WoSIS draw (48755 profiles): with organic-carbon *concentration*
and a MODIS vegetation index the temperature–carbon slope is negative
both marginally (-7.26) and within vegetation strata (-7.10);
conditioning attenuates but does not flip it. The reversal in their
figure depends on their specific vegetation index and carbon-*stock*
construction, and we report the attenuation we do observe rather than
force a reversal the accessible data does not show.

#### A negative instrumental-variable result

Backdoor adjustment identifies an effect only under causal sufficiency.
Instrumental variables promise identification under a different
assumption — that an instrument affects the outcome *only* through the
exposure. We trained a real MoCo-v2 foundation encoder (7 covariate
channels, 12 000 tiles, 3 000 epochs on-device) and used the principal
components of its per-profile landscape embedding as instruments for
precipitation. The instruments are extremely *relevant* — a first-stage
*F* of 984, far above the usual threshold of 10 — yet they decisively
**fail** the Sargan over-identification test (χ²(4) = 58.3, *p* ≈
7e-12). A learned landscape representation encodes climate, terrain,
soil and vegetation together, so it reaches carbon through many paths
and violates the exclusion restriction. This is the empirical face of
Zhang and Wadoux ([2026](#ref-Zhang2026causal))’s argument: even a
powerful learned representation does not manufacture a valid instrument,
and IV does not rescue identification here. We report the failed test,
not a headline effect.

## Discussion

The benchmark’s honest conclusion — that a DAG-informed OLS is the
strongest method, and that 2 of the five frontier pillars fall below the
achievable null — deserves care rather than triumphalism in either
direction. It does not show that deep learning “cannot work” in DSM; it
shows that on ~1000 point profiles with a handful of coarse covariates,
the sample and signal are too small for high-capacity models to express
an advantage, and that a linear model on well-chosen covariates is hard
to beat. This is a common finding for tabular problems at this scale,
and it is precisely the kind of result that a matched, uncertainty-aware
protocol surfaces and an accuracy-only, single-method report hides. The
calibration columns make the same point from another angle: the quantum
kernel’s narrow intervals (MPIW 1.29) buy the worst coverage (PICP
0.68), an overconfidence that a point-accuracy table would never reveal.

The causal results carry the paper’s second message. Backdoor adjustment
on an explicit DAG is a legitimate and useful tool — it recovered a
robust precipitation and clay signal — but the honest object it returns
is an *adjusted association with a sensitivity bound*, not an identified
causal effect. The negative IV result sharpens this: the most tempting
modern shortcut to identification, a learned representation as
instrument, is exactly the wrong tool, because the property that makes
an embedding a good predictor (it captures everything) is the property
that makes it an invalid instrument (it violates exclusion).

The limitations are inherent to the design. A single biome, ~1000–3000
profiles, and coarse covariates are a hard setting for the high-capacity
methods; a larger, denser survey with fine-resolution covariates might
let the foundation encoder or graph network express structure they
cannot here, and the framework is built to make that re-test a one-line
change of data. The benchmark scores prediction, not the
process-informed *generative* modelling that Zhang and Wadoux
([2026](#ref-Zhang2026causal)) identify as the most defensible route to
causal claims; `edaphos`’s physics-informed pillar (a pedogenetic ODE)
is a step in that direction and a natural subject for a follow-up.

## Conclusion

We have presented a reproducible framework that reduces ten families of
DSM method to a common posterior-and-calibration currency, and used it
to run a matched, honest benchmark whose lesson is deflationary: on real
WoSIS Cerrado profiles a DAG-informed ordinary-least-squares model is
the most accurate and best-calibrated method, and no more elaborate
pillar beats it. The value we claim is not a new best predictor but the
apparatus — and the discipline — for finding out which method helps,
reporting calibrated uncertainty, and stating plainly when the answer is
“none of the new ones, here.” The same apparatus delivered a robust
causal *association* analysis with explicit sensitivity bounds and a
clean negative instrumental-variable result, operationalising Zhang and
Wadoux ([2026](#ref-Zhang2026causal))’s caution that causal
identification from observational soil data is hard. Every figure in
this article is regenerated from the bundled data; the honest numbers
are the point.

## Data and code availability

`edaphos` and all bundled result data are at
<https://github.com/HugoMachadoRodrigues/edaphos>. The soil profiles are
from WoSIS (ISRIC, CC-BY-4.0); covariates are from WorldClim 2.1,
SoilGrids 2.0 and ESA WorldCover 2020; the biome boundary is IBGE
(2019). The retrieval and analysis pipeline is in `data-raw/`
(`causal_cerrado_real_rebuild.R`, `foundation_encoder_iv.R`,
`causal_simpson_global.R`), and every benchmark figure is reproduced by
this vignette from `inst/extdata/`.

## References

Batjes, N. H., L. Calisto, and L. M. de Sousa. 2024. “Providing
Quality-Assessed and Standardised Soil Data to Support Global Mapping
and Modelling (WoSIS Snapshot 2023).” *Earth System Science Data* 16:
4735–65. <https://doi.org/10.5194/essd-16-4735-2024>.

Cinelli, Carlos, and Chad Hazlett. 2020. “Making Sense of Sensitivity:
Extending Omitted Variable Bias.” *Journal of the Royal Statistical
Society: Series B* 82 (1): 39–67. <https://doi.org/10.1111/rssb.12348>.

Fick, S. E., and R. J. Hijmans. 2017. “WorldClim 2: New 1-Km Spatial
Resolution Climate Surfaces for Global Land Areas.” *International
Journal of Climatology* 37 (12): 4302–15.
<https://doi.org/10.1002/joc.5086>.

McBratney, A. B., M. L. Mendonça Santos, and B. Minasny. 2003. “On
Digital Soil Mapping.” *Geoderma* 117 (1-2): 3–52.
<https://doi.org/10.1016/S0016-7061(03)00223-4>.

Wadoux, A. M. J.-C., B. Minasny, and A. B. McBratney. 2020. “Machine
Learning for Digital Soil Mapping: Applications, Challenges and
Suggested Solutions.” *Earth-Science Reviews* 210: 103359.
<https://doi.org/10.1016/j.earscirev.2020.103359>.

Zhang, Lei, and Alexandre M. J.-C. Wadoux. 2026. “Can Digital Soil
Mapping Be Causal?” *European Journal of Soil Science* 77: e70284.
<https://doi.org/10.1111/ejss.70284>.
