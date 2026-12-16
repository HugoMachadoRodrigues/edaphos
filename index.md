# edaphos

[![ORCID](https://img.shields.io/badge/ORCID-0000--0002--8070--8126-A6CE39?logo=orcid&logoColor=white)](https://orcid.org/0000-0002-8070-8126)
[![Google
Scholar](https://img.shields.io/badge/Google%20Scholar-profile-4285F4?logo=google-scholar&logoColor=white)](https://scholar.google.com/citations?hl=en&user=vu-Ka7wAAAAJ)
[![ResearchGate](https://img.shields.io/badge/ResearchGate-profile-00CCBB?logo=researchgate&logoColor=white)](https://www.researchgate.net/profile/Hugo-Rodrigues-12)
[![X /
Twitter](https://img.shields.io/badge/X-@Hugo__MRodrigues-000000?logo=x&logoColor=white)](https://x.com/Hugo_MRodrigues)

> *From Greek **ἔδαφος** — “soil, ground.”*

**`edaphos`** is a research-grade R package that implements frontier
algorithms for Digital Soil Mapping (DSM) designed to extend the
regression-tree state of the art \[[McBratney et
al. 2003](https://doi.org/10.1016/S0016-7061(03)00223-4); [Wadoux et
al. 2020](https://doi.org/10.1016/j.earscirev.2020.103359)\]. It is
organised around **ten research pillars**, each confronting a specific
methodological gap of the contemporary literature, each with a
mathematically explicit governing object, a single R function family,
and a dedicated vignette. A **capstone vignette** shows how six of the
pillars’ APIs compose in one Cerrado sampling-campaign scenario, framed
by the generative DSM view of [Zhang and Wadoux
2026](https://doi.org/10.1111/ejss.70284). It is a demonstration, partly
on synthetic inputs, not a validated sampling decision.

*Correlation → Causation · Black-box ML → Physics-Informed ML  
Static maps → 4D forecasts · Labelled-only → Foundation models  
Fixed sampling → Autonomous Active Learning · Classical kernels →
Quantum kernels*

------------------------------------------------------------------------

## Why `edaphos` exists: the scientific gap

[Zhang and Wadoux (2026)](https://doi.org/10.1111/ejss.70284) ask a
deceptively simple question: **Can Digital Soil Mapping Be Causal?**
Their answer:

> *“In principle, yes — but only if the DSM model specifies the
> mechanisms and processes that link soil-forming factors to soil
> properties, rather than relying on associations themselves.”*

They identify three conditions that must be met for causal inference
from observational data (and soil surveys are almost always
observational):

1.  **An explicit causal model** — a DAG over the variables of interest.
2.  **Causal sufficiency** — all common causes of the exposure and the
    outcome must be observed and controlled.
3.  **Faithfulness** — the independencies in the data must match those
    implied by the causal model.

And they distinguish two competing views of causality:

| View | Core logic | Challenge in DSM |
|:---|:---|:---|
| **Successionist** | Regularities / repeatable associations ⇒ causal claim | Simpson’s paradox; spurious associations; no temporal sequencing |
| **Generative** | Soil-forming factors act through **explicit processes** that produce soil properties | Requires process-informed models; directly satisfies condition 1 |

Each of `edaphos`’s ten pillars addresses one of these gaps with a
concrete, reproducible computational machinery, with quantified
uncertainty at every step.

It is worth being precise about how far that goes. The generative
paradigm asks for models in which soil properties arise from explicitly
specified processes. Pillar 2 does that for the depth dimension, and
[`piml_profile_fit_mechanistic()`](https://hugomachadorodrigues.github.io/edaphos/reference/piml_profile_fit_mechanistic.md)
derives its equation from a carbon balance. Pillar 1’s graph, however,
is over **observed state variables** — climate, terrain, texture — not
over process parameters, and the shipped graph is rejected by
[`causal_dag_test()`](https://hugomachadorodrigues.github.io/edaphos/reference/causal_dag_test.md)
on 28 of the 37 conditional independencies it implies (25 of 37 after
removing spatial structure). So the package operationalises pieces of
the generative paradigm and gives you the tools to find out where they
fail; it does not deliver it end-to-end, and the failures are reported
rather than hidden.

------------------------------------------------------------------------

## Architecture at a glance

``` mermaid
flowchart TB
    subgraph DATA["📥 Data sources"]
        WoSIS[WoSIS profiles<br/>Batjes et al. 2024]
        MODIS[MOD13Q1 NDVI<br/>Didan 2015]
        POWER[NASA POWER<br/>precip + T2M]
        SOILGRIDS[SoilGrids 250m<br/>Poggio et al. 2021]
        WORLDCLIM[WorldClim 2.1<br/>Fick & Hijmans 2017]
        LIT[Literature<br/>SciELO + OpenAlex]
    end

    subgraph PILLARS["🏛️ Ten research pillars"]
        P1["🧠 Pillar 1 — Causal AI<br/>DAG + backdoor adjustment<br/>LLM-KG extraction"]
        P2["⚛️ Pillar 2 — PIML<br/>pedogenetic ODE<br/>Neural ODE"]
        P3["🕓 Pillar 3 — 4D<br/>ConvLSTM + EnKF<br/>Gaspari-Cohn localization"]
        P4["🖼️ Pillar 4 — Foundation<br/>SimCLR / MoCo v2<br/>Zenodo weights"]
        P5["🎯 Pillar 5 — Active Learning<br/>hybrid + physics gate<br/>BatchBALD"]
        P6["⚛️ Pillar 6 — Quantum ML<br/>ZZFeatureMap + KRR<br/>Qiskit VQE"]
    end

    subgraph UNIFY["🔗 v1.6.0 unified layer"]
        POST["edaphos_posterior<br/>S3 class"]
        CAL["uncertainty_calibrate()<br/>CRPS · PICP · MPIW"]
    end

    subgraph DECIDE["🎬 Capstone demonstration"]
        DEC["8 sampling locations<br/>(illustrative, partly synthetic inputs)"]
    end

    DATA --> PILLARS
    P1 --> POST
    P2 --> POST
    P3 --> POST
    P4 --> POST
    P5 --> POST
    P6 --> POST
    POST --> CAL
    CAL --> DEC

    P1 -. "DAG -> ODE constraint" .-> P2
    P2 -. "physics gate" .-> P5
    P3 -. "EnKF priority" .-> P5
    P4 -. "embeddings" .-> P5

    style P1 fill:#D5E8D4,stroke:#27AE60
    style P2 fill:#D5E8D4,stroke:#27AE60
    style P3 fill:#FFF3CD,stroke:#E67E22
    style P4 fill:#FFF3CD,stroke:#E67E22
    style P5 fill:#FCE4D6,stroke:#C0392B
    style P6 fill:#EDE7F6,stroke:#6C3483
    style POST fill:#F9F9F9,stroke:#555555
    style CAL fill:#F0F0F0,stroke:#555555
    style DEC fill:#D6EAF8,stroke:#154360
```

Dashed edges mark **inter-pillar bridges**: Pillar 2’s physics gate
filters Pillar 5’s candidates; Pillar 3’s Kalman gain and Pillar 4’s
embeddings feed Pillar 5’s acquisition score. Seven of the ten converge
to the same `edaphos_posterior` class, which
[`uncertainty_calibrate()`](https://hugomachadorodrigues.github.io/edaphos/reference/uncertainty_calibrate.md)
scores with identical diagnostics; Pillars 8, 9 and 10 have no coercion
method.

------------------------------------------------------------------------

## Capstone: how the pillars compose

The vignette **“Capstone: a sampling decision under uncertainty in the
Cerrado”**
([`vignette("capstone-cerrado-campaign")`](https://hugomachadorodrigues.github.io/edaphos/articles/capstone-cerrado-campaign.md))
follows one question through six of the pillars:

> *A team has budget for exactly eight new soil-sampling points in the
> Cerrado. Where should they go — and why?*

``` mermaid
sequenceDiagram
    autonumber
    participant LIT as Literature
    participant P1 as P1 Causal
    participant P2 as P2 PIML
    participant P3 as P3 4D
    participant P4 as P4 Foundation
    participant P5 as P5 AL
    participant P6 as P6 Quantum
    participant DEC as Decision

    LIT->>P1: LLM (llama3.1 8B) extracts causal edges
    P1->>P1: Backdoor adjustment on DAG
    P1->>P2: Exposures MAP, cover, clay (all CIs span zero)
    P2->>P2: Fit pedogenetic ODE (MCMC) on one pedon
    P2->>P5: Physics gate -- a fixed range, not the fitted ODE
    P5->>P5: Greedy hybrid selection on simulated covariates
    P5->>P6: Q-KRR second opinion
    P3->>DEC: EnKF gains of the Pillar 3 run, not at these sites
    P4->>DEC: SD of a synthetic stand-in map, not encoder output
    P6->>DEC: Epistemic SD
    DEC->>DEC: Weighted final score
    Note over DEC: 8 ranked sites -- illustrates the workflow, not the Cerrado
```

This is a **demonstration of how the pillars’ APIs compose**, not a
validated sampling decision on real data. Much of the grid-level input
is synthetic, and the Pillar 1 associations it carries are not
distinguishable from zero, so the ranking has no site-level causal
justification. The [Capstone vignette](#capstone-vignette) section lists
what is real and what is a stand-in.

📖 Build the vignette:

``` r

vignette("capstone-cerrado-campaign", package = "edaphos")
```

------------------------------------------------------------------------

## Table of contents

1.  [Installation](#installation)
2.  [The ten pillars at a glance](#the-ten-pillars-at-a-glance)
3.  [Pillar 1 — Causal inference on a pedogenetic
    graph](#pillar-1--causal-inference-on-a-pedogenetic-graph)
4.  [Pillar 2 — Physics-Informed ML](#pillar-2--physics-informed-ml)
5.  [Pillar 3 — 4D Pedometry](#pillar-3--4d-pedometry)
6.  [Pillar 4 — Foundation Models](#pillar-4--foundation-models)
7.  [Pillar 5 — Autonomous Active
    Learning](#pillar-5--autonomous-active-learning)
8.  [Pillar 6 — Quantum ML](#pillar-6--quantum-ml)
9.  [Pillar 7 — Bayesian Hierarchical
    Spatial](#pillar-7--bayesian-hierarchical-spatial)
10. [Pillar 8 — Neural Operators](#pillar-8--neural-operators)
11. [Pillar 9 — Diffusion Models](#pillar-9--diffusion-models)
12. [Pillar 10 — Graph Neural
    Networks](#pillar-10--graph-neural-networks)
13. [Unified uncertainty API (v1.6.0)](#unified-uncertainty-api-v160)
14. [Capstone vignette](#capstone-vignette)
15. [Benchmarks on real data](#benchmarks-on-real-data)
16. [Bundled datasets](#bundled-datasets)
17. [Vignettes](#vignettes)
18. [Testing and CI](#testing-and-continuous-integration)
19. [Releases and roadmap](#releases-and-roadmap)
20. [Citation](#citation)
21. [Selected references](#selected-references)
22. [License](#license)

------------------------------------------------------------------------

## Torch autograd ports and a head-to-head WoSIS benchmark

**Torch autograd backends for Pillars 8, 9 and 10.** Replaces the
ELM-style (hidden layers frozen, gradient only on the head) pure-R fits
with full-backprop
[`torch::optim_adam`](https://torch.mlverse.org/docs/reference/optim_adam.html)
training. Each `*_fit()` gains `backend = c("r", "torch")` and
`device = c("cpu", "mps", "cuda")`; pure-R remains the default fallback
for users without libtorch. A proper 2-D conditional U-Net replaces the
MLP denoiser in DDPM, and the GAT layer uses `torch::index_add` scatter
for softmax-per-source attention.

**Cross-pillar head-to-head on 1 095 WoSIS profiles.** Five spatially
blocked folds, `log1p(SOC)`, scored against the *achievable* null —
predicting each fold’s **training**-fold mean, not the global mean,
which would be an oracle over the very rows being scored:

| Method | RMSE | R² vs global mean | NSE vs training-fold mean | draws |
|:---|---:|---:|---:|---:|
| P1 OLS (DAG-selected covariates) | 0.586 | +0.162 | **+0.204** | 300 |
| P5 QRF | 0.597 | +0.131 | +0.174 | 99 |
| P4 Foundation embeddings + QRF | 0.599 | +0.124 | +0.168 | 99 |
| P7 BHS | 0.613 | +0.084 | +0.130 | 150 |
| P6 Quantum KRR | 0.661 | −0.064 | −0.011 | 100 |
| P10 GAT (trained attention) | 0.672 | −0.101 | −0.046 | **8** |

RMSE is in `log1p(g/kg)` and is not comparable to a g/kg figure. All
three scores are pooled over the five folds (one ratio of summed
squares); the fold means quoted elsewhere in this README and in
[`vignette("edaphos-paper")`](https://hugomachadorodrigues.github.io/edaphos/articles/edaphos-paper.md)
can differ from them (P10: NSE −0.046 pooled, −0.131 as a fold mean).
The `draws` column is the ensemble each method actually got: they are
not equal, and a ranking that ignores that is comparing budgets. The P4
encoder sees a stack whose first channel is SoilGrids’ own estimate of
topsoil carbon; on its own that layer has no skill for this label
(`inst/extdata/p4_leakage_check.rds`), and a control encoder trained
without it scores no worse (NSE 0.202 against 0.182 for the published
encoder, same folds; `inst/extdata/p4_encoder_variants.rds`).

These folds carry a **68 km buffer**: training rows within that distance
of any test row are discarded, which cost 88 training rows across the
five folds — 2.0% of the fold-wise training rows, not of the 1,095
profiles — and raised the realised minimum training-to-test distance
from 15.2 km to 68.5 km on these 1,095 profiles. Blocking without a dead
zone under-states generalisation error (Roberts et al. 2017). The 68 km
width was originally justified by variogram ranges of the depth-function
parameters (55–68 km) that did not survive later corrections: on the 271
profiles of the in-biome depth sample, the two shape parameters have
ranges below the 30 km nearest lag and the two level parameters are
mostly nugget — see `data-raw/piml_parameter_variograms.R`. The width is
kept as a fixed design choice, and what it costs each method is measured
below.

**What the buffer is worth, measured rather than asserted.** Earlier
versions of this README stated that P10 GAT “went from RMSE 0.617 to
0.679 … dropping from fifth to last”. That comparison was made by hand,
was never scripted, and does not reproduce: it also predated the
correction of the Pillar-10 graph from Euclidean degrees to great-circle
kilometres, so it compared two different models.
`data-raw/buffer_effect.R` now runs both conditions in one loop with
identical settings (seeds, ensemble sizes, MCMC budget), so the only
difference is which training rows are discarded, and writes
`inst/extdata/buffer_effect.rds`. Fold-mean RMSE, five methods on
identical test blocks:

| Method | unbuffered | buffered | Δ | rank un. | rank buf. |
|:---|---:|---:|---:|---:|---:|
| P1 OLS (DAG-selected covariates) | 0.583 | 0.583 | −0.000 | 1 | 1 |
| P5 QRF | 0.588 | 0.592 | +0.004 | 2 | 2 |
| P7 BHS | 0.598 | 0.608 | +0.010 | 3 | 3 |
| P6 Quantum KRR | 0.661 | 0.659 | −0.002 | 4 | 4 |
| P10 GAT (trained attention) | 0.672 | 0.680 | +0.007 | 5 | 5 |

The buffer costs three of the five methods a little — the hierarchical
model most (+0.010), then the graph network (+0.007) — and P1 and P6
score marginally better with it. Every movement is inside fold-to-fold
noise, and **the ranking is identical either way**. An earlier version
of this table compared runs with unmatched settings and showed the graph
network paying most; with the settings matched, that does not appear.
The buffer stays because it is the right protocol, not because it
changes the answer. (P4 is scored in a separate harness and is absent
from this comparison rather than omitted quietly.)

**The honest reading.** Ordinary least squares on a DAG-selected
covariate subset is the strongest method here. None of the five more
elaborate pillars beats it on this task, and the spread between the top
four is small relative to the fold-to-fold variation. Two methods fall
below the achievable null, with or without the fold buffer — P6 and P10.

Note which null. The third column is skill against the mean of each
fold’s **training** rows, the null a deployed map could use. The second
is against the global mean, which is computed partly from the rows being
scored. The conventional per-fold R-squared uses a third and stricter
denominator still — the test fold’s own mean — and by that measure,
averaged over folds, two methods (P6 and P10) score negative. The
manuscript reported that third figure under the first’s name until
[`edaphos_nse()`](https://hugomachadorodrigues.github.io/edaphos/reference/edaphos_nse.md),
which requires the null as an argument, made the three impossible to
conflate.

**Two figures for P10, both correct.** The −0.046 above is a
fixed-configuration comparison with every method in the table at its
defaults. Under nested cross-validation with tuned hyperparameters and a
10-member ensemble, on the same buffered folds, the GAT reaches **NSE
+0.111 against a tuned QRF’s +0.161** (difference −0.050, 95 %
block-bootstrap CI \[−0.166, +0.026\], P(GAT ahead) = 0.148: tuning
narrows the gap, it does not close it). An earlier run reported the GAT
ahead (+0.184 against +0.165); it double-counted edges in hybrid graphs
and scored folds without the buffer, and both are fixed. Those answer
different questions: “how do the pillars compare out of the box” versus
“does a tuned GAT beat a tuned forest”. Runner:
`data-raw/pillar10_gat_tuning.R`; bundle
`inst/extdata/pillar10_gat_tuning.rds`.

**The torch backend, fixed.** An earlier `backend = "torch"` GAT trained
a linear head end-to-end with no input skip and no early stopping, and
scored NSE ≈ **−0.40** — worse than predicting the mean — on held-out
Cerrado nodes. Porting the R backend’s readout skip and best-validation
selection into it lifts it to NSE ≈ **0.52** across four 20 %-held-out
splits (OLS 0.55, R-GAT 0.54 on the same splits): competitive, not
superior. The default backend stays `"r"` — marginally better here and
dependency-free — while `"torch"` is now a correct, non-degenerate
alternative rather than a broken one.

**Earlier releases published a different table** — RMSE ≈ 14.1 g/kg and
R² of 0.034 / 0.064 / 0.070 for P4 / P5 / P7, described as a three-way
tie. Those figures came from the raw g/kg scale, where 11 profiles (1 %
of n) carry 48 % of the total sum of squares, and from an R² clamped at
zero that hid negative values in 21 of 30 method-fold cells. The P4 row
was additionally computed over a raster of
[`stats::rnorm()`](https://rdrr.io/r/stats/Normal.html) noise. They have
been withdrawn. `tests/testthat/test-headline-claims.R` now binds every
figure in this section to the shipped bundle.

Runners: `data-raw/benchmark_wosis_p4_p5_p7.R` and
`data-raw/benchmark_wosis_6pillar.R`; bundle
`inst/extdata/benchmark_wosis_6pillar.rds`.

**Provenance.** The WoSIS profiles were sampled between 1960 and 2010
(median 1982); the covariates are present-day products (SoilGrids 2020,
WorldClim 2.1, SRTM 2000, WorldCover 2020). Land cover is measured
roughly four decades after the median observation, so part of the
irreducible error is temporal mismatch rather than model inadequacy.

------------------------------------------------------------------------

## Cross-pillar bridges, a compiled kernel and Pillars 7–10

- Rcpp port of
  [`quantum_kernel()`](https://hugomachadorodrigues.github.io/edaphos/reference/quantum_kernel.md)
  — 10-50× speedup, machine-precision agreement with the R reference.
- Physics-informed quantum kernels (P2 × P6):
  [`piml_quantum_kernel()`](https://hugomachadorodrigues.github.io/edaphos/reference/piml_quantum_kernel.md) +
  [`piml_qkrr_fit()`](https://hugomachadorodrigues.github.io/edaphos/reference/piml_qkrr_fit.md)
  fuse ZZFeatureMap overlap with ODE-residual RBF similarity.
- Causal 4D time-varying effects (P1 × P3):
  [`causal_effect_time_varying()`](https://hugomachadorodrigues.github.io/edaphos/reference/causal_effect_time_varying.md)
  sliding-window backdoor + Mann-Kendall trend test + ggplot2
  trajectory.
- **Pillar 7 BHS** — Bayesian hierarchical spatial model via
  self-contained Gibbs sampler + optional
  [`spBayes::spLM`](https://finleya.github.io/spBayes/reference/spLM.html)
  backend. Profile-MLE phi for closed-form conditionals.
- **Pillar 8 Neural Operators** — 1-D Fourier Neural Operator (Li et
  al. 2021) and Deep Operator Network (Lu et al. 2021), trained with
  `backend = "torch"`. The pure-R fallback is a reference only: it
  freezes the spectral (FNO) and branch/trunk (DeepONet) layers and fits
  a random-feature readout, so it does **not** learn the operator. Both
  functions say so at call time.
- **Pillar 9 DDPM** — pedometric diffusion model for generative soil
  maps. Cosine schedule (Nichol & Dhariwal 2021) + score-matching loss +
  ancestral sampling, trained with `backend = "torch"`. The pure-R
  fallback is a reference sampler whose draws are over-dispersed and
  spatially incoherent;
  [`dm_fit()`](https://hugomachadorodrigues.github.io/edaphos/reference/dm_fit.md)
  says so at call time.
- **Pillar 10 GAT** — a Graph Attention Network (Velickovic et al. 2018)
  over WoSIS k-NN co-location graphs.

**Tooling now in place**: `src/` compiled Rcpp, `LinkingTo: Rcpp`,
`Dockerfile`, `_pkgdown.yml`, `cran-comments.md`,
`inst/rosc/submission.md`, `NEWS.md` reset to a single honest
development entry, and a test suite whose current size is reported under
[Testing and continuous
integration](#testing-and-continuous-integration).

## Packaging, reproducibility and two cross-pillar bridges

Work aimed at CRAN / rOpenSci readiness:

- **pkgdown documentation site** — `_pkgdown.yml` + GitHub Actions
  workflow; deployed at
  <https://hugomachadorodrigues.github.io/edaphos/>.
- **Docker reproducibility** — `Dockerfile` based on
  `rocker/geospatial:4.4.1` with libtorch + pinned CRAN snapshot +
  pre-downloaded `edaphos-cerrado-moco-v1` encoder. One-command
  reproducible environment.
- **Test-suite expansion** — 40+ tests for the LLM, IV, sensitivity and
  foundation-embedding code (`test-llm-benchmark.R`,
  `test-llm-annotation.R`, `test-causal-iv.R`,
  `test-causal-sensitivity.R`, `test-quantum-foundation.R`,
  `test-foundation-embed-coords.R`, plus tests for the two bridges
  below).
- **CRAN / rOpenSci prep** — `cran-comments.md`,
  `inst/rosc/submission.md` (pre-submission inquiry).
- **Zenodo release helper** — new
  [`edaphos_zenodo_release()`](https://hugomachadorodrigues.github.io/edaphos/reference/edaphos_zenodo_release.md)
  builds a deposit-ready bundle (package tarball + bundles + DataCite
  JSON + SHA-256 manifest + README).

### Two cross-pillar bridges

**Pillar 1 × Pillar 5 — Causal Active Learning.**
[`al_query_causal()`](https://hugomachadorodrigues.github.io/edaphos/reference/al_query_causal.md)
picks the next sample(s) that most reduce the variance of a **specific
causal effect** (not the generic predictive variance of classical AL).
Closed-form leverage heuristic + optional bootstrap-exact mode.

**Pillar 3 × Pillar 5 — Temporal Active Learning with EnKF feedback.**
[`al_query_temporal()`](https://hugomachadorodrigues.github.io/edaphos/reference/al_query_temporal.md)
ranks candidate cells by their Kalman-gain norm after the latest
assimilation step, with three combine modes (`gain`, `gain × SD`,
percentile-normalised).

------------------------------------------------------------------------

## Installation

``` r

# Core package (light: clhs + httr2 + jsonlite + ranger + stats)
remotes::install_github("HugoMachadoRodrigues/edaphos",
                         build_vignettes = TRUE)

# Optional heavy dependencies (Pillars 2 Neural ODE, 3, 4)
install.packages("torch");      torch::install_torch()

# Optional lightweight extras
install.packages("dagitty")       # Pillar 1 DAGs
install.packages("bnlearn")       # Pillar 1 structure learning
install.packages("dbarts")        # Pillar 1 BART estimator
install.packages("aqp")           # Pillar 2 example pedons
install.packages("terra")         # Pillar 3 / 4 raster stacks
install.packages("geodata")       # Pillar 5 live SoilGrids fetch

# Pillar 1 LLM backend (one of the three)
#  (a) LOCAL, recommended: Ollama + Gemma 4
#       https://ollama.com
#       ollama pull gemma4:latest
#  (b) OpenAI:       Sys.setenv(OPENAI_API_KEY = "...")
#  (c) Anthropic:    Sys.setenv(ANTHROPIC_API_KEY = "...")

# Pillar 6 optional quantum backend
install.packages("reticulate")    # for qiskit / qiskit-nature / PySCF bridge
```

The package imports only **five** CRAN packages (plus the base packages
`stats`, `tools` and `utils`) for its core functionality; every heavier
stack is opt-in via `Suggests` and is required only by the pillar that
uses it. This keeps the base install light and the scientific boundary
between pillars explicit.

------------------------------------------------------------------------

## The ten pillars at a glance

| \# | Pillar | Namespace | Status | Governing object |
|----|----|----|----|----|
| 1 | **Causal inference** | `causal_*` | ✅ v1.4.0 | Pedogenetic DAG $`G = (V, E)`$, backdoor-adjusted $`\beta_{x \to y}^{\text{do}}`$ \[[Pearl 2009](https://doi.org/10.1017/CBO9780511803161)\], Cinelli–Hazlett sensitivity, and [`causal_dag_test()`](https://hugomachadorodrigues.github.io/edaphos/reference/causal_dag_test.md) which falsifies the graph against the data. LLM knowledge-graph tooling is supplementary and is not used for any published result |
| 2 | **Physics-Informed ML** | `piml_*` | ✅ v1.1.0 | Pedogenetic ODE $`\dfrac{dy}{dz} = -\lambda_0 e^{-\mu z}(y - y_\infty)`$, solved in closed form and estimated in the identified coordinates $`(y_0, y(\infty), \kappa, \mu)`$; the derived advection-reaction alternative $`v\,\dfrac{dC}{dz} = I(z) - kC`$; Neural ODE $`\dfrac{dy}{dz} = f_\theta(z, y, \mathbf{x})`$ |
| 3 | **4D Pedometry** | `temporal_*` | ✅ v1.5.0 | Stacked ConvLSTM \[[Shi et al. 2015](https://arxiv.org/abs/1506.04214)\] with seq-to-seq + multi-step rollout + mass-balance physics loss; stochastic EnKF with Gaspari-Cohn localization |
| 4 | **Foundation Models** | `foundation_*` | ✅ v1.2.0 | SimCLR + MoCo v2 contrastive pre-training \[[He et al. 2020](https://arxiv.org/abs/1911.05722); [Chen et al. 2020b](https://arxiv.org/abs/2003.04297)\] on planetary-scale patches; **Zenodo-published Cerrado encoder** + fine-tune ensemble |
| 5 | **Autonomous Active Learning** | `al_*` | ✅ v1.1.0 | Hybrid policy $`\pi(\mathbf{x}) = \alpha\,\tilde u(\mathbf{x}) + (1-\alpha)\,\tilde d(\mathbf{x})`$ with PIML physics gate + BatchBALD |
| 6 | **Quantum ML** | `quantum_*` | ✅ v0.9.0 | ZZFeatureMap quantum kernel \[[Havlicek et al. 2019](https://doi.org/10.1038/s41586-019-0980-2)\] + Quantum Kernel Ridge Regression; **Qiskit VQE** with M3 / ZNE mitigation |
| 7 | **Bayesian Hierarchical Spatial** | `bhs_*` | ✅ | Hierarchical model $`y = X\beta + w + \varepsilon`$ with $`w \sim GP(0, \sigma^2 R(\phi))`$ \[[Banerjee et al. 2014](https://doi.org/10.1201/b17115)\]; conjugate Gibbs sampler with profile-MLE for the rate $`\phi`$ (RcppArmadillo backend); Bayesian kriging that propagates every posterior draw |
| 8 | **Neural Operators** | `no_*` | ✅ | Solution operator $`\mathcal{G}: u(z) \mapsto y(z)`$ between depth-function spaces — FNO $`(\mathcal{K}v)(z) = \mathcal{F}^{-1}(R_\theta \cdot \mathcal{F}v)(z)`$ \[[Li et al. 2021](https://openreview.net/forum?id=c8P9NQVtmnO)\] and DeepONet $`\sum_k b_k(u)\,t_k(z)`$ \[[Lu et al. 2021](https://doi.org/10.1038/s42256-021-00302-5)\]; off-grid depth queries |
| 9 | **Diffusion Models** | `dm_*` | ✅ | DDPM \[[Ho et al. 2020](https://arxiv.org/abs/2006.11239)\] over map patches: forward $`q(x_t \mid x_0) = N(\sqrt{\bar\alpha_t}x_0, (1-\bar\alpha_t)I)`$ on the cosine schedule \[[Nichol & Dhariwal 2021](https://proceedings.mlr.press/v139/nichol21a.html)\], denoiser $`\epsilon_\theta(x_t,t)`$, ancestral sampling with $`x_0`$ clipping |
| 10 | **Graph Neural Networks** | `gnn_*` | ✅ | GAT \[[Veličković et al. 2018](https://openreview.net/forum?id=rJXMpikCZ)\] on a k-NN co-location graph: $`\alpha_{ij} = \mathrm{softmax}_j(\mathrm{LeakyReLU}(a^\top[Wh_i \Vert Wh_j]))`$ by analytic reverse-mode gradients, transductive train mask, closed-form ridge readout |
| **🔗** | **Unified uncertainty API** | `uncertainty_*` | ✅ v1.6.0 | `edaphos_posterior` S3 class + [`uncertainty_calibrate()`](https://hugomachadorodrigues.github.io/edaphos/reference/uncertainty_calibrate.md) returning CRPS / PICP / MPIW / reliability diagram. **7 of the 10 pillars** carry an [`as_edaphos_posterior()`](https://hugomachadorodrigues.github.io/edaphos/reference/as_edaphos_posterior.md) method (1, 2, 3, 4, 5, 6, 7); pillars 8, 9 and 10 do not — see the note below |
| **🎬** | **Capstone vignette** | — | ✅ | “Capstone: a sampling decision under uncertainty in the Cerrado” — a demonstration of how six of the pillars’ APIs compose, partly on synthetic inputs, framed by [Zhang & Wadoux (2026)](https://doi.org/10.1111/ejss.70284) |

> **Which pillars reach the uncertainty API, and why three do not.**
> `methods("as_edaphos_posterior")` returns 12 methods covering pillars
> 1 through 7. Pillars 8 (neural operators), 9 (diffusion) and 10 (graph
> attention) have none, and this row previously claimed “every pillar”.
>
> For pillar 10 the omission is deliberate rather than pending. A fitted
> GAT exposes only `member_sd`, the spread between ensemble members that
> differ in their random seed. That is not a predictive distribution: it
> measures initialisation variance, and the function’s own documentation
> concedes that a ±1.96·sd band covers about a quarter of the profiles.
> Wrapping it in
> [`edaphos_posterior()`](https://hugomachadorodrigues.github.io/edaphos/reference/edaphos_posterior.md)
> would make a calibration number computable and meaningless. The
> benchmark instead builds an interval explicitly, as member spread plus
> a noise term whose scale is estimated by inner spatially blocked CV,
> and reports it as such
> ([`benchmark_fit_p10_gat()`](https://hugomachadorodrigues.github.io/edaphos/reference/benchmark_fit_p10_gat.md)).
> Even so, that interval carries no information about extrapolation
> distance — see `data-raw/interval_width_vs_extrapolation.R`, where its
> width correlates −0.08 with distance to the nearest training profile
> while its error correlates +0.11.
>
> Pillars 8 and 9 return field-valued objects (operator outputs, map
> patches), for which a per-site scalar posterior is the wrong shape;
> they are evaluated by their own task-appropriate diagnostics instead.

Every pillar ships with (i) a mathematically explicit governing object;
(ii) an R function family; (iii) one or more vignettes deriving the
object from first principles and demonstrating it on real or
reproducible synthetic data; and (iv) a `@references` entry in the
shared `vignettes/references.bib`.

------------------------------------------------------------------------

## Pillar 1 — Causal inference on a pedogenetic graph

### Motivation

The OLS `lm(soc ~ ndvi)` that every DSM pipeline runs *implicitly*
reports the *total* association, which inflates the direct NDVI → SOC
effect with every backdoor path through shared ancestors (in the example
below, topography and precipitation). Pillar 1 exposes this using
Pearl’s structural-causal-model apparatus \[[Pearl
2009](https://doi.org/10.1017/CBO9780511803161)\].

### Governing object

Given a pedogenetic Directed Acyclic Graph $`G = (V, E)`$, the
**backdoor-adjusted** direct effect of exposure $`X`$ on outcome $`Y`$
is

``` math
\beta_{x\to y}^{\text{do}} \;=\;
    \frac{\partial\,\mathbb{E}\bigl[Y \mid X=x,\, Z=z\bigr]}{\partial x},
\qquad
    Z \;\in\; \texttt{dagitty::adjustmentSets}(G,X,Y).
```

### Classical API

``` r

library(edaphos)
data(br_cerrado)

g   <- causal_cerrado_dag()
adj <- causal_adjustment_set(g, exposure = "ndvi", outcome = "soc")
adj
#> [1] "map_mm" "slope"  "twi"

fit <- causal_estimate_effect(
  br_cerrado, g,
  exposure = "ndvi", outcome = "soc",
  effect   = "direct"
)
fit
#> <edaphos_causal_effect>
#>   ndvi -> soc   (estimator: lm)
#>   adjustment set : {map_mm, slope, twi}
#>   direct effect  : 18.43   (95% CI: 14.61, 22.25)
#>   naive effect   : 49.36   (un-adjusted lm; adjusted - naive = -30.93)
```

The naive OLS over-reports NDVI’s effect on SOC by ~2.7× because the
association is confounded by shared topographic and climatic ancestors.
Blocking the three backdoor paths with `adjustmentSets()` recovers the
identified direct effect (18.4, 95% CI \[14.6, 22.3\]); the direct
effect written into the synthetic data-generating process
(`data-raw/prepare_br_cerrado.R`) is 20.0, inside that interval.

![Bar chart comparing naive vs. backdoor-adjusted effect of NDVI on
SOC](reference/figures/pillar1-causal.png)

### 🤖 From expert DAGs to LLM-driven Knowledge Graphs

The central scientific bottleneck of causal DSM is **DAG construction**.
Hand-drawing a DAG for every soil study is labour-intensive, subjective,
and rarely reproducible across researchers. Pillar 1 solves this by
treating the peer-reviewed soil literature as a first-class data source:
a **Large Language Model (LLM)** reads abstracts and returns structured
causal triples, which are then fused with the expert DAG.

This machinery **directly operationalises condition 1 of [Zhang & Wadoux
(2026)](https://doi.org/10.1111/ejss.70284)** — “an explicit causal
model” — at the scale of the literature instead of the individual
expert.

#### Why Gemma 4?

As of v1.5.0 the default LLM backend is **Google DeepMind’s Gemma 4**,
served locally through [Ollama](https://ollama.com). Four properties
made Gemma 4 the right choice for causal-KG extraction in pedology:

1.  **Scientific reasoning competence.** Gemma 4 inherits the
    instruction-tuned reasoning of the Gemma family and performs well on
    benchmarks involving multi-hop causal language (MMLU
    “social-sciences” & “high-school-biology” subsets).
2.  **Open weights, open license.** Unlike GPT or Claude, Gemma 4 can be
    audited, fine-tuned, and redistributed — essential for reproducible
    open science.
3.  **Local, zero-cost inference.** The default `gemma4:latest` (~7-9 B
    parameters) runs on a laptop MPS / CPU; the larger `gemma4:26b` runs
    on a single-GPU workstation. No per-token cost means a 10 k-abstract
    corpus is extracted overnight for free.
4.  **Deterministic extraction with `format="json"`.** Ollama’s
    constrained JSON output mode removes the stochastic boilerplate that
    plagues free-text LLM parsers.

#### The extractor prompt

`edaphos` uses a single tight prompt, shared across all three backends
for exact parity:

``` text
You are a causal-inference expert annotating pedology and soil-science
literature.

Your task: extract the explicit causal claims made by the passage
below. Return a JSON object with a single key "claims" whose value
is an array. Each array element must be an object with four fields:
  - cause      : the causal variable (lower snake_case)
  - effect     : the effect variable (lower snake_case)
  - evidence   : a short (max 180 characters) quotation from the
                 passage that supports the claim
  - confidence : a number in [0, 1] reflecting how definitive the
                 evidence is (0.9 = unambiguous causal phrasing,
                 0.5 = suggestive, 0.2 = speculative)

Only extract claims that are EXPLICITLY SUPPORTED by the passage.
Do not invent relationships. Return an empty array if none are
present. Use canonical pedometric vocabulary when possible:
  precipitation, mean_annual_precipitation, temperature, elevation,
  slope, aspect, twi, clay, sand, silt, soc, ph, cec, bulk_density,
  parent_material, land_use, vegetation, ndvi, erosion, weathering.

Output JSON object only, no prose, no markdown fences.
```

The canonical-vocabulary constraint is what lets thousands of abstracts
converge on a clean DAG instead of a tangle of synonyms.

#### Single-abstract ingestion

``` r

kg <- causal_kg_new()

kg <- causal_llm_ingest_abstract(
  kg,
  abstract = "In Cerrado Oxisols, higher mean annual precipitation
              drives organic-matter accumulation; steeper slopes
              enhance erosional SOC loss; long-standing native
              vegetation elevates topsoil nitrogen relative to
              converted pasture.",
  source   = "Ferreira 2021",
  backend  = "ollama",
  model    = "gemma4:latest"
)

causal_augment_diff(causal_cerrado_dag(),
                    causal_augment_dag(causal_cerrado_dag(), kg,
                                       min_confidence = 0.7))
#>                        cause   effect origin
#> 1                       elev   map_mm   base
#> 2                       elev    slope   base
#> ...
#> 8  mean_annual_precipitation      soc     kg
#> ...
#> 15                vegetation nitrogen     kg
# Output from qwen3.6:latest and llama3.1:8b (identical, 2026-12-09):
# two of the three claims clear min_confidence = 0.7. The edges an LLM
# proposes depend on the model, so other models can return others.
```

Ten simulated Cerrado-pedology abstracts (invented citation keys, no
DOIs) and their Gemma-4 extractions ship in
`inst/extdata/cerrado_abstracts.jsonl` +
`inst/extdata/cerrado_claims.jsonl`, so the vignette builds fully
offline on CI.

#### 📈 Ingesting larger corpora

Three additions let the extractor run over larger corpora:

- **Paginated corpus clients.**
  [`causal_corpus_scielo()`](https://hugomachadorodrigues.github.io/edaphos/reference/causal_corpus_scielo.md)
  and
  [`causal_corpus_openalex()`](https://hugomachadorodrigues.github.io/edaphos/reference/causal_corpus_openalex.md)
  page through keyless public APIs, returning thousands of abstracts per
  call;
  [`causal_corpus_deduplicate()`](https://hugomachadorodrigues.github.io/edaphos/reference/causal_corpus_deduplicate.md)
  collapses DOI + title duplicates.
- **Resumable cached ingestion.**
  [`causal_llm_ingest_corpus()`](https://hugomachadorodrigues.github.io/edaphos/reference/causal_llm_ingest_corpus.md)
  takes `cache_dir` and `max_retries`. Every abstract is MD5-hashed and
  its extracted claims written to one JSON per hash; re-runs
  short-circuit to the cache; exhausted retries are recorded in
  `attr(kg, "failed")`.
- **Live AGROVOC SPARQL alignment.**
  [`causal_ontology_agrovoc_align_batch()`](https://hugomachadorodrigues.github.io/edaphos/reference/causal_ontology_agrovoc_align_batch.md)
  resolves KG labels against FAO’s live AGROVOC SPARQL endpoint via
  [`httr2::req_perform_parallel()`](https://httr2.r-lib.org/reference/req_perform_parallel.html)
  with on-disk caching — typically 5× wall-clock speedup at
  `max_active = 5`, near-instant on re-runs.

A **100-abstract production run** (three OpenAlex queries, deduplicated,
Gemma-4-extracted, AGROVOC-aligned) is reproduced end-to-end by
`data-raw/run_large_corpus.R`, which builds the corpus into your own
cache. The corpus is **not shipped**: its evidence strings are verbatim
extracts from copyrighted journal abstracts, which this package cannot
redistribute under MIT.

#### 🗳️ Multi-extractor LLM voting

A single LLM backend inherits that model’s idiosyncrasies.
[`causal_llm_vote()`](https://hugomachadorodrigues.github.io/edaphos/reference/causal_llm_vote.md)
runs several backends on the same abstract and resolves disagreements by
one of three rules. The cloud vendors have not been compared here,
because no paid API was called; three local Ollama models have been, and
on them weighting each vote by the model’s measured precision beat a
plain majority (see “Multi-backend LLM extraction” below):

``` r

cons <- causal_llm_vote(
  abstract = "Higher MAP drives SOC in Cerrado...",
  backends = list(
    list(backend = "ollama", model = "qwen3.6:latest"),
    list(backend = "ollama", model = "gemma4:latest"),
    list(backend = "ollama", model = "llama3.1:8b")
  ),
  voting  = "weighted",                 # or "majority" / "intersection"
  weights = causal_llm_vote_weights()   # precision on the v2 gold standard
)
# Cloud backends plug in the same way, e.g.
#   list(backend = "openai",    model = "gpt-4o-mini")
#   list(backend = "anthropic", model = "claude-sonnet-4-6")
```

The formal resolution rule for majority voting is

``` math
\text{claim}\,(c \to e) \in C_{\text{cons}} \;\iff\;
    \bigl|\{b \in B \,:\, (c \to e) \in C_b\}\bigr| \;\ge\; \lceil |B|/2 \rceil,
```

with confidence set to the per-backend mean over the voters that agreed.
[`causal_llm_ingest_abstract_voted()`](https://hugomachadorodrigues.github.io/edaphos/reference/causal_llm_ingest_abstract_voted.md)
runs the vote and adds the consensus edges to the KG in one call,
tagging `source` with both the paper and the backends that agreed.

#### 📂 Persistence, Turtle export and audit

Pillar 1 is not just an in-memory toy:

- **[`causal_kg_save()`](https://hugomachadorodrigues.github.io/edaphos/reference/causal_kg_save.md)
  /
  [`causal_kg_load()`](https://hugomachadorodrigues.github.io/edaphos/reference/causal_kg_load.md)**
  — serialise through the tidy edge list (not through `igraph`’s raw C
  layout), guaranteeing portability across `igraph` versions and
  byte-reproducibility.
- **[`causal_kg_to_turtle()`](https://hugomachadorodrigues.github.io/edaphos/reference/causal_kg_to_turtle.md)**
  — emits a W3C-conformant RDF 1.1 Turtle document with reified
  `rdf:Statement`s, parseable by rdflib, Jena, Oxigraph, Blazegraph,
  GraphDB or Virtuoso. Pure R, zero RDF dependencies.
- **[`causal_kg_rank_edges()`](https://hugomachadorodrigues.github.io/edaphos/reference/causal_kg_rank_edges.md)**
  — collapses to unique `(cause, effect)` pairs, ranks by
  `(n_sources, mean_confidence, agrovoc_support)`. Answers “which causal
  claims are supported by the most independent papers?” in one call.
- **[`causal_structure_learn()`](https://hugomachadorodrigues.github.io/edaphos/reference/causal_structure_learn.md)**
  (v1.1.0) — bottom-up DAG learning from data via four `bnlearn`
  algorithms (`hc`, `tabu`, `pc-stable`, `mmhc`) with whitelist /
  blacklist of pedological priors + bootstrap edge strengths.

### Real-data results: 1 096 Cerrado profiles

We estimate backdoor-**adjusted associations** — not identified causal
effects — on **1 096 real WoSIS topsoil profiles** inside the IBGE
(2019) Cerrado biome polygon (shallowest horizon starting at 0 cm and
ending at 5–30 cm, positional uncertainty ≤ 2 km, exact duplicates
removed), with covariates drawn from WorldClim 2.1, SoilGrids 2.0 and
ESA WorldCover 2020 tree cover (see
`data-raw/causal_cerrado_real_rebuild.R`). Following [Zhang & Wadoux
(2026)](https://doi.org/10.1111/ejss.70284), we do not claim causal
sufficiency; instead each effect carries a Cinelli–Hazlett **robustness
value (RV)**: the share of residual variance an unobserved confounder
would need to explain in *both* exposure and outcome to drive the
estimate to zero. Confidence intervals are a block bootstrap (B = 500)
over 20 k-means spatial clusters. Every figure below is reproduced from
the shipped `causal_cerrado_real_v2.rds` and pinned by
`test-causal-real-bundle.R`.

| Exposure | Naive β | Adjusted β | 95% CI | Significant? | RV |
|:---|---:|---:|:--:|:--:|---:|
| MAP (g/kg per mm) | 0.0074 | **0.0076** | \[0.0013, 0.0146\] | yes | 0.10 |
| MAT (g/kg per °C) | −0.391 | **−0.347** | \[−1.23, 1.09\] | no | 0.04 |
| Tree cover (g/kg per 0–1) | 0.619 | **1.442** | \[−2.00, 5.62\] | no | 0.03 |
| Clay (g/kg per %) | 0.512 | **0.538** | \[0.38, 0.73\] | yes | 0.25 |

Two associations survive as robust and mechanistically coherent:
**precipitation** and **clay content** both raise topsoil carbon; a
confounder would need to explain about 10% (precipitation) and 25%
(clay) of residual variance to overturn them. The temperature effect has
the expected (decomposition) sign but is not distinguishable from zero.
**Tree cover** is not distinguishable from zero either way. Earlier
versions of this README presented it as a confounding demonstration — a
naive 2.86 collapsing to 0.35 after climate adjustment — but that came
from a rectangular extract that reached beyond the biome. Inside the
polygon, adjustment moves the estimate *away* from zero, and no
confounding is demonstrated. Each effect is returned as an
`edaphos_posterior`, so
[`uncertainty_calibrate()`](https://hugomachadorodrigues.github.io/edaphos/reference/uncertainty_calibrate.md)
applies uniformly (see [§9](#unified-uncertainty-api-v160)).

### Causal-discovery trio: expert × LLM × data-driven

[`vignette("causal-discovery-trio")`](https://hugomachadorodrigues.github.io/edaphos/articles/causal-discovery-trio.md)
asks a harder question: **do the three DAG-construction strategies in
Pillar 1 agree?** Running all five methods on the same 1 095 WoSIS
profiles:

| Comparison                    | Structural Hamming Distance |
|:------------------------------|----------------------------:|
| Expert ↔︎ LLM-augmented        |                       **0** |
| bnlearn `hc` ↔︎ bnlearn `tabu` |                       **0** |
| bnlearn `pc-stable` ↔︎ `hc`    |                          12 |
| Expert ↔︎ bnlearn `hc`         |                      **29** |

**The LLM adds nothing here, and that is the informative result.** Of
the 30 claims in `inst/extdata/cerrado_claims.jsonl`, only 3 have both
endpoints expressible among the 10 WoSIS covariates, and all 3 were
already in the expert DAG. The 32 remaining distinct concepts —
`decomposition`, `primary_mineral_dissolution`, `argillic_horizon`,
`root_input`, `effective_cation_exchange_capacity`, `twi` and others —
have no counterpart in the covariate set. The extractor is not the
bottleneck; the covariate set is.

Earlier releases reported `SHD(Expert, LLM-augmented) = 2` and read it
as the LLM being “conservative”. That figure came from six edges typed
by hand into `data-raw/causal_discovery_benchmark.R`, carrying
confidences (0.90, 0.82, 0.78, 0.75, 0.72, 0.71) that appear in no file
in this package — every shipped claim has confidence 0.9. Those edges
have been withdrawn; the benchmark now derives its edge set from the
claims file through an explicit concept → column mapping that is
validated against the columns which actually exist.

The finding that survives is the disagreement between expert and
data-driven structure. The backdoor adjustment set for MAP → SOC is **5
covariates** under the expert DAG (`slope`, `wc_bio_01`,
`wc_landcover_cropland`, `wc_landcover_grassland`, `wc_landcover_trees`)
but **1** under `pc-stable` (`wc_bio_01`) and 2 under `hc`/`tabu`. That
difference directly changes the identified effect, so the three
strategies are **complementary**, not substitutable, and the vignette
recommends reporting the sensitivity rather than picking one.

📖 Vignettes:
[`vignette("pillar1-causal")`](https://hugomachadorodrigues.github.io/edaphos/articles/pillar1-causal.md),
[`vignette("causal-discovery-trio")`](https://hugomachadorodrigues.github.io/edaphos/articles/causal-discovery-trio.md).
The real-data Cerrado application ships as the bundled
`causal_cerrado_real_v2.rds` and is exercised from
[`vignette("edaphos-paper")`](https://hugomachadorodrigues.github.io/edaphos/articles/edaphos-paper.md)
and
[`vignette("pillar1-pillar4-iv")`](https://hugomachadorodrigues.github.io/edaphos/articles/pillar1-pillar4-iv.md);
it has no vignette of its own.

### Multi-backend LLM extraction: harness, not vendor comparison

Pillar 1’s extractor can be driven by three backends (local Ollama,
OpenAI, Anthropic) through
[`causal_llm_extract()`](https://hugomachadorodrigues.github.io/edaphos/reference/causal_llm_extract.md),
and
[`causal_llm_vote()`](https://hugomachadorodrigues.github.io/edaphos/reference/causal_llm_vote.md)
combines them. A seed gold standard of **30 synthetic Cerrado abstracts
× 72 annotated causal claims**
(`inst/extdata/cerrado_gold_standard_v1.jsonl`) is shipped so the
scoring harness can be exercised offline. The abstracts were written for
the purpose, not drawn from the literature. A second gold standard on
real text, `inst/extdata/cerrado_gold_standard_v2.jsonl`, holds 350
claims over 169 of its 260 open-licence abstracts (the other 91 carry
none), with every review decision in
`inst/extdata/cerrado_gold_v2_review_audit.csv`.

**No measured vendor comparison is published here.** The shipped bundle
`inst/extdata/llm_benchmark_results.rds` carries `mode = "simulated"`:
it is the output of
[`llm_benchmark_simulate()`](https://hugomachadorodrigues.github.io/edaphos/reference/llm_benchmark_simulate.md),
a deterministic noise model whose precision, recall, latency and cost
are *inputs* supplied by the caller (see the `sim_args` list in
`data-raw/llm_benchmark_run.R`). Earlier releases of this README
presented those inputs as a measured head-to-head table of Gemma,
GPT-4o-mini and Claude scores. No API was ever called to produce them,
so the table has been withdrawn.

A measured benchmark does exist for **local** models: three Ollama
models (`gemma4:latest`, `llama3.1:8b`, `qwen3.6:latest`) scored against
the v2 gold standard, built by `data-raw/llm_benchmark_v2_run.R` and
shipped as `inst/extdata/llm_benchmark_v2.rds`. It compares local
models, not vendors.

Voting across those three models was scored on the same gold standard
(`data-raw/llm_vote_benchmark.R`, pre-declared, shipped as
`inst/extdata/llm_vote_benchmark.rds`). A plain 2-of-3 majority throws
most true claims away (F1 0.174), because the weakest model rarely
agrees with the others. Weighting each vote by the model’s measured
precision, with the weights cross-fitted so no abstract is scored by
weights measured on it, reaches F1 0.394, ahead of the majority by 0.220
(paired 95% interval 0.159 to 0.282) and level with the best model alone
(+0.017, interval −0.009 to +0.042). That weighted rule is now the
default of
[`causal_llm_ingest_abstract_voted()`](https://hugomachadorodrigues.github.io/edaphos/reference/causal_llm_ingest_abstract_voted.md);
[`causal_llm_vote_weights()`](https://hugomachadorodrigues.github.io/edaphos/reference/causal_llm_vote_weights.md)
returns the calibrated weights.

What the simulated bundle legitimately demonstrates is that the harness
works end to end: scoring against the gold standard, pairwise agreement,
cost and latency accounting, and the voting rules all run
deterministically in CI without network access or API keys.

To produce a real comparison, set `EDAPHOS_USE_REAL_LLM=1`, provide the
API keys, and re-run `data-raw/llm_benchmark_run.R`; the bundle it
writes will carry `mode = "real"`, and
`tests/testthat/test-headline-claims.R` will then permit a
vendor-attributed table in this section.

📖 Vignette:
[`vignette("llm-annotation-workflow")`](https://hugomachadorodrigues.github.io/edaphos/articles/llm-annotation-workflow.md).
The benchmark itself ships as `llm_benchmark_results.rds` +
`cerrado_gold_standard_v1.jsonl`; there is no package vignette for it,
only the web-only [LLM-KG benchmark
article](https://hugomachadorodrigues.github.io/edaphos/articles/llm-kg-benchmark.html).

### Annotation tool: pre-annotation + Shiny review UI

The benchmark harness was built on a 72-claim synthetic seed; a
publication-grade evaluation needs a few hundred claims on real text.
The package ships **two-phase annotation tooling** for that, and it
produced the 350-claim `cerrado_gold_standard_v2.jsonl` described above:

``` r

# 1. LLM drafts one set of claims per abstract (~25 min for 100 abs.)
edaphos::llm_preannotate(
  corpus      = "cerrado_corpus_openalex.jsonl",
  backend     = "ollama",       # or "simulator" if Ollama absent
  model       = "gemma4:latest",
  output_path = "draft_gold_v2.jsonl",
  cache_dir   = "~/.cache/edaphos_annotation"
)

# 2. Shiny reviewer — pedologist accepts / edits / rejects / adds
edaphos::llm_annotation_launch(
  draft_path  = "draft_gold_v2.jsonl",
  output_path = "reviewed_gold_v2.jsonl",
  keyboard_shortcuts = TRUE
)

# 3. Export: drops rejected / untouched drafts + validates schema
edaphos::llm_annotation_export(
  reviewed_path = "reviewed_gold_v2.jsonl",
  output_path   = "cerrado_gold_standard_v2_final.jsonl"
)
```

The Shiny app has keyboard shortcuts (`n` = next, `a` = accept all,
`1..9` = toggle per-claim accept) so a trained annotator processes ~2
abstracts/minute on simple cases. Every action writes to disk;
interrupted sessions resume exactly where they left off.

📖 Vignette:
[`vignette("llm-annotation-workflow")`](https://hugomachadorodrigues.github.io/edaphos/articles/llm-annotation-workflow.md).

### App polish, OpenAlex corpus fetcher, Zenodo bundler

Four quality-of-life additions to the annotation tool:

1.  **Real-corpus fetcher** — `data-raw/cerrado_corpus_v2_fetch.R` hits
    6 orthogonal OpenAlex queries on Cerrado pedogenesis, deduplicates
    (DOI + title), applies length and year filters, and writes a JSONL
    corpus of up to 150 real abstracts in the schema that
    [`llm_preannotate()`](https://hugomachadorodrigues.github.io/edaphos/reference/llm_preannotate.md)
    consumes. `EDAPHOS_CORPUS_MAILTO` env-var lands you in OpenAlex’s
    polite pool (~10 req/s) for free.

2.  **DAG preview tab** — the Shiny reviewer now has a live
    `DiagrammeR`-rendered DAG of all accepted claims, with a
    `min_support` slider, edge colour by polarity (green/red), edge
    width by mean confidence, and an optional labels toggle. You see the
    KG emerging as you annotate.

3.  **Dark mode** — a `bslib` theme toggle in the sidebar (uses the
    native `input_dark_mode()` control, switches between Flatly and
    Darkly bootswatch themes). Respects your OS preference and repaints
    the whole UI on change, including the claim-row status colours.

4.  **Zenodo packager** — new tab “Publish” + exported function
    [`llm_annotation_to_zenodo()`](https://hugomachadorodrigues.github.io/edaphos/reference/llm_annotation_to_zenodo.md)
    that builds a deposit-ready bundle:

        zenodo_package/
          ├── gold_standard.jsonl    (cleaned JSONL)
          ├── kg.ttl                 (RDF 1.1 Turtle)
          ├── metadata.json          (DataCite-compatible)
          └── README.md              (provenance + citation)
        zenodo_package.zip           (upload-ready archive)

    Upload to [zenodo.org/deposit/new](https://zenodo.org/deposit/new)
    and mint your own DOI for the KG as a standalone research artefact.

### Foundation embeddings as causal instrumental variables

The **Pillar 1 × Pillar 4 bridge**. Backdoor adjustment (Pillar 1)
identifies causal effects only under **causal sufficiency** — all
confounders observed. When unobserved confounders `U` remain, the
adjusted estimator is biased:

``` math
\hat{\beta}_{\text{backdoor}} = \beta_{\text{true}} + \text{bias}(U)
```

**Instrumental variables** (IVs) identify effects under a different set
of assumptions \[@Wooldridge2010\]:

1.  **Relevance**: $`\text{Cov}(Z, X) \neq 0`$
2.  **Exclusion**: $`Z \to Y`$ only through $`X`$
3.  **Unconfoundedness**: $`Z \perp U`$

The MoCo v2 encoder (Pillar 4), trained contrastively on landscape
patches *without ever seeing SOC*, is a natural IV candidate: it
captures landscape-scale structure orthogonal to the named confounders
in the DAG.

``` r

# 2SLS with foundation-model embeddings as instruments
iv_fit <- edaphos::causal_iv_from_embeddings(
  data       = cerrado_profiles,
  embeddings = foundation_embeddings,    # (n x 128) MoCo v2 output
  exposure   = "map",
  outcome    = "soc",
  covariates = c("mat","slope","elev","clay","sand","bd","trees"),
  n_pcs      = 5L   # top-5 PCs as instruments
)
iv_fit
#> <edaphos_causal_iv>
#>   map -> soc  (estimator: 2SLS, n = 3020)
#>   instruments : PC_1, PC_2, PC_3, PC_4, PC_5
#>   effect      : 0.0039  (OLS 0.0063; backdoor OLS 0.0075)
#>   stage-1 F   : 1955   (instruments very relevant)
#>   Sargan J    : p = 3.4e-13   (over-identification rejected)
```

**Synthetic DGP validation (known truth β = 1.5):**

| Estimator         |        β̂ |       95% CI       |
|:------------------|---------:|:------------------:|
| OLS (biased by U) |     1.82 |   \[1.77, 1.87\]   |
| **2SLS (IV)**     | **1.46** | **\[1.39, 1.53\]** |
| True              |     1.50 |         —          |

The synthetic check confirms the estimator recovers a known truth when
its assumptions hold. The real-data result is a **negative** one, and
that is the point. The MoCo v2 encoder here is real — 7 channels, 12 000
tiles, 3 000 epochs on-device (Metal), InfoNCE 7.2 → 5.2 — not a proxy.
Its embedding PCs are *extremely* relevant instruments (stage-1 F ≈ 1
955, covariate-adjusted 2SLS), yet they decisively **fail the Sargan
over-identification test** (p ≈ 3 × 10⁻¹³). A learned landscape
representation does not manufacture a valid instrument: it encodes
climate, terrain, soil and vegetation together, so it reaches SOC
through many paths and violates the exclusion restriction. This is the
empirical face of [Zhang & Wadoux
(2026)](https://doi.org/10.1111/ejss.70284)’s argument that causal
sufficiency — and, here, instrument validity — is seldom achievable in
DSM from observational data. IV does not rescue identification; the
honest report is the failed test, not a headline effect.

📖 Vignette:
[`vignette("pillar1-pillar4-iv")`](https://hugomachadorodrigues.github.io/edaphos/articles/pillar1-pillar4-iv.md).

### Foundation-model embeddings as instruments: what the Sargan test actually says

Two functions close the loop from the identification argument to
empirical evidence:

- **`foundation_embed_at_coords(moco, coords, stack, dataset, ...)`**
  extracts one embedding per query coordinate by cutting a
  `patch_size x patch_size` window, normalising, and running the encoder
  forward — 17 s for 1 095 WoSIS profiles on Apple M1 Max MPS.
- **`foundation_build_cerrado_stack(bbox, ...)`** assembles the
  31-channel SoilGrids + WorldClim + SRTM stack the encoder was trained
  on (measured: 1.84 GB downloaded, 3.0 min, cached to disk).

Using the Zenodo-published `edaphos-cerrado-moco-v1` encoder on the 1
095 Cerrado profiles, at the encoder’s native 0.01-deg grid:

| Exposure         | Stage-1 F |   Sargan p | Over-identification |
|:-----------------|----------:|-----------:|:--------------------|
| MAP → SOC        |       815 | 5.8 × 10⁻⁸ | rejected            |
| Tree cover → SOC |      15.5 |       0.47 | not rejected        |
| Clay → SOC       |      14.5 | 8.8 × 10⁻⁸ | rejected            |

**The instruments fail for two of the three exposures.** Every first
stage clears the conventional F = 10, so the embeddings are relevant;
the over-identification test rejects exclusion for MAP and for clay. For
tree cover it does not reject, but a test that does not reject does not
establish validity, and the 2SLS estimate (β = 73.4 g/kg per unit of
tree-cover fraction) is eleven times the backdoor-OLS estimate (6.54).
It should not be read as an effect.

**Three things to know about these numbers.**

1.  *They use the encoder’s own training normalisation*, read from the
    `metadata.json` published with its weights
    ([`foundation_weights_norm_stats()`](https://hugomachadorodrigues.github.io/edaphos/reference/foundation_weights_norm_stats.md)).
    Until November 2026 this README said that normalisation had never
    been saved, and the run standardised each channel over this area
    instead. It had been saved, in the Zenodo deposit. Under that
    approximation MAP had passed the Sargan test (p = 0.25); with the
    training normalisation it is rejected.
2.  *The area of interest exceeds the training region.* The WoSIS
    profiles span 18.4° × 21.9°; the encoder was trained on the Cerrado
    core, 10° × 13°. The bundle records `aoi_exceeds_training = TRUE`.
    23.5 % of the encoder’s 64 backbone channels are dead (exactly zero
    after post-ReLU average pooling) on this input.
3.  *These are single-run values* of one encoder, with no resampling.

**The larger analysis agrees.** With the encoder retrained on the real
covariate stack and 3,020 profiles
(`inst/extdata/causal_iv_cerrado.rds`, the analysis
[`vignette("pillar1-pillar4-iv")`](https://hugomachadorodrigues.github.io/edaphos/articles/pillar1-pillar4-iv.md)
reports), the Sargan test rejects for all three exposures (p ≈ 3 ×
10⁻¹³; section above).

Earlier releases of this README reported Sargan p of 0.343 / 0.283 /
0.424 for the three exposures and concluded that the test passed for all
of them. Those figures were produced with the normalisation placeholder
`means = 0`, `sds = 1`, which fed raw geophysical magnitudes into a
network trained on standardised inputs and killed about half its
channels. They have been withdrawn and replaced by the table above.
`tests/testthat/test-headline-claims.R` now asserts every figure in this
section against the shipped `inst/extdata/causal_iv_cerrado_real.rds`,
so the two cannot drift apart again.

### Cinelli & Hazlett (2020) sensitivity analysis

The Sargan test validates instrument *exclusion*; sensitivity analysis
quantifies *robustness to residual confounding* after the fact.
Following \[@CinelliHazlett2020\] we compute the **Robustness Value
(RV)**: the minimum partial R² that an unobserved confounder would need
to have with *both* X and Y to zero out the estimate.

``` r

# Any of the following produces a RV summary
s <- edaphos::causal_sensitivity_summary(effect = 0.00769,
                                           se     = 0.00271,
                                           df     = 1084)
s$rv         # -> 0.083   (8.3% of residual variance)
s$rv_alpha   # -> 0.026   (threshold for significance loss)

# Or wrap an `lm` / `edaphos_causal_iv`:
edaphos::causal_sensitivity_from_lm(fit, exposure = "map")
edaphos::causal_sensitivity_from_iv(iv_fit)
```

**Robustness table on the 1 095 Cerrado profiles**
(`inst/extdata/causal_sensitivity_cerrado.rds`, built by
`data-raw/causal_sensitivity_run.R`; the IV rows come from
`causal_iv_cerrado_real.rds`, whose instruments are embeddings of the
real SoilGrids/WorldClim/SRTM stack):

| Exposure   | Estimator       |      β̂ |    **RV** | RV @ 5% |
|:-----------|:----------------|-------:|----------:|--------:|
| MAP (mm/a) | Naive OLS       | 0.0072 |  **9.2%** |    3.7% |
| MAP (mm/a) | Backdoor OLS    | 0.0077 |  **8.3%** |    2.6% |
| MAP (mm/a) | Real MoCo v1 IV | 0.0080 |  **7.7%** |    2.0% |
| Tree cover | Naive OLS       |  0.898 |  **1.5%** |    0.0% |
| Tree cover | Backdoor OLS    |   6.54 |  **6.3%** |    0.5% |
| Tree cover | Real MoCo v1 IV |   73.4 | **14.5%** |    9.2% |
| Clay (%)   | Naive OLS       |  0.526 | **24.4%** |   19.8% |
| Clay (%)   | Backdoor OLS    |  0.192 |  **5.0%** |    0.0% |
| Clay (%)   | Real MoCo v1 IV | −0.153 |  **1.0%** |    0.0% |

Tree cover is a fraction from 0 to 1, so its effects are per unit of
fraction (per 100 percentage points).

**Scientific finding.** *The largest robustness value in the Cerrado
stack is Clay → SOC under Naive OLS* (RV = 24%), but it shrinks to 5%
once the backdoor set is adjusted for, so most of it is confounding
rather than effect. MAP → SOC is the most stable across estimators (RV
8–9%). The IV rows need reading next to the instrument tests above: for
MAP and clay the Sargan test rejects the instruments, and for tree cover
the estimate is eleven times the backdoor one, so none of the three IV
rows should be read as an effect. An earlier version of this table used
IV rows from a synthetic covariate stack, and a later one used the real
stack with an approximate normalisation; both were rebuilt with
`data-raw/causal_iv_benchmark_real.R` (`EDAPHOS_IV_REAL_STACK=1`).

The package was validated against the published Cinelli-Hazlett Theorem
4.4 example to four decimal places (RV = 0.1810 expected, 0.1810
computed).

------------------------------------------------------------------------

## Pillar 2 — Physics-Informed ML

### Motivation

Classical depth-harmonisation uses **equal-area splines** \[[Bishop et
al. 1999](https://doi.org/10.1016/S0016-7061(99)00003-8)\] — a purely
mathematical object disconnected from pedogenesis. Pillar 2 replaces the
spline with a *physics-informed* kinetic of clay illuviation /
organic-matter decay, parameterised either analytically or by a neural
network and integrated end-to-end.

**Alignment with [Zhang & Wadoux
(2026)](https://doi.org/10.1111/ejss.70284).** The pedogenetic ODE is
the closest this package comes to their **generative causality**: the
soil property arises from a process the modeller writes down, which is
their condition 1 (an explicit model). It does *not* satisfy their
condition 3, faithfulness — that is a property of the data relative to a
graph, not of an equation, and the DAG this package ships fails its own
implied-independence test (see
[`causal_dag_test()`](https://hugomachadorodrigues.github.io/edaphos/reference/causal_dag_test.md)).
Earlier versions of this README claimed both conditions; the claim about
faithfulness was a category error.

Note also that the equation in this section is not itself derived from a
process: it is the Russell & Moore (1968) exponential depth function
with a fourth shape parameter.
[`piml_profile_fit_mechanistic()`](https://hugomachadorodrigues.github.io/edaphos/reference/piml_profile_fit_mechanistic.md)
is the derived alternative, from the steady-state advection-reaction
balance, and on real multi-horizon profiles it is also the more accurate
of the two.

### Governing object

Depth-dependent translocation toward an equilibrium coordinate
$`y_\infty`$ — which, because the rate decays with depth, is **not** the
value the profile reaches (see the note below the equation),

``` math
\frac{dy}{dz} \;=\; -\,\lambda_0\,e^{-\mu z}\,\bigl(y(z) - y_\infty\bigr)
\qquad\text{(parametric)}
\qquad\text{or}\qquad
\frac{dy}{dz} \;=\; f_\theta\bigl(z, y, \mathbf{x}\bigr)
\qquad\text{(Neural ODE).}
```

The **parametric** form is separable, so it is solved in closed form
rather than integrated numerically, and fitted through a horizon-average
observation operator; the **Neural ODE** form uses a fixed-step
Runge-Kutta integrator in `torch` so training back-propagates through
the whole trajectory \[[Chen et
al. 2018](https://arxiv.org/abs/1806.07366)\].

### Point and Bayesian APIs

``` r

data(sp4, package = "aqp")
sp4$depth <- (sp4$top + sp4$bottom) / 2
colusa <- subset(sp4, id == "colusa")

# Point estimate
param  <- piml_profile_fit(colusa$depth, colusa$clay)

# Bayesian posterior. Laplace is the fast default; MCMC is what the paper
# reports, because on a real pedon Laplace narrows 5 of 7 intervals -- the
# observation noise by 1.8x -- being Gaussian on the log coordinates.
fit    <- piml_profile_fit_bayesian(colusa$depth, colusa$clay,
                                     method = "mcmc", seed = 1L)

# Neural ODE
neural <- piml_neural_ode_fit(
  colusa$depth, colusa$clay,
  hidden = c(16L, 16L), epochs = 500L, seed = 1L
)

# Deep ensemble (K = 5) — canonical uncertainty for the Neural ODE
ens <- piml_neural_ode_fit_ensemble(colusa$depth, colusa$clay, K = 5L)

predict(fit, newdepths = c(10, 20, 40, 80),
        interval = 0.95, include_obs_noise = TRUE, seed = 1L)
```

The fitted parameters carry pedological meaning — `y0 ≈ 20 %` is the
clay extrapolated to the surface, `mu` says whether translocation
accelerates or slows with depth — but this pedon also shows the limit of
that reading. Its four horizons stop at 42 cm and the clay is *still
rising*, so the model has no information about where the argillic
horizon levels off, and [`print()`](https://rdrr.io/r/base/print.html)
says so:

      NOTE: the deepest horizon (36 cm) has travelled only 19% of the
            way to y(Inf), so the deep value is an extrapolation, not an
            estimate. Do not read it as a parent-material value.

Earlier versions of this README quoted `y_inf ≈ 62 %` here and called it
the argillic asymptote. That number was not estimated from the data: the
L2 penalty was applied to the raw `y_inf`, so it scaled with the square
of the property’s units and pinned the value. Removing the penalty on
the same four horizons (`reg = 0`) sends the asymptote off without
bound, to about 9 × 10⁴ %. The regulariser is now a scale-free shrinkage
toward the observed range, and an unidentified asymptote is reported as
unidentified. To estimate a parent-material value you need horizons deep
enough to see the profile flatten.

The Neural ODE fits the same four horizons to tighter RMSE and is the
default for non-monotonic profiles (E-below-A, buried paleosols).

![Clay depth profile for the colusa pedon — parametric ODE and Neural
ODE point fits](reference/figures/pillar2-piml.png)

### Closing the Pillar 2 × Pillar 5 loop

[`al_physics_gate_piml()`](https://hugomachadorodrigues.github.io/edaphos/reference/al_physics_gate_piml.md)
takes any PIML fit and turns it into a **rejection gate** that the
Pillar 5 Active Learning loop uses to discard candidates whose predicted
profile violates monotonicity, non-negativity, or plausible-range
constraints. This is the concrete implementation of the
“process-informed filter” that [Zhang & Wadoux
(2026)](https://doi.org/10.1111/ejss.70284) advocate: model candidates
aren’t just ranked by statistical uncertainty but also by *physical
plausibility*.

📖 Vignette:
[`vignette("pillar2-piml-profile")`](https://hugomachadorodrigues.github.io/edaphos/articles/pillar2-piml-profile.md).

------------------------------------------------------------------------

## Pillar 3 — 4D Pedometry

### Motivation

Most digital soil maps report a time-invariant field, which is
ecologically false: topsoil SOC responds measurably to climate forcing
on monthly-to-annual scales \[[Lehmann and Kleber
2015](https://doi.org/10.1038/nature16069); [Minasny et
al. 2017](https://doi.org/10.1016/j.geoderma.2017.01.002)\]. [Zhang and
Wadoux (2026)](https://doi.org/10.1111/ejss.70284) explicitly flag this
as a weakness of successionist DSM: *“soil measurements and observations
capture only a snapshot emerging from a complex, dynamic system, without
clear temporal sequencing.”*

Pillar 3 adds the time dimension with a **stacked Convolutional LSTM**
\[[Shi et al. 2015](https://arxiv.org/abs/1506.04214)\] and a
**stochastic Ensemble Kalman Filter** \[[Evensen
1994](https://doi.org/10.1029/94JC00572)\] for assimilating new in-situ
observations.

### Governing object

A multi-layer ConvLSTM propagates a spatial hidden state
$`\mathbf{H}_t`$ and cell state $`\mathbf{C}_t`$ alongside time:

``` math
\begin{aligned}
\mathbf{i}_t &= \sigma\bigl(W_{xi} * \mathbf{X}_t + W_{hi} * \mathbf{H}_{t-1}\bigr), \\
\mathbf{f}_t &= \sigma\bigl(W_{xf} * \mathbf{X}_t + W_{hf} * \mathbf{H}_{t-1}\bigr), \\
\mathbf{g}_t &= \tanh\bigl(W_{xg} * \mathbf{X}_t + W_{hg} * \mathbf{H}_{t-1}\bigr), \\
\mathbf{o}_t &= \sigma\bigl(W_{xo} * \mathbf{X}_t + W_{ho} * \mathbf{H}_{t-1}\bigr), \\
\mathbf{C}_t &= \mathbf{f}_t \odot \mathbf{C}_{t-1} + \mathbf{i}_t \odot \mathbf{g}_t, \\
\mathbf{H}_t &= \mathbf{o}_t \odot \tanh(\mathbf{C}_t),
\end{aligned}
```

with `*` a 2-D convolution and `⊙` the Hadamard product.

### Example

``` r

cube   <- temporal_synth_soc_cube(H = 12L, W = 12L, T_total = 18L, seed = 7L)
past   <- temporal_cube_to_tensor(cube, t_slice = 1:12)
future <- temporal_cube_to_tensor(cube, t_slice = 13:18)

fit <- temporal_convlstm_fit(
  past$sequence, past$target,
  hidden_dims     = c(12L, 6L),        # stacked ConvLSTM
  kernel_size     = 3L,
  return_sequence = TRUE,
  epochs          = 120L, lr = 0.02,
  seed            = 1L
)
forecast <- temporal_convlstm_rollout(
  fit,
  past_sequence  = past$sequence,
  future_drivers = future$sequence
)
```

![Observed vs. ConvLSTM-forecast monthly SOC trajectory at a
pixel](reference/figures/pillar3-4d.png)

### 🎯 Stochastic EnKF with Gaspari-Cohn localization (v1.5.0)

In a realistic DSM pipeline, new in-situ observations keep arriving
**after** the ConvLSTM was trained.
[`temporal_kalman_update()`](https://hugomachadorodrigues.github.io/edaphos/reference/temporal_kalman_update.md)
nudges the trained forecast toward those new observations with a
stochastic Ensemble Kalman Filter \[[Evensen
1994](https://doi.org/10.1029/94JC00572); [Burgers, van Leeuwen and
Evensen
1998](https://doi.org/10.1175/1520-0493(1998)126%3C1719:ASITEK%3E2.0.CO;2)\]:
a gain matrix is estimated directly from the ensemble sample covariance
and applied per-member, so the posterior ensemble reflects the new
evidence without retraining.

The default localization is **Gaspari-Cohn** — a compactly supported
5th-order polynomial that tapers the gain smoothly to zero at twice the
specified radius, preventing spurious long-range correlations typical of
small ensembles.

``` r

fc_ens <- array(..., dim = c(K = 10, H = 10, W = 10))

assim <- temporal_kalman_update(
  forecast_ensemble   = fc_ens,
  obs_value           = c(0.62, 0.58, 0.51),
  obs_row             = c(5L, 10L, 15L),
  obs_col             = c(5L, 10L, 15L),
  obs_sd              = 0.02,
  localization_radius = 2                    # Gaspari-Cohn taper
)
```

### Real-data demonstration (v1.5.0)

The bundled `temporal_cerrado_results.rds` holds the full pipeline run
on a **real Cerrado 2° × 2° AoI cube** (MOD13Q1 NDVI + NASA POWER
precipitation + NASA POWER T2M, 168 monthly steps, January 2010 –
December 2023), with:

- 10 × 10 grid at 0.2° resolution
- K = 10-member ConvLSTM ensemble
- 8 synthetic in-situ observations for the EnKF test
- localization radius = 2 cells

| Metric | Prior (ConvLSTM) | Analysis (EnKF + localization) | Reduction |
|:---|---:|---:|---:|
| RMSE (NDVI, z-units, target month Dec 2023) | 0.637 | **0.617** | **−3.2%** |

The Kalman gain map becomes the first priority signal for the Pillar 5
active-learning loop — cells with large gain would benefit most from
*another* in-situ sample.

📖 Vignette:
[`vignette("pillar3-4d-soc")`](https://hugomachadorodrigues.github.io/edaphos/articles/pillar3-4d-soc.md).
The real-AoI run above is distributed as a result bundle rather than as
a vignette.

------------------------------------------------------------------------

## Pillar 4 — Foundation Models

### Motivation

Labelled soil samples are expensive; covariate rasters are abundant.
Self-Supervised Learning (SSL) \[[Chen et
al. 2020](https://arxiv.org/abs/2002.05709); [Jean et
al. 2019](https://arxiv.org/abs/1805.02855)\] pre-trains an encoder on
*unlabelled* raster patches and reuses the resulting representation as a
learned feature map — the premise of a future “**SoilGPT**”.

### Governing object

For each batch of $`B`$ raster patches, SimCLR draws two stochastic
augmentations per patch, encodes each with a shared backbone CNN and
projection head, and minimises the **normalised temperature-scaled
cross-entropy** loss \[[Chen et
al. 2020](https://arxiv.org/abs/2002.05709)\]:

``` math
\mathcal{L}_{\text{NT-Xent}}
\;=\;
-\frac{1}{2B}
\sum_{i=1}^{B}\sum_{v\in\{1,2\}}
\log
\frac{\exp\!\bigl(\mathrm{sim}(\mathbf{z}^{(v)}_{i},\,\mathbf{z}^{(v')}_{i}) / \tau\bigr)}
     {\displaystyle\sum_{k \neq (i,v)} \exp\!\bigl(\mathrm{sim}(\mathbf{z}^{(v)}_{i},\,\mathbf{z}_{k})/\tau\bigr)}.
```

After pre-training the **projection head is discarded** and the backbone
output $`f_\theta(\mathbf{x})`$ is reused as the downstream feature
vector. MoCo v2 \[[He et al. 2020](https://arxiv.org/abs/1911.05722);
[Chen et al. 2020b](https://arxiv.org/abs/2003.04297)\] replaces the
two-view symmetric loss with a queue-based momentum encoder, scaling to
larger batches.

### Zenodo-hosted pre-trained weights

``` r

moco <- foundation_weights_load("edaphos-cerrado-moco-v1", verbose = TRUE)
# labelled_patches: array (n, 31, 16, 16), same 31 layers as the encoder
fit  <- foundation_fit_classifier(
  moco, labelled_patches, soil_order,
  freeze_backbone = TRUE, head = "linear",
  epochs = 40L, device = "mps", seed = 1L
)
predict(fit, new_patches, type = "prob")
```

The first published encoder — **`edaphos-cerrado-moco-v1`** — was
pre-trained on Apple M1 Max (MPS) over 50 000 16 × 16 tiles of a core
Cerrado AoI (longitude −53 to −43, latitude −23 to −10), stacking
SoilGrids 250 m, WorldClim 2.1 and SRTM 30-arc-second. Zenodo DOI
[10.5281/zenodo.19701276](https://doi.org/10.5281/zenodo.19701276). An
encoder `v2`, trained for 200 k steps (10× the v1 budget), reaches a
lower contrastive loss but scores worse downstream: NSE 0.147 against
0.182 for v1 on the same buffered folds (paired Wilcoxon p = 0.001;
`inst/extdata/p4_encoder_variants.rds`). v1 stays the default.

### 🔀 Deep-ensemble + MC-dropout (v1.6.0)

Pillar 4 was deterministic through v1.5.0. v1.6.0 ships two canonical
uncertainty recipes:

- **`foundation_finetune_ensemble(K = 5L)`** — K independent heads on
  the same encoder, different seeds \[[Lakshminarayanan et
  al. 2017](https://arxiv.org/abs/1612.01474)\].
- **[`foundation_mcdropout_predict()`](https://hugomachadorodrigues.github.io/edaphos/reference/foundation_mcdropout_predict.md)**
  — N Monte-Carlo dropout forward passes with the dropout layers left
  active at predict time \[[Gal and Ghahramani
  2016](http://proceedings.mlr.press/v48/gal16.md)\].

Both wrap into an `edaphos_posterior`, so
[`uncertainty_calibrate()`](https://hugomachadorodrigues.github.io/edaphos/reference/uncertainty_calibrate.md)
applies identically.

📖 Vignette:
[`vignette("pillar4-simclr-embeddings")`](https://hugomachadorodrigues.github.io/edaphos/articles/pillar4-simclr-embeddings.md).

------------------------------------------------------------------------

## Pillar 5 — Autonomous Active Learning

### Motivation

Traditional DSM decouples sampling design from model fitting — a
pre-defined scheme collects observations, then a model is trained on
whatever landed. This discards the fact that, once an initial model
exists, its **uncertainty field** is direct guidance on where additional
information is most needed \[[Settles
2009](http://digital.library.wisc.edu/1793/60660); [Brus
2019](https://doi.org/10.1016/j.geoderma.2018.07.036)\]. Pillar 5 closes
the loop: **fit → query → measure → refit**.

### Governing object

A hybrid batch-mode acquisition policy,

``` math
\pi_{\text{hyb}}(\mathbf{x};\alpha)
 \;=\;\alpha\,\tilde{u}_t(\mathbf{x}) \;+\; (1-\alpha)\,\tilde{d}_t(\mathbf{x}),
\qquad \alpha\in[0,1],
```

where $`\tilde{u}_t`$ is the **Quantile Regression Forest**
\[[Meinshausen
2006](https://jmlr.csail.mit.edu/papers/v7/meinshausen06a.html)\]
prediction-interval width and $`\tilde{d}_t`$ is the min-distance
feature-space diversity from the already-labelled set. A `"cost"`
variant adds a logistical-distance penalty for autonomous sampler
deployment; a `physics_gate` keyword rejects physically implausible
candidates via a PIML fit (the Pillar 2 × 5 bridge).

### Example

``` r

covs <- c("elev", "slope", "twi", "map_mm", "ndvi")

set.seed(42)
seed_idx <- al_initial_design(br_cerrado, covariates = covs, n = 25L, iter = 1500L)

set.seed(42)
model <- al_loop(
  labeled    = br_cerrado[ seed_idx, ],
  candidates = br_cerrado[-seed_idx, ],
  target     = "soc", covariates = covs,
  coords     = c("x", "y"),
  budget     = 45L, batch = 5L,
  strategy   = "hybrid", alpha = 0.7,
  num.trees  = 500L, verbose = FALSE
)
tail(al_history(model), 5)
#>    iter n_labeled rmse_oob mean_uncertainty
#> 6     5        50 4.952449           19.160
#> 7     6        55 5.149447           17.736
#> 8     7        60 5.237052           20.690
#> 9     8        65 5.358029           20.042
#> 10    9        70 5.507107           20.526
```

![Out-of-bag RMSE of the AL model at each batch of the
loop](reference/figures/pillar5-al-learning.png)![Spatial distribution
of cLHS seed and AL-queried
points](reference/figures/pillar5-al-map.png)

The out-of-bag RMSE does not fall steadily on this run: 5.18 g/kg with
the 25 cLHS seeds, 4.95 at 50 samples, 5.51 at 70. It is computed on the
labelled set itself, and every batch adds the points the model found
hardest, so it is not a test error and is not a learning curve.
Measuring what the queried points buy needs held-out data and a
random-sampling baseline of the same budget;
[`al_loop()`](https://hugomachadorodrigues.github.io/edaphos/reference/al_loop.md)
reports neither.

### 🎲 BatchBALD (v1.1.0)

An information-theoretic alternative to the hybrid heuristic:
[`al_query_batchbald()`](https://hugomachadorodrigues.github.io/edaphos/reference/al_query_batchbald.md)
picks the batch that maximises the mutual information between its labels
and the model parameters \[[Kirsch et
al. 2019](https://arxiv.org/abs/1906.08158)\]:

``` math
\mathrm{BatchBALD}(B) \;=\; I(y_B; \theta \mid x_B, \mathcal D).
```

For a QRF (the
[`al_fit()`](https://hugomachadorodrigues.github.io/edaphos/reference/al_fit.md)
backbone) the trees are the parameter samples, so the joint covariance
of the epistemic posterior is the per-tree empirical covariance across
candidates. Under Gaussian aleatoric noise $`\sigma_a^2`$ the objective
reduces to a log-determinant with a $`(1 - 1/e)`$ optimality guarantee
\[[Nemhauser et al. 1978](https://doi.org/10.1007/BF01588971)\].
Incremental Cholesky / Schur-complement updates make every greedy step
$`O(m^2 \cdot n_{\text{pool}})`$.

📖 Vignette:
[`vignette("pillar5-active-learning")`](https://hugomachadorodrigues.github.io/edaphos/articles/pillar5-active-learning.md).

------------------------------------------------------------------------

## Pillar 6 — Quantum ML

### Motivation

High-dimensional covariate stacks eventually hit the classical **curse
of dimensionality**. Pillar 6 reformulates the kernel of the regression
problem as the **overlap of parametrised quantum states** \[[Havlicek et
al. 2019](https://doi.org/10.1038/s41586-019-0980-2); [Schuld and
Killoran 2019](https://doi.org/10.1103/PhysRevLett.122.040504)\], living
in a Hilbert space of dimension $`2^n`$ in the number of qubits yet
classically simulable in pure R for $`n \le 8`$.

> **What it does on this repository’s own benchmark.** Fifth of six
> methods, RMSE 0.661 against 0.586 for ordinary least squares on
> DAG-selected covariates, and an NSE of −0.011 — that is, marginally
> *worse* than predicting the training-fold mean everywhere. The
> construction below is sound and the implementation is verified against
> a reference, but on this data set the quantum kernel does not buy
> accuracy, and the pillar is presented as a method that is available
> rather than one that is recommended. The four-way head-to-head later
> in this section reaches the same conclusion from a different angle.

### Governing object

The ZZFeatureMap quantum state

``` math
\lvert\phi(\mathbf{x})\rangle \;=\;
  \bigl(U_\phi(\mathbf{x})\,H^{\otimes n}\bigr)^{R}\,\lvert 0\rangle^{\otimes n}
```

induces the kernel

``` math
K(\mathbf{x}_i, \mathbf{x}_j) \;=\;
  \bigl\lvert \langle \phi(\mathbf{x}_j) \mid \phi(\mathbf{x}_i)\rangle \bigr\rvert^{2},
```

with

``` math
U_\phi(\mathbf{x}) \;=\; \exp\!\Bigl(i\!\sum_{S\subseteq[n]} \phi_S(\mathbf{x})\!\prod_{i\in S}\! Z_i\Bigr),
\quad
\phi_{\{i\}}(\mathbf{x}) = 2\,x_i,
\quad
\phi_{\{i,j\}}(\mathbf{x}) = 2\,(\pi - x_i)(\pi - x_j).
```

### GP-equivalent posterior (v1.6.0)

Using the well-known equivalence between Kernel Ridge Regression and
Gaussian-process regression \[Rasmussen & Williams 2006 §2.3\], the
Q-KRR’s predictive variance is analytic:

``` math
\sigma_\epsilon^2(\mathbf{x}_\star) = \underbrace{k(\mathbf{x}_\star, \mathbf{x}_\star)}_{\text{aleatoric}} - \underbrace{k(\mathbf{x}_\star, X)\,(K + \lambda I)^{-1}\,k(X, \mathbf{x}_\star)}_{\text{epistemic}} + \sigma_n^2
```

where $`\sigma_n^2`$ is the leave-one-out residual variance.
[`quantum_krr_posterior()`](https://hugomachadorodrigues.github.io/edaphos/reference/quantum_krr_posterior.md)
wraps this into an `edaphos_posterior` with the epistemic / aleatoric
decomposition carried through the object.

### Qiskit VQE pipeline (v0.9.0)

Three interchangeable execution backends for variational quantum
eigensolvers:

``` r

ham <- quantum_hamiltonian_h2()

# 1) Exact noiseless statevector
quantum_vqe_fit(ham, backend = "aer_statevector", seed = 1L)

# 2) Shot-based Aer simulation with SPSA
quantum_vqe_fit(ham, backend = "aer_shots",
                shots = 4096L, optimizer = "SPSA",
                max_iter = 80L, seed = 1L)

# 3) Real IBM Quantum hardware with M3 readout mitigation
Sys.setenv(IBMQ_TOKEN = "<your-ibm-quantum-api-token>")
quantum_vqe_fit(ham, backend = "ibmq",
                ibmq_backend = "ibm_brisbane",
                shots = 8192L, mitigation = "m3",
                optimizer = "SPSA", max_iter = 50L)
```

Three organo-mineral Hamiltonians come pre-built via qiskit-nature +
PySCF:

| Variant | Pedological role | Active space | Qubits |
|:---|:---|:--:|:--:|
| `"formic_acid"` | carboxylate — dominant humic functional group | (2e, 2o) | 2 |
| `"methanediol"` | ortho-diol — catechol-style Fe(III) chelator | (2e, 2o) | 2 |
| `"ferric_formate"` | monodentate Fe(III)–OOCH — minimum viable organo-mineral | (4e, 4o) | 4 |

![Heatmap of the quantum kernel Gram matrix on 70 Cerrado
samples](reference/figures/pillar6-quantum.png)

📖 Vignette:
[`vignette("pillar6-quantum")`](https://hugomachadorodrigues.github.io/edaphos/articles/pillar6-quantum.md).

### Quantum kernel over foundation-model embeddings

The **Pillar 4 × Pillar 6 fusion**. Foundation embeddings (64-dim MoCo
v2 outputs) are compressed to `n_pcs` principal components rescaled to
$`[-\pi, \pi]`$, then lifted into a $`2^n`$-dimensional Hilbert space by
the ZZFeatureMap. Four new exported functions:

``` r

# 1. Reduce foundation embeddings to top-n PCs in quantum range
red <- edaphos::qf_embed_reduce(embeddings, n_pcs = 6L)

# 2. Compare quantum, RBF, and linear Gram matrices
cmp <- edaphos::qf_kernel_compare(red$X_q, reps = 2L)
cmp$diagnostics   # Frobenius distance + effective rank

# 3. Fit Quantum-KRR directly on foundation embeddings
fit <- edaphos::qf_krr_fit(embeddings, y,
                            n_pcs = 6L, reps = 2L, lambda = 0.5)

# 4. 4-way head-to-head benchmark
bm <- edaphos::qf_krr_benchmark(embeddings, covariates, y,
                                  n_pcs = 6L, reps = 2L, lambda = 0.5)
```

**This benchmark is a negative control.** The raster stack the encoder
sees is white noise —
[`stats::rnorm()`](https://rdrr.io/r/stats/Normal.html) into every cell
of every channel (`data-raw/quantum_foundation_benchmark.R`) — so the
“foundation embeddings” describe a landscape that carries no signal, by
construction. Three of the four methods below predict from features that
*cannot* contain information about SOC. Read it as a check that the
pipeline reports failure when there is nothing to find, not as a
covariate benchmark. For the real-covariate answer see the six-method
table below.

**5-fold spatial CV on 1 081 Cerrado profiles (synthetic-stack mode).**
The Cerrado pool holds 1 095 profiles; 14 lose their embedding at the
[`complete.cases()`](https://rdrr.io/r/stats/complete.cases.html) step
after the encoder pass, so the CV runs on 1 081. This table said 1 095
until the bundle was re-read.

| Method                        | RMSE | MAE | R² (pooled) | R² (fold mean) |
|:------------------------------|-----:|----:|------------:|---------------:|
| ranger (raw covariates)       | 15.5 | 9.0 |      −0.075 |         −0.795 |
| Quantum KRR on foundation PCs | 15.6 | 9.3 |      −0.089 |         −0.295 |
| Quantum KRR on raw covariates | 15.8 | 9.4 |      −0.109 |         −0.420 |
| RBF-KRR on foundation PCs     | 16.0 | 9.8 |      −0.146 |         −0.468 |

**Finding: all four are worse than predicting the mean.** Every pooled
R² is negative, so no method here beats the zero-parameter null — and
that includes the classical `ranger` baseline, which is the honest
result on noise features. The four are close to one another (−0.075 to
−0.146) and the differences between them are not worth interpreting.

**What this table used to say, and why.** Until this run it read `0.00`
for the three kernel methods and `0.08` for `ranger`, under the
conclusion that the four regressors were *statistically
indistinguishable* and that the quantum lift *matched but did not
surpass* ranger. Those zeros were not measured.
[`qf_krr_benchmark()`](https://hugomachadorodrigues.github.io/edaphos/reference/qf_krr_benchmark.md)
computed `max(0, 1 - SS_res/SS_tot)`, so every negative R² — 16 of the
20 fold-by-method values in the current bundle — was floored to exactly
zero, which converts “worse than the mean” into “explains none of the
variance”. Two different findings, and the clamp published the
flattering one. The clamp is gone (`R/quantum_foundation.R` delegates to
[`edaphos_r2()`](https://hugomachadorodrigues.github.io/edaphos/reference/edaphos_r2.md),
which is Nash–Sutcliffe and unclamped) and the bundle has been rebuilt
from the same script and seed.

**Two R² columns, because one of them is unstable.**
[`edaphos_r2()`](https://hugomachadorodrigues.github.io/edaphos/reference/edaphos_r2.md)
is Nash–Sutcliffe against each test fold’s *own* mean, so a fold whose
profiles happen to be homogeneous has a small denominator and a wild R².
Fold 2 of this partition has sd(SOC) = 5.9 g/kg against 11–21 in the
other four; `ranger` scores −4.28 there, and that single fold drags its
fold-mean to −0.80 and makes it look like the worst of the four. Pooled
over folds — one ratio of summed squares rather than a mean of ratios —
`ranger` is −0.075, the best of the four. The pooled column is the one
to read; the fold mean is shown so the instability is visible instead of
smoothed away.

Earlier versions of this section listed three “testable explanations”
for the null result — a synthetic stack, an undertrained encoder, too
few qubits — and left them standing as though they were reasons to
expect a different answer later. They are not. Each is a reason the run
was *uninformative*; none is evidence that a corrected run would favour
the quantum kernel. One of the three has since been run, and it answered
against it; the other two have not.

| Proposed test | Status | Result |
|:---|:---|:---|
| **1.** Real covariate stack instead of synthetic | **Run** | Negative. The six-method benchmark (`inst/extdata/benchmark_wosis_6pillar.rds`) scores quantum KRR on the real SoilGrids / WorldClim / SRTM covariates over 1,095 WoSIS profiles and 5 spatially blocked folds with a 68 km buffer: fold-mean RMSE 0.659 against 0.583 for DAG-restricted OLS, fold-mean **NSE −0.011** (pooled −0.011) — below the achievable null of the training-fold mean — and PICP90 0.676 against a nominal 0.90. It is also the most expensive method, by a factor of about 330 over OLS (718 s against 2.2 s of wall-clock time in the latest run; the ratio moves with machine load, the ranking does not). |
| **2.** Encoder trained 10× longer (`moco-v2`, 200k steps) | **Run** | Negative. Over the v2 embeddings the quantum kernel reaches pooled R² −0.102 against −0.106 on raw covariates, both below the fold mean (`inst/extdata/quantum_foundation_real_moco-v2.rds`); in the Pillar 4 harness v2 is worse than v1 (NSE 0.147 against 0.182). With v1, the embeddings rank third of six in the benchmark above (pooled NSE 0.168), level with a quantile forest on raw covariates. |
| **3.** 8–10 qubits instead of 6 | **Not run** | Open. We do not claim it would fail; we claim nothing about it, which is the honest position for an experiment nobody has done. |

**The contribution is infrastructure.** `qf_*` functions formalise the
Pillar 4 × Pillar 6 fusion and ship a reproducible benchmark. That
benchmark has now been run on real inputs and returned a negative
result, which is reported here rather than deferred to a future version.

📖 Vignette:
[`vignette("pillar4-pillar6-quantum")`](https://hugomachadorodrigues.github.io/edaphos/articles/pillar4-pillar6-quantum.md).

------------------------------------------------------------------------

## Pillar 7 — Bayesian Hierarchical Spatial

### Motivation

A machine-learning soil map returns a number per pixel; it rarely
returns an honest interval, because residual spatial structure is
treated as noise rather than as a signal with a covariance. Pillar 7
puts the dependence *inside* the model as a Gaussian-process random
effect and returns a posterior over every quantity of interest
\[[Banerjee et al. 2014](https://doi.org/10.1201/b17115)\].

### Governing object

``` math
y = X\beta + w + \varepsilon, \qquad
w \sim GP\big(0,\ \sigma^2 R(\phi)\big), \qquad
\varepsilon \sim N(0,\ \tau^2 I),
```

with $`R(\phi)_{ij} = \exp(-\phi \lVert s_i - s_j \rVert)`$. Note that
$`\phi`$ is a **rate** (units 1/distance), not a range; the practical
correlation range is $`\approx 3/\phi`$.

Conditional on $`\phi`$ every update is conjugate, so
[`bhs_fit()`](https://hugomachadorodrigues.github.io/edaphos/reference/bhs_fit.md)
profiles $`\phi`$ by maximum likelihood over `phi_range` and runs a
Metropolis-free Gibbs sampler for everything else — the same concession
INLA makes \[[Rue et
al. 2009](https://doi.org/10.1111/j.1467-9868.2008.00700.x)\]. The
Cholesky-heavy inner loop runs through an RcppArmadillo backend.

``` r

fit <- bhs_fit(train, soc ~ elev + slope + twi, coords = c("x", "y"),
               nmcmc = 1500L, burn = 500L, phi_range = c(0.05, 1000))

pred <- predict(fit, newdata = test)   # Bayesian kriging, per draw
```

[`bhs_fit()`](https://hugomachadorodrigues.github.io/edaphos/reference/bhs_fit.md)
**warns when the profile-MLE of $`\phi`$ lands on an endpoint of
`phi_range`**: the bracket rather than the data then set the correlation
rate, and the spatial variance fraction is not interpretable. Read that
warning before reading anything else — the vignette shows a case where
the fraction reads 0.97 with a tight posterior in a fit that has no
resolvable spatial field at all.

📖 Vignette:
[`vignette("pillar7-bayesian-hierarchical")`](https://hugomachadorodrigues.github.io/edaphos/articles/pillar7-bayesian-hierarchical.md).

------------------------------------------------------------------------

## Pillar 8 — Neural Operators

### Motivation

A soil profile is not a stack of independent points; it is a *function*
of depth. Pillar 8 learns the operator that produced it, rather than a
pointwise regression evaluated at fixed depths.

### Governing object

``` math
\mathcal{G} : u(z) \longmapsto y(z)
```

Two architectures, both shipped:

**Fourier Neural Operator** \[[Li et
al. 2021](https://openreview.net/forum?id=c8P9NQVtmnO)\] — spectral
convolution with the spectrum truncated to `n_modes`:

``` math
(\mathcal{K}v)(z) = \mathcal{F}^{-1}\big(R_\theta \cdot \mathcal{F}v\big)(z)
```

**DeepONet** \[[Lu et
al. 2021](https://doi.org/10.1038/s42256-021-00302-5)\] — branch/trunk
factorisation, the constructive form of the Chen and Chen (1995)
universal operator approximation theorem:

``` math
\mathcal{G}(u)(z) \approx \sum_{k=1}^{p} b_k(u)\, t_k(z)
```

``` r

don <- no_deeponet_fit(depths, targets, covariates,
                       branch_hidden = 24L, trunk_hidden = 24L)

# The trunk accepts any depth, including ones never trained on:
predict(don, new_covariates, newdepths = c(7.5, 33, 61, 97, 133))
```

That last line is the point of the pillar. On the training grid a
quantile regression forest is at least as accurate; asked for depths it
never saw, it is not. The vignette measures both.

📖 Vignette:
[`vignette("pillar8-neural-operators")`](https://hugomachadorodrigues.github.io/edaphos/articles/pillar8-neural-operators.md).

------------------------------------------------------------------------

## Pillar 9 — Diffusion Models

### Motivation

Every other pillar answers “what is the value here?”. None answers “what
does a plausible soil landscape look like?” — a map assembled from
per-pixel quantiles is smoother than any real landscape and corresponds
to no coherent realisation. Pillar 9 samples whole maps.

### Governing object

Forward process (fixed, no parameters), on the cosine schedule of
\[[Nichol and Dhariwal
2021](https://proceedings.mlr.press/v139/nichol21a.html)\]:

``` math
q(x_t \mid x_0) = N\big(\sqrt{\bar\alpha_t}\,x_0,\ (1 - \bar\alpha_t) I\big)
```

Only the denoiser $`\epsilon_\theta(x_t, t)`$ is learned, by score
matching \[[Ho et al. 2020](https://arxiv.org/abs/2006.11239)\];
[`dm_sample()`](https://hugomachadorodrigues.github.io/edaphos/reference/dm_sample.md)
then runs ancestral sampling from $`t = T`$ down to $`0`$ with $`x_0`$
clipping.

``` r

# patch_stack: numeric array (n_patches, H, W)
sch <- dm_cosine_schedule(T = 100L)
fit <- dm_fit(patch_stack, T = 100L, epochs = 250L)
gen <- dm_sample(fit, n_samples = 4L)
```

**Honest status.** The pure-R backend trains a readout over frozen
random features (an ELM regime) and does **not** reproduce the spatial
autocorrelation of the training patches — measured, and reported in the
vignette rather than hidden behind plausible-looking thumbnails. Use
`backend = "torch"`, which trains every layer by autograd and does
recover the structure.

📖 Vignette:
[`vignette("pillar9-diffusion-models")`](https://hugomachadorodrigues.github.io/edaphos/articles/pillar9-diffusion-models.md).

------------------------------------------------------------------------

## Pillar 10 — Graph Neural Networks

### Motivation

Kriging assumes you know the covariance function; a random forest
assumes profiles are independent rows. Neither is right — profiles
inform each other through a relation that should be *learned*.

### Governing object

Graph attention \[[Veličković et
al. 2018](https://openreview.net/forum?id=rJXMpikCZ)\] over a k-NN
co-location graph of profiles:

``` math
e_{ij} = \mathrm{LeakyReLU}\!\big(\mathbf{a}^\top[W h_i \Vert W h_j]\big),
\qquad
\alpha_{ij} = \frac{\exp(e_{ij})}{\sum_{k \in \mathcal{N}(i)} \exp(e_{ik})}
```

The softmax is grouped per neighbourhood, and $`e_{ij}`$ depends on both
endpoints’ features — so two pairs at identical separation can receive
very different weights. That is what a fixed covariance function cannot
express.

``` r

# profiles: data.frame with lon, lat and the `feat` columns
g <- gnn_build_graph(profiles, k = 8L, feature_cols = feat,
                     edges = "spatial", self_loops = TRUE)

ens <- gnn_fit_ensemble(g, targets = profiles$soc,
                        train_mask = train_mask, n_ensemble = 5L)
```

Attention is trained by **analytic reverse-mode gradients** through the
grouped softmax — hand-derived, and checked against central finite
differences across several architectures in `test-pillar10-gat-grad.R`.
`train_mask` keeps every node in message passing while restricting the
loss to training nodes, so no test label reaches the optimiser.
[`gnn_fit_ensemble()`](https://hugomachadorodrigues.github.io/edaphos/reference/gnn_fit_ensemble.md)
averages seeds so the published comparison against a 500-tree QRF is
ensemble-versus-ensemble rather than one model against a forest.

📖 Vignette:
[`vignette("pillar10-graph-attention")`](https://hugomachadorodrigues.github.io/edaphos/articles/pillar10-graph-attention.md).

------------------------------------------------------------------------

## Unified uncertainty API (v1.6.0)

Through v1.5.0 each pillar quantified uncertainty in its own format.
v1.6.0 introduces **one class** — `edaphos_posterior` — and **one
calibration routine** —
[`uncertainty_calibrate()`](https://hugomachadorodrigues.github.io/edaphos/reference/uncertainty_calibrate.md)
— that work identically for every pillar that has an
[`as_edaphos_posterior()`](https://hugomachadorodrigues.github.io/edaphos/reference/as_edaphos_posterior.md)
method.

``` mermaid
flowchart LR
    subgraph NATIVE["Per-pillar native objects"]
        N1[P1 bootstrap<br/>effect vector]
        N2[P2 MCMC<br/>4 chains]
        N3[P3 ensemble +<br/>Kalman posterior]
        N4[P4 fine-tune<br/>ensemble]
        N5[P5 QRF<br/>quantile grid]
        N6[P6 Q-KRR<br/>GP variance]
    end
    subgraph UNI["edaphos_posterior"]
        ADAPT["samples / mean / sd<br/>+ method + query_type<br/>+ units + metadata"]
    end
    subgraph DIAG["uncertainty_calibrate()"]
        CRPS["CRPS"]
        PICP["PICP @ p"]
        MPIW["MPIW @ p"]
        REL["reliability curve"]
        RMSE["point RMSE"]
    end

    N1 -->|as_edaphos_posterior| ADAPT
    N2 -->|as_edaphos_posterior| ADAPT
    N3 -->|as_edaphos_posterior| ADAPT
    N4 -->|as_edaphos_posterior| ADAPT
    N5 -->|as_edaphos_posterior| ADAPT
    N6 -->|as_edaphos_posterior| ADAPT
    ADAPT --> CRPS
    ADAPT --> PICP
    ADAPT --> MPIW
    ADAPT --> REL
    ADAPT --> RMSE
```

A few lines are enough to calibrate a pillar that has an adapter (Pillar
1 shown; the argument carrying new inputs differs by pillar — see
[`vignette("uncertainty-unified")`](https://hugomachadorodrigues.github.io/edaphos/articles/uncertainty-unified.md),
Section 5). The Pillar 1 bootstrap resamples spatial clusters, so `data`
needs a cluster column:

``` r

data$kmeans_cluster <- stats::kmeans(data[, c("x", "y")], centers = 9L)$cluster
post <- causal_effect_posterior(data, dag, exposure, outcome, B = 500L)
cal  <- uncertainty_calibrate(post, truth = observed_effects)
autoplot(post)                       # ggplot2 figure by query type
```

### Native-query calibration

Evaluating each pillar **in its natural domain** — not forced into a
shared map query — gives the scientifically honest table:

| Pillar    | Native query           |   n |  CRPS | PICP (90%) | MPIW (90%) |  RMSE |
|:----------|:-----------------------|----:|------:|-----------:|-----------:|------:|
| P1 Causal | effect β (g/kg per mm) |  40 | 0.004 |  **0.775** |      0.020 | 0.007 |
| P2 PIML   | depth profile y(z)     |   9 | 1.971 |      0.778 |      6.608 | 4.096 |
| P3 4D     | future map NDVI(t★)    | 100 | 0.366 |  **0.700** |      1.268 | 0.637 |
| P4 Found. | 5-fold spatial CV      | 250 | 7.738 |      0.248 |      8.327 | 12.52 |
| **P5 AL** | held-out map           |  71 | 6.394 |  **0.901** |     38.015 | 12.94 |
| P6 Q-KRR  | held-out regression    |  75 | 8.176 |      0.853 |     32.875 | 16.41 |

**How to read this table.** The 90% nominal PICP should be close to
0.90. **P5 AL (0.90) is the best-calibrated** pillar and **P6 Q-KRR
(0.85)** the next closest, under-covering modestly with a training set
capped at 50 profiles; P1 (0.78) and P3 (0.70) under-cover in their own
domains, with small n. Two rows flag real failure modes, both reported
rather than papered over. **P4’s 0.25** comes from naïve ensembles of
`ranger` heads underestimating epistemic SD, because `ranger` already
marginalises over trees. **P2’s 0.78** is the residue of two
corrections. The row used to read 0.71 with an RMSE of 0.83, measured by
leaving one horizon out of a seven-point profile that had been typed in
by hand; on a real nine-horizon WoSIS profile reaching 550 cm the same
procedure gave 0.44. Two things were wrong with that number and both are
fixed. The interval being scored excluded observation noise, so a
mean-function interval was being asked to cover a measured value it
structurally cannot — restoring it takes the coverage to 0.67. And the
likelihood was Gaussian on g/kg, which puts predictive mass below zero
and weights every horizon by the same absolute error; a lognormal takes
it to 0.78 and removes the negative draws entirely. The pedogenetic ODE
is still overconfident at a nominal 0.90, and that is now the honest
residual rather than an artefact of how it was scored. See
[`vignette("capstone-cerrado-campaign")`](https://hugomachadorodrigues.github.io/edaphos/articles/capstone-cerrado-campaign.md)
§10 for the side-by-side comparison with the naïve unified-query table
and its caveats.

📖 Vignette:
[`vignette("uncertainty-unified")`](https://hugomachadorodrigues.github.io/edaphos/articles/uncertainty-unified.md).

------------------------------------------------------------------------

## Capstone vignette

[`vignette("capstone-cerrado-campaign")`](https://hugomachadorodrigues.github.io/edaphos/articles/capstone-cerrado-campaign.md)
puts six of the pillars to work on one question: *where should we place
8 new field samples in the Cerrado?* It demonstrates how the pillars’
APIs compose; it is not a validated sampling decision on real data.

### What is real and what is a stand-in

The profile-level analyses (the Pillar 1 associations, the Pillar 2
pedon, the native calibration) use real WoSIS profiles. Much of the
grid-level content does not, as `data-raw/capstone_campaign_run.R`
shows:

- The candidate-grid covariates (MAP, T2M, NDVI, SOC, clay, sand, slope)
  are random draws.
- The Pillar 4 maps are a stand-in (a linear formula plus noise), not
  encoder output.
- The physical gate is a fixed range formula, not the fitted pedogenetic
  ODE.
- The Pillar 3 assimilated observations are synthetic.
- The Pillar 1 effects of MAP, tree cover and clay all have 95 %
  intervals that contain zero, with robustness values of 0.019–0.048.
- The Pillar 6 Q-KRR fit has R² = 0.005.
- The LLM claims were extracted with `llama3.1:8b` served by Ollama.

### The decision matrix

For each of the 8 sites, the vignette reports:

| column | Pillar | Meaning |
|:---|:--:|:---|
| `score_p5` | 5 | Hybrid AL score (uncertainty + diversity), on simulated covariates |
| `qkrr_ep` | 6 | Q-KRR epistemic SD, on simulated covariates |
| `enkf_gain` | 3 | The Pillar 3 run’s per-observation gains in stored order, not gains at these sites |
| `found_sd` | 4 | SD of the synthetic Pillar 4 stand-in map |
| `map_effect` | 1 | The single Pillar 1 MAP estimate, repeated; not part of the score |
| `ode_pred` | 2 | Gate screening SOC from a fixed formula, not the fitted ODE |
| `final_score` | 2-6 | Weighted sum of min-max normalised columns (weights declared in the vignette) |

The vignette’s own conclusion is that much of the final score rests on
columns that do not describe the sites, and that no site-level causal
justification is available.

------------------------------------------------------------------------

## Benchmarks on real data

As of **v1.3.1** every performance claim against the classical
regression-tree state of the art is backed by a reproducible real-data
benchmark. The canonical case study runs on **1 095 real Cerrado topsoil
profiles** pulled live from the continuously updated WoSIS layer from
ISRIC, `wosis_latest` ([Batjes et
al. 2024](https://doi.org/10.5194/essd-16-4735-2024)), under the licence
WoSIS records for each profile — CC BY 4.0 for 842, CC BY-NC 4.0 for
250, CC0 for 1 and U.S. Public Domain for 2. The profiles themselves no
longer ship with the package; see `PROVENANCE.md`. It is evaluated by
**5-fold spatial cross-validation** (k-means on coordinates), with
covariates from SoilGrids 250 m, WorldClim 2.1, SRTM 30-arcsec, and ESA
WorldCover 2020.

| Method | n | RMSE (g/kg) | MAE (g/kg) | R² | PICP @ 95 | Interval score |
|:---|---:|---:|---:|---:|---:|---:|
| **B1** `ranger` QRF — 59 features | 1095 | **13.51** | 7.72 | **0.219** | 0.944 | **65.8** |
| **B2** `ranger` + `gstat` residual kriging | 893\* | 14.01 | 7.93 | 0.205 | **0.945** | 79.9 |
| **E** `ranger` + MoCo v1 embedding | 923\* | 14.07 | 7.95 | 0.157 | 0.940 | 71.7 |

\* Kriging drops test points whose variogram-range disk misses the
training cloud; the foundation stack drops points within 16 pixels of
the Cerrado raster edge.

The **59 features** are the 56 raster covariates plus `lon`, `lat` and
`year`. The coordinates are deliberate — a classical Hengl-style DSM
stack carries them as large-scale trend features — but they are worth
naming rather than folding into a “56 covariates” label, because a
forest given coordinates can partition on location, and spatial blocking
exists to make exactly that kind of memorisation cost something. `year`
is there because SOC measured in 1982 is not SOC measured in 2020 at the
same site.

**Honest reading.** R² ≈ 0.22 is in line with published regional
Brazilian / Cerrado SOC DSM. Residual kriging neither gains accuracy nor
costs calibration: it *loses* 0.014 R² against B1 (0.205 vs 0.219) and
its PICP is indistinguishable (0.945 vs 0.944). An earlier version of
this table reported the opposite on both counts — a +0.01 R² gain bought
with a PICP of 0.82 — and that was an artefact: B2’s training residuals
were formed from IN-SAMPLE forest predictions, which are too small by
about 4x, so the kriged correction and its variance were both
understated and B2’s intervals came out too narrow. With out-of-bag
predictions the intervals are right, the PICP recovers, and the apparent
accuracy gain disappears with it. The **plain QRF is still the
calibration champion**, now on a wider margin in interval score rather
than in PICP. The MoCo v1 embedding does not yet beat B1 on this
dataset. v1 was trained for only 20 k InfoNCE steps (10% of the
canonical MoCo v2 budget), but a 200 k-step v2 does worse, not better
(`inst/extdata/p4_encoder_variants.rds`), so the budget is not what
holds the embedding back.

Reproduce with

``` bash
Rscript data-raw/case_cerrado_prepare.R   # ~60 min, downloads ~2 GB
Rscript data-raw/case_cerrado_run.R       # ~3 min
```

or read the pre-computed `.rds` shipped at
`inst/extdata/case_cerrado_results.rds` and rebuild every plot via
[`vignette("case-cerrado-end-to-end")`](https://hugomachadorodrigues.github.io/edaphos/articles/case-cerrado-end-to-end.md).

------------------------------------------------------------------------

## Bundled datasets

### `br_cerrado` — 45 × 45 synthetic surrogate

A reproducible, offline, ~30 km × 30 km area near Brasília.

| Column | Description |
|----|----|
| `x, y` | Longitude / latitude (WGS 84, decimal degrees) |
| `elev` | Elevation (m a.s.l.) |
| `slope` | Slope (degrees) |
| `twi` | Topographic Wetness Index |
| `map_mm` | Mean annual precipitation (mm yr⁻¹) |
| `ndvi` | Synthetic NDVI, clamped to 0.20–0.90; driven by `twi`, `slope`, `map_mm` |
| `soc` | **Target** — SOC, 0–5 cm (g kg⁻¹) |

### `inst/extdata` real-data bundles

Since 2026-08-28 these bundles carry no third-party record-level data:
only aggregate tables, model scores and predictions computed from it.
The upstream sources and the licence each one carries — for WoSIS, per
profile — are listed in
[`PROVENANCE.md`](https://github.com/HugoMachadoRodrigues/edaphos/blob/main/PROVENANCE.md),
which also gives the commands to verify it.

| File | Size | What it holds | Used by |
|:---|---:|:---|:---|
| `case_cerrado_results.rds` | ~96 KB | QRF/kriging/MoCo benchmark scores + predictions (profiles removed) | `case-cerrado-end-to-end` |
| `causal_cerrado_real_v2.rds` | ~2 KB | DAG + identified effects + Simpson check + IV + encoder metadata | `pillar1-pillar4-iv` |
| `temporal_cerrado_results.rds` | ~5 KB | EnKF skill summary for the 4D ConvLSTM run (observed cube removed) | `capstone-cerrado-campaign` |
| `capstone_campaign_results.rds` | ~297 KB | Six-pillar capstone demonstration bundle (grid inputs simulated) | `capstone-cerrado-campaign` |
| `capstone_native_calibration.rds` | ~290 KB | Native-query calibration per pillar | `capstone-cerrado-campaign` §10 |
| `causal_discovery_results.rds` | ~1 KB | Expert x LLM x data-driven DAG benchmark | `causal-discovery-trio` |
| `cerrado_gold_standard_v1.jsonl` | ~18 KB | 30 simulated abstracts x 72 annotated causal claims (seed set) | `articles/llm-kg-benchmark` |
| `cerrado_gold_standard_v1_draft.jsonl` | ~22 KB | Simulator draft used by the annotation reviewer (demo) | `llm-annotation-workflow` |
| `causal_iv_cerrado.rds` | ~4 KB | 2SLS IV benchmark: synthetic DGP + real-encoder run on 3,020 profiles | `pillar1-pillar4-iv` |
| `causal_iv_cerrado_real.rds` | ~1 KB | Real-encoder IV benchmark summary; Sargan PARTIAL (see below) | `pillar1-pillar4-iv` §7 |
| `causal_sensitivity_cerrado.rds` | ~101 KB | Cinelli-Hazlett RV + bias-contour grid | `pillar1-pillar4-iv` §8 |
| `quantum_foundation_cerrado.rds` | ~2 KB | Pillar 4 x Pillar 6 benchmark: 5-fold spatial CV of 4 regressors | `pillar4-pillar6-quantum` |
| `llm_benchmark_results.rds` | ~10 KB | Simulated LLM benchmark bundle (P/R/F1, kappa, cost, latency) | `articles/llm-kg-benchmark` |
| `cerrado_abstracts.jsonl` | ~5 KB | 10 SIMULATED Cerrado-pedology abstracts (invented citation keys) | `pillar1-causal` |
| `cerrado_claims.jsonl` | ~8 KB | Causal claims extracted from the 10 simulated abstracts | `pillar1-causal` |
| `fixture_wosis_like.rds` | ~9 KB | SIMULATED WoSIS-shaped profiles/horizons for examples and tests | [`edaphos_example_profiles()`](https://hugomachadorodrigues.github.io/edaphos/reference/edaphos_example_profiles.md) |
| `fixture_soildata_like.rds` | ~2 KB | SIMULATED SoilData-shaped PTF calibration set | [`edaphos_example_profiles()`](https://hugomachadorodrigues.github.io/edaphos/reference/edaphos_example_profiles.md) |
| `benchmark_wosis_6pillar.rds` | ~4 KB | Six-method head-to-head (P1, P4, P5, P6, P7, P10) on 1,095 WoSIS Cerrado profiles, 5 buffered spatial folds: per-fold, fold-mean and pooled scores | `edaphos-paper`, `getting-started`, `pillar6-quantum`, `pillar4-pillar6-quantum`, `case-cerrado-end-to-end`, manuscript |
| `buffer_effect.rds` | ~2 KB | The same six-method harness on unbuffered folds, against the 68 km buffered run | manuscript |
| `quantum_foundation_real_moco-v1.rds` | ~2 KB | Pillar 4 x Pillar 6 benchmark on the real 31-channel stack (1,095 profiles): quantum and RBF kernels on encoder PCs, against ranger | `pillar4-pillar6-quantum`, `case-cerrado-end-to-end`, manuscript |
| `quantum_foundation_real_moco-v2.rds` | ~2 KB | The same benchmark with the 200 k-step v2 encoder | `pillar4-pillar6-quantum`, manuscript |
| `pillar10_gat_tuning.rds` | ~2 KB | Nested CV of the tuned Pillar 10 GAT against a tuned QRF on the six-method folds | `edaphos-paper`, `pillar10-graph-attention`, manuscript |
| `p4_encoder_variants.rds` | ~1 KB | Pillar 4 with the published encoder, one trained without the SoilGrids carbon channel and one trained 10× longer, same buffered folds | `edaphos-paper`, manuscript |
| `p4_leakage_check.rds` | ~1 KB | How much the SoilGrids topsoil-carbon channel in the Pillar 4 stack alone knows about the label | manuscript |
| `interval_width_vs_extrapolation.rds` | ~2 KB | Whether each method’s interval widens with distance to the nearest training profile | manuscript |
| `p10_mixture_interval.rds` | ~2 KB | P10’s eight-value interval against its full predictive mixture and against more draws per member, with a synthetic control | manuscript |
| `al_policy_benchmark.rds` | ~3 KB | Active-learning arms (random, cLHS, uncertainty, hybrid, BatchBALD) on WoSIS Cerrado profiles, QRF refitted each round | manuscript |
| `pillar8_real_pedons.rds` | ~1 KB | Pillar 8 DeepONet fitted to measured WoSIS pedons with a masked loss, against node-mean and carry-down baselines | manuscript |
| `pillar9_real_patches.rds` | ~1 KB | Pillar 9 conditional diffusion against geostatistical simulation and an analog on held-out SoilGrids carbon patches | manuscript |
| `piml_depth_benchmark.rds` | ~2 KB | Pillar 2 depth-function benchmark on 281 multi-horizon WoSIS profiles inside the Cerrado polygon: the ODE against nested, spline, RF and copy baselines | manuscript |
| `piml_specification_checks.rds` | ~1 KB | Pillar 2 specification checks on the 281-profile depth sample: median κ and lognormal against Gaussian likelihood on the held-out deepest horizon | manuscript |
| `piml_coverage.rds` | ~1 KB | Coverage of Pillar 2’s predictive interval, by depth and by number of horizons | manuscript |
| `piml_prior_sensitivity.rds` | ~2 KB | Pillar 2 posterior under the empirical-Bayes prior against the literature prior | manuscript |
| `piml_stock_validation.rds` | ~1 KB | Pillar 2 scored as carbon stock on held-out horizons with measured bulk density | manuscript |
| `piml_stock_at_scale.rds` | ~1 KB | Pillar 2 stock predictions at scale with a pedotransfer function for bulk density | manuscript |
| `piml_unvisited_site.rds` | ~1 KB | How much covariates and neighbours can say about the depth profile at an unsampled site (68 km buffer) | manuscript |
| `paper_record_aggregates.rds` | ~6 KB | Aggregates the manuscript states, computed from the pre-strip records: coverage, stock validation, PTF CV, extrapolation distance, DAG test, variograms | manuscript |
| `cerrado_gold_v2_corpus.jsonl` | ~486 KB | 260 open-licence Cerrado abstracts retrieved from OpenAlex, with DOI and licence | `llm-annotation-workflow` |
| `cerrado_gold_v2_draft.jsonl` | ~607 KB | The 442 claims Claude drafted over the 260 abstracts, all with status `draft`, before review | `data-raw/llm_gold_v2_REVIEW.md` |
| `cerrado_gold_v2_reviewed.jsonl` | ~715 KB | The draft after review by the author, Hugo Rodrigues: each claim accepted, edited, rejected, or added | `data-raw/llm_gold_v2_REVIEW.md` |
| `cerrado_gold_v2_review_audit.csv` | ~285 KB | One row per review decision (484): original and final claim, status and note | `llm-annotation-workflow`, manuscript |
| `cerrado_gold_standard_v2.jsonl` | ~661 KB | Gold standard v2 exported from the review: 350 claims over 169 of the 260 abstracts | `llm-annotation-workflow` |
| `llm_benchmark_v2.rds` | ~1 KB | Pre-declared extraction benchmark of three local Ollama models against gold v2 | `llm-annotation-workflow`, manuscript |
| `cerrado_gold_v2_split.csv` | ~5 KB | Frozen train/test split of the v2 gold standard (72 test abstracts, stratified by term) | `llm-annotation-workflow` |
| `cerrado_gold_standard_v2.1.jsonl` | ~721 KB | Gold standard v2.1: the v2 labels with evidence spans, split and flags | `llm-annotation-workflow` |
| `llm_gold_v21_sensitivity.rds` | ~1 KB | Sensitivity of the benchmark’s conclusions to gold-standard errors | `llm-annotation-workflow`, manuscript |
| `llm_vote_benchmark.rds` | ~1 KB | Pre-declared voting benchmark over the same three models (majority, intersection, weighted) | `llm-annotation-workflow`, [`causal_llm_vote_weights()`](https://hugomachadorodrigues.github.io/edaphos/reference/causal_llm_vote_weights.md) |
| `llm_benchmark_v2_explore.rds` | ~1 KB | Exploratory (not pre-declared) embedding-matched rescoring and recall decomposition of the same extractions | manuscript |

Entries written `articles/…` are **not vignettes**. They are web-only
articles: their sources live in `vignettes/articles/`, which is
`.Rbuildignore`d, so they are not in the installed package and asking R
for them by name finds nothing. pkgdown renders them as pages on the
package website. Of the four there, `pillar1-causal-real` and
`pillar3-4d-real` stop at a notice: the data behind their results was
withdrawn on 2026-08-28 and the package can no longer reproduce them.

(This paragraph deliberately does not spell out the vignette call that
fails: `tests/testthat/test-doc-references-resolve.R` requires every
such call appearing in R/ or the README to resolve, and it is right to —
a reader who sees one types it. Writing the failing call here to
illustrate the failure tripped that test, which is the test working.)

The table lists every file in `inst/extdata/`; “manuscript” means the
file is read by `paper/ems-manuscript.Rmd`, which is not part of the
installed package. The gold-standard v2 claims were drafted by Claude
and reviewed by the author, Hugo Rodrigues, who decided every claim. The
**Size** column is generated by `tools/status/patch-readme-metrics.R`
from the files themselves, which also reports any file the table misses;
ten of the first sixteen rows were once wrong by more than a third, two
of them by figures that had never been measured at all.

The tagged release is archived on Zenodo with a DOI; the real-data
bundles ship inside it, in `inst/extdata/`, rather than carrying DOIs of
their own.

------------------------------------------------------------------------

## Vignettes

``` r

browseVignettes("edaphos")
```

| Vignette | Scope |
|----|----|
| `pillar1-causal` | Backdoor adjustment in a pedogenetic DAG; naive vs. causal estimator on `br_cerrado`. |
| `pillar2-piml-profile` | Parametric ODE + Neural ODE of the depth profile on [`aqp::sp4`](https://ncss-tech.github.io/aqp/reference/sp4.html); Pillar 2 × 5 physics gate. |
| `pillar3-4d-soc` | Stacked ConvLSTM forecasting of the synthetic SOC cube; optional mass-balance physics loss. |
| `pillar4-simclr-embeddings` | Contrastive pre-training on raster patches; embeddings as auxiliary AL covariates. |
| `pillar5-active-learning` | Formal derivation of the hybrid query policy on the classic `meuse` dataset. |
| `pillar6-quantum` | Pure-R ZZFeatureMap simulator + quantum-kernel Gram matrix + Quantum KRR on binary SOC classification. |
| `getting-started` | A tour of the ten pillars and the shared calibration API. |
| `pillar7-bayesian-hierarchical` | Bayesian hierarchical spatial model: Gibbs sampler (R and RcppArmadillo) and the `spBayes` backend. |
| `pillar8-neural-operators` | Neural operators (DeepONet, FNO) over depth-function space. |
| `pillar9-diffusion-models` | Diffusion models (DDPM) for soil-map patches. |
| `pillar10-graph-attention` | Graph attention networks on k-NN co-location graphs of profiles. |
| `edaphos-paper` | The benchmark manuscript: frontier methods evaluated on real WoSIS Cerrado profiles. |
| `uncertainty-unified` | Unified `edaphos_posterior` class + single calibration diagnostic, applied at v1.6.0 to the six pillars that existed then. |
| 🏆 `capstone-cerrado-campaign` | Capstone: how six of the pillars’ APIs compose in a Cerrado sampling-campaign scenario. A demonstration, partly on simulated inputs, not a validated decision. |
| `causal-discovery-trio` | Expert vs. LLM-augmented vs. data-driven (bnlearn hc / tabu / pc-stable) DAGs on 1 095 WoSIS Cerrado — SHD matrix + sensitivity of the adjustment set. |
| 🛠️ `llm-annotation-workflow` | Pre-annotation + Shiny review workflow (with DAG preview, dark mode and Zenodo export) to scale gold-standard from 72 to 300+ claims. |
| 🔗 `pillar1-pillar4-iv` | 2SLS instrumental variables with real-encoder embeddings as instruments: strongly relevant, and rejected by the Sargan test for all three exposures — a negative result. Plus Cinelli–Hazlett sensitivity analysis. |
| 🌀 `pillar4-pillar6-quantum` | Quantum kernel over foundation-model embeddings — Pillar 4 × Pillar 6 fusion with 5-fold spatial-CV benchmark vs ranger / RBF / Q-KRR baselines. |
| `bridges` | The other eleven cross-pillar bridge functions (Pillars 1, 2, 3, 5, 6, 7, 8, 9, 10), one small example and its caveat each. |
| `case-cerrado-end-to-end` | Real WoSIS benchmark: QRF vs. kriging vs. MoCo embedding (v1.3.1). |

Each vignette is written in the style of a short methods paper —
abstract, numbered sections with LaTeX derivations, shared BibTeX
bibliography (`vignettes/references.bib`).

------------------------------------------------------------------------

## Testing and continuous integration

- **4 619 passing expectations** across 879 `test_that` blocks in 127
  test files (`testthat`), measured on aarch64-apple-darwin23, R 4.6.2.
  20 expectations are skipped here, because their optional dependencies
  are absent; every skip is an explicit `skip_if_not_installed()` gate.
- **Gated dependencies:** `torch`, `dagitty`, `bnlearn`, `dbarts`,
  `spBayes`, `reticulate`, `terra`, `geodata`, `igraph`.
- **`R CMD check --as-cran`:** `2 NOTEs` at commit `28d93b6`. The
  per-item breakdown, including which items are package defects and
  which are artefacts of the checking machine, is in
  [`cran-comments.md`](https://github.com/HugoMachadoRodrigues/edaphos/blob/main/cran-comments.md);
  the log itself is committed at
  [`tools/status/check.log`](https://github.com/HugoMachadoRodrigues/edaphos/blob/main/tools/status/check.log).
- **CI:** GitHub Actions matrix on `macos-latest / R release`,
  `windows-latest / R release`, `ubuntu-latest / R devel`,
  `ubuntu-latest / R release`, `ubuntu-latest / R oldrel-1`,
  `ubuntu-latest / R release`. 1 of these 6 legs installs libtorch, so
  the torch-gated tests execute in CI rather than skipping.
- These figures are generated by `tools/status/patch-readme-metrics.R`
  from a real test run and a real check log. Do not edit them by hand.

------------------------------------------------------------------------

## Releases and roadmap

**Published releases.** Versions 0.1.0 to 1.6.0 were published on
2026-04-21–23 as [GitHub
Releases](https://github.com/HugoMachadoRodrigues/edaphos/releases),
each archived on Zenodo with its own DOI under the concept DOI
[10.5281/zenodo.19683708](https://doi.org/10.5281/zenodo.19683708),
which always resolves to the latest version. None was submitted to CRAN.

**The current release is 2.1.5** (2026-12-16,
[10.5281/zenodo.25297790](https://doi.org/10.5281/zenodo.25297790)), the
version the manuscript submitted to Environmental Data Science
describes. It changes no result of 2.1.4: it adds to three result
bundles what the manuscript now reports — the graph network’s interval
read from its exact predictive mixture, by distance to the training
data; the distance between each unvisited-site profile and the source of
its covariates; and the fold-level scores of each foundation encoder —
and `NEWS.md` lists the changes. It is archived on Zenodo under the
concept DOI
[10.5281/zenodo.19683708](https://doi.org/10.5281/zenodo.19683708).

**2.1.4** (2026-12-15,
[10.5281/zenodo.25295538](https://doi.org/10.5281/zenodo.25295538)). It
stopped shipping the benchmark’s per-profile targets and read the forest
intervals from the forests’ own quantiles.

**2.1.3** (2026-12-14,
[10.5281/zenodo.25202437](https://doi.org/10.5281/zenodo.25202437)). It
completed the guide to rebuilding the benchmark and stated two results
of the manuscript more exactly.

**2.1.2** (2026-12-12,
[10.5281/zenodo.25143050](https://doi.org/10.5281/zenodo.25143050)). It
corrected the guide to rebuilding the record-level samples.

**2.1.1** (2026-12-12,
[10.5281/zenodo.25114308](https://doi.org/10.5281/zenodo.25114308)). It
brought the manuscript and its reproduction guide in line with the 2.1.0
results.

**2.1.0** (2026-12-11,
[10.5281/zenodo.25079499](https://doi.org/10.5281/zenodo.25079499)). Its
result bundles were re-run after the Cerrado profiles were clipped to
the IBGE biome boundary.

**2.0.0** (2026-11-06,
[10.5281/zenodo.24017391](https://doi.org/10.5281/zenodo.24017391)). It
is not 0.9.0, the number the code carried during development until
November 2026: 0.9.0 already exists, as a public release with a
permanent DOI
([10.5281/zenodo.19697669](https://doi.org/10.5281/zenodo.19697669)),
and reusing it would put two different packages under one version. 2.0.0
is the major version above the last public release, as the breaking
changes since 1.6.0 warrant. Between 1.6.0 and 2.0.0 the development
history used internal labels from 1.7.0 to 4.1.0; none was ever tagged,
released or deposited, and the documentation no longer uses them.

**What 2.0.0 adds over 1.6.0** (all implemented and tested):

| Area | What |
|:---|:---|
| Pillars 7–10 | Bayesian hierarchical spatial models (Gibbs, RcppArmadillo and `spBayes` backends), neural operators (FNO, DeepONet), diffusion models (DDPM) and graph attention networks |
| Pillar 2 | Closed-form pedogenetic ODE, rewritten in identified coordinates; validated in carbon stock; benchmarked against equal-area splines and depth-as-covariate random forests |
| Pillar 1 | Causal-discovery trio (expert × LLM × data-driven); foundation embeddings as instruments (2SLS + Sargan); Cinelli & Hazlett sensitivity analysis |
| Pillar 4 × 6 | Quantum kernel over foundation-model embeddings, with a 5-fold spatial-CV benchmark |
| Cross-pillar | Native-query calibration of Pillars 1–6 through the `edaphos_posterior` interface introduced in 1.6.0; active-learning bridges for causal, temporal, Bayesian-spatial and diffusion models |
| Tooling | LLM annotation workflow with Shiny review; Zenodo export; pkgdown site; provenance records binding shipped result bundles to the scripts that produced them |

**Open research items**, named rather than numbered so that none can be
mistaken for a release:

| Item | Status |
|:---|:--:|
| Re-benchmark with a longer-trained MoCo v2 encoder (200 k steps): done, it scores worse than v1 | ✅ |
| Expand the LLM gold standard from 72 synthetic to 300+ real claims (done: 350 claims over 169 of 260 abstracts, `cerrado_gold_standard_v2.jsonl`) | ✅ |
| Weighted voting by default in [`causal_llm_ingest_abstract_voted()`](https://hugomachadorodrigues.github.io/edaphos/reference/causal_llm_ingest_abstract_voted.md), calibrated on the benchmark (done: F1 0.394 against 0.174 for majority) | ✅ |
| Zenodo deposit of the v2 gold standard (done: [10.5281/zenodo.25017084](https://doi.org/10.5281/zenodo.25017084)); v2.1 (done: [10.5281/zenodo.25018184](https://doi.org/10.5281/zenodo.25018184)) | ✅ |
| Gold standard v2.1: evidence spans, frozen test split, flags and a sensitivity analysis showing the benchmark’s conclusions survive 20% simulated label error | ✅ |
| CRAN submission of 2.0.0 (resubmitted 2026-12-09; passed the automatic pretests, in manual review) | 🚧 |
| rOpenSci submission | 📝 |

------------------------------------------------------------------------

## Citation

The current release is 2.1.5. To cite it:

> Rodrigues, H. (2026). *edaphos: Digital Soil Mapping with Causal,
> Physics-Informed and Generative Methods* (version 2.1.5) \[Software\].
> <https://github.com/HugoMachadoRodrigues/edaphos>.
> <https://doi.org/10.5281/zenodo.25297790>

``` bibtex
@software{Rodrigues_edaphos_2026,
  author    = {Rodrigues, Hugo},
  title     = {edaphos: Digital Soil Mapping with Causal, Physics-Informed
               and Generative Methods},
  year      = {2026},
  version   = {2.1.5},
  doi       = {10.5281/zenodo.25297790},
  url       = {https://github.com/HugoMachadoRodrigues/edaphos}
}
```

The DOI above is the version DOI of 2.1.5. The concept DOI,
[10.5281/zenodo.19683708](https://doi.org/10.5281/zenodo.19683708),
covers every version and always resolves to the latest; cite it when the
version does not matter.

An auto-generated citation is also available in R:

``` r

citation("edaphos")
```

If you use the capstone vignette specifically, please also cite the
paper that motivates its framework:

``` bibtex
@article{Zhang2026causal,
  author  = {Zhang, Lei and Wadoux, Alexandre M. J.-C.},
  title   = {Can Digital Soil Mapping Be Causal?},
  journal = {European Journal of Soil Science},
  volume  = {77},
  pages   = {e70284},
  year    = {2026},
  doi     = {10.1111/ejss.70284}
}
```

------------------------------------------------------------------------

## Selected references

- Batjes, N. H., Calisto, L., and de Sousa, L. M. (2024). Providing
  Quality-Assessed and Standardised Soil Data to Support Global Mapping
  and Modelling (WoSIS Snapshot 2023). *Earth System Science Data*
  **16**, 4735-4765.
- Bishop, T. F. A., McBratney, A. B., and Laslett, G. M. (1999).
  Modelling soil attribute depth functions with equal-area quadratic
  smoothing splines. *Geoderma* **91**, 27-45.
- Brus, D. J. (2019). Sampling for digital soil mapping: A tutorial
  supported by R scripts. *Geoderma* **338**, 464-480.
- Chen, R. T. Q., Rubanova, Y., Bettencourt, J., and Duvenaud, D. K.
  (2018). Neural Ordinary Differential Equations. *NeurIPS 2018*.
- Chen, T., Kornblith, S., Norouzi, M., and Hinton, G. (2020). A Simple
  Framework for Contrastive Learning of Visual Representations. *ICML
  2020*.
- Gal, Y. and Ghahramani, Z. (2016). Dropout as a Bayesian
  Approximation. *ICML 2016*.
- Havlicek, V. *et al.* (2019). Supervised learning with
  quantum-enhanced feature spaces. *Nature* **567**, 209-212.
- Jean, N. *et al.* (2019). Tile2Vec: Unsupervised representation
  learning for spatially distributed data. *AAAI 2019*.
- Lakshminarayanan, B., Pritzel, A., and Blundell, C. (2017). Simple and
  scalable predictive uncertainty estimation using deep ensembles.
  *NeurIPS 2017*.
- Lehmann, J. and Kleber, M. (2015). The contentious nature of soil
  organic matter. *Nature* **528**, 60-68.
- McBratney, A. B., Mendonça Santos, M. L., and Minasny, B. (2003). On
  digital soil mapping. *Geoderma* **117**, 3-52.
- Meinshausen, N. (2006). Quantile Regression Forests. *JMLR* **7**,
  983-999.
- Minasny, B. *et al.* (2008). Quantitative models for pedogenesis — A
  review. *Geoderma* **144**, 140-157.
- Minasny, B. *et al.* (2017). Soil carbon 4 per mille. *Geoderma*
  **292**, 59-86.
- Pearl, J. (2009). *Causality: Models, Reasoning, and Inference.* 2nd
  ed., Cambridge University Press.
- Poggio, L. *et al.* (2021). SoilGrids 2.0: producing soil information
  for the globe with quantified spatial uncertainty. *SOIL* **7**,
  217-240.
- Reichstein, M. *et al.* (2019). Deep learning and process
  understanding for data-driven Earth system science. *Nature* **566**,
  195-204.
- Settles, B. (2009). *Active learning literature survey.* University of
  Wisconsin-Madison.
- Shi, X. *et al.* (2015). Convolutional LSTM network: a machine
  learning approach for precipitation nowcasting. *NeurIPS 2015*,
  802-810.
- Textor, J. *et al.* (2016). Robust causal inference using directed
  acyclic graphs: the R package ‘dagitty’. *International Journal of
  Epidemiology* **45**, 1887-1894.
- Wadoux, A. M. J.-C., Minasny, B., and McBratney, A. B. (2020). Machine
  learning for digital soil mapping. *Earth-Science Reviews* **210**,
  103359.
- **Zhang, L. and Wadoux, A. M. J.-C. (2026). Can Digital Soil Mapping
  Be Causal? *European Journal of Soil Science* 77, e70284.**

------------------------------------------------------------------------

## License

MIT © Hugo Rodrigues. See
[`LICENSE.md`](https://github.com/HugoMachadoRodrigues/edaphos/blob/main/LICENSE.md).

------------------------------------------------------------------------

*Made with ❤️ for the Pedometrics community, by Hugo*

------------------------------------------------------------------------

### Notes for life

> *Education without ethics is only rhetoric.*
>
> *Power without reflection is violence.*
