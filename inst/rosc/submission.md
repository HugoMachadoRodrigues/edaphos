# rOpenSci pre-submission inquiry — edaphos v2.1.1

Notes for the author, not part of the issue. The issue body starts at
"Issue body" below and is pasted into a new issue opened with the
"Submit a presubmission inquiry" template at
<https://github.com/ropensci/software-review/issues/new/choose>.

- **Version**: 2.1.1
- **Status (2026-12-11).** Opened on 2026-12-11 as
  <https://github.com/ropensci/software-review/issues/844>, after PR 25 was merged
  (PR 24, the CRAN branch, waits for CRAN's decision). The issue body is final and follows the
  current template (`B-submit-a-presubmission-inquiry.md`). Decision: it
  is opened after PR 24 and PR 25 are merged into `main`, so that the
  repository the editors read matches the text (182 exports, the v2.1
  gold standard). Before opening, re-measure the commit counts in the
  Generative AI section and re-run `tools/status/facts.R` and
  `tools/status/render-submission-qa.R`.
- **When to open it.** A pre-submission inquiry only asks the editors
  about scope, and can be opened at any time. The full review has one
  timing rule: rOpenSci does not review a package while it or an
  associated manuscript is under review at another venue. The full
  submission therefore waits for the decision on the manuscript
  submitted to Environmental Data Science.
- **Which branch the editors see.** The Repository field points at the
  default branch, `main`. Its README is the one the editors read, so the
  inquiry is best opened after PR 24 (CRAN 2.0.0) and PR 25 (this work)
  are merged.
- **Before a full submission** (not needed for the inquiry):
  `srr` standards documented for the General standards and each chosen
  category, with `srr::srr_stats_pre_submit()` clean;
  `pkgcheck::pkgcheck()` reporting "This package may be submitted";
  `autotest` recommended. None of these has been run yet; neither `srr`
  nor `pkgcheck` is installed on the development machine.
- **Generative AI.** rOpenSci asks authors who used generative AI to
  describe the use and to affirm that all generated material has been
  carefully reviewed by the authors. The description is in the issue
  body. Decision of 2026-12-09: the issue body describes the use and the
  safeguards and does not add a blanket statement that all generated
  material has been reviewed.

---

## Issue body

Submitting Author Name: Hugo Rodrigues
Submitting Author Github Handle: <!--author1-->@HugoMachadoRodrigues<!--end-author1-->
Repository:  <!--repourl-->https://github.com/HugoMachadoRodrigues/edaphos<!--end-repourl-->
Submission type: <!--submission-type-->Pre-submission<!--end-submission-type-->
Language: <!--language-->en<!--end-language-->

---

-   Paste the full DESCRIPTION file inside a code block below:

```
Package: edaphos
Title: Digital Soil Mapping with Causal, Physics-Informed and Generative Methods
Version: 2.1.1
Authors@R:
    person("Hugo", "Rodrigues", , "rodrigues.machado.hugo@gmail.com",
           role = c("aut", "cre", "cph"),
           comment = c(ORCID = "0000-0002-8070-8126"))
Description: Digital soil mapping methods beyond regression trees,
    organised as ten pillars: causal inference with backdoor
    adjustment on pedogenetic directed acyclic graphs, instrumental
    variables and sensitivity analysis following Cinelli and Hazlett (2020)
    <doi:10.1111/rssb.12348>; physics-informed learning with a
    pedogenetic ordinary differential equation and a differentiable
    neural ordinary differential equation; four-dimensional pedometry
    with stacked convolutional long short-term memory networks and an
    ensemble Kalman filter; foundation models via 'SimCLR' and 'MoCo'
    contrastive pretraining on raster patches; active learning with
    hybrid uncertainty and diversity policies; quantum machine
    learning with a state-vector feature-map simulator and quantum
    kernel ridge regression; Bayesian hierarchical spatial models with
    a Gibbs sampler ('RcppArmadillo' backend); neural operators
    ('DeepONet' and the Fourier neural operator) over depth-function
    space; denoising diffusion probabilistic models for soil-property
    maps; and graph attention networks following Velickovic and others
    (2018) <doi:10.48550/arXiv.1710.10903>. A shared calibration class scores
    seven of the ten with the same uncertainty diagnostics. A synthesised
    Cerrado dataset is bundled so vignettes run offline. See McBratney,
    Mendonca Santos and Minasny (2003) <doi:10.1016/S0016-7061(03)00223-4>
    for the digital soil mapping framework.
License: MIT + file LICENSE
Encoding: UTF-8
Language: en-US
URL: https://github.com/HugoMachadoRodrigues/edaphos
BugReports: https://github.com/HugoMachadoRodrigues/edaphos/issues
Roxygen: list(markdown = TRUE)
Suggests:
    aqp,
    bnlearn,
    bslib,
    dagitty,
    dbarts,
    deSolve (>= 1.40),
    devtools,
    DiagrammeR,
    digest,
    dplyr,
    DT,
    geobr,
    geodata,
    ggdag,
    ggnewscale,
    ggplot2,
    ggridges,
    gstat,
    igraph,
    knitr,
    MASS,
    Matrix,
    mgcv,
    ontologyIndex,
    patchwork,
    reticulate,
    rmarkdown,
    scales,
    sf,
    shiny,
    shinyjs,
    sp,
    spBayes,
    stringdist,
    terra,
    testthat (>= 3.0.0),
    tidyr,
    torch,
    withr,
    yaml
Config/testthat/edition: 3
Config/Needs/website: pkgdown, DiagrammeR, ggdag, ggridges, ggnewscale,
    patchwork, scales
Config/Needs/check: rcmdcheck
Config/Needs/coverage: covr, xml2
Imports:
    clhs,
    httr2,
    jsonlite,
    ranger,
    Rcpp (>= 1.0.0),
    stats,
    tools,
    utils
LinkingTo:
    Rcpp,
    RcppArmadillo
VignetteBuilder: knitr
Depends:
    R (>= 4.0)
LazyData: true
Config/roxygen2/version: 8.1.1
```

## Scope

- Please indicate which category or categories from our [package fit policies](https://ropensci.github.io/dev_guide/policies.html#package-categories) or [statistical package categories](https://stats-devguide.ropensci.org/overview.html#overview-categories) this package falls under. (Please check one or more appropriate boxes below):

    **Data Lifecycle Packages**

	- [ ] data retrieval
	- [ ] data extraction
	- [ ] data munging
	- [ ] data deposition
	- [ ] data validation and testing
	- [ ] workflow automation
	- [ ] version control
	- [ ] citation management and bibliometrics
	- [ ] scientific software wrappers
	- [ ] field and lab reproducibility tools
	- [ ] database software bindings
	- [ ] geospatial data
	- [ ] translation

    **Statistical Packages**

	- [x] Bayesian and Monte Carlo Routines
	- [ ] Dimensionality Reduction, Clustering, and Unsupervised Learning
	- [x] Machine Learning
	- [x] Regression and Supervised Learning
	- [ ] Exploratory Data Analysis (EDA) and Summary Statistics
	- [x] Spatial Analyses
	- [ ] Time Series Analyses
	- [ ] Probability Distributions

- Explain how and why the package falls under these categories (briefly, 1-2 sentences).  Please note any areas you are unsure of:

  edaphos maps soil properties: every method takes georeferenced soil
  observations and covariates and returns spatial predictions with an
  uncertainty, which is why we put Spatial Analyses and Regression and
  Supervised Learning first. Bayesian and Monte Carlo Routines covers
  the hierarchical spatial model (a Gibbs sampler in RcppArmadillo, or
  `spBayes::spLM()`), and Machine Learning covers the neural and
  kernel methods (graph attention networks, neural operators, diffusion
  models, contrastive encoders, quantum kernel ridge regression). We are
  unsure how many categories one package should be reviewed against:
  documenting the standards of four categories across ten method
  families is a large job, and we would welcome the editors' view on
  which categories matter.

- If submitting a statistical package, have you already [incorporated documentation of standards into your code via the **srr** package](https://stats-devguide.ropensci.org/pkgdev.html#pkgdev-srr)?

  Not yet. We would like to confirm scope and categories before
  starting, because the answer to the question above decides which
  standards apply.

-   Who is the target audience and what are scientific applications of this package?

  Soil scientists and pedometricians who map soil properties (digital
  soil mapping) and want to test methods beyond the usual
  regression-tree pipeline under one protocol: causal adjustment on a
  pedogenetic graph, a physics-informed depth model, space–time models,
  foundation-model embeddings, active learning of sampling sites,
  Bayesian kriging, neural operators, diffusion models and graph
  attention networks. The methods share a calibration class
  (`edaphos_posterior`), so their intervals are scored with the same
  diagnostics, and a mapping function (`edaphos_map()`) that turns a
  fitted model into a map with its uncertainty. The package was used for
  a benchmark of these methods on 1,095 public soil profiles of the
  Brazilian Cerrado (WoSIS); the scripts that rebuild every shipped
  result are in `data-raw/`, and each result bundle records the script
  and package version that produced it.

-   Are there other R packages that accomplish the same thing? If so, how does yours differ or meet [our criteria for best-in-category](https://ropensci.github.io/dev_guide/policies.html#overlap)?

  We know of no R package that brings these method families together
  for soil mapping. Individual pieces overlap with established packages,
  which edaphos uses rather than reimplements: `ranger` for random and
  quantile regression forests, `spBayes` as an alternative sampler for
  the spatial model, `dagitty` and `bnlearn` for causal graphs, and
  `torch` for the neural methods. Classical geostatistics stays with
  `gstat`, which the package uses as a baseline (residual kriging in the
  Cerrado case study) rather than replaces. What edaphos adds is the soil-specific
  models, the common uncertainty interface across them, and a benchmark
  that reports where the newer methods do not beat a tuned forest. In
  that benchmark most of them do not, and the package says so.

-   (If applicable) Does your package comply with our [guidance around _Ethics, Data Privacy and Human Subjects Research_](https://devguide.ropensci.org/policies.html#ethics-data-privacy-and-human-subjects-research)?

  It involves no human subjects or personal data. The soil records come
  from public sources (WoSIS, SoilData), are not redistributed with the
  package (only aggregate results are shipped), and are downloaded from
  their sources by the scripts in `data-raw/`. The literature-extraction
  functions send abstracts to a language model only when the user calls
  them; by default they use a local model through Ollama, and remote APIs
  are used only with keys the user supplies.

-  Any other questions or issues we should be aware of?:

  1. **Breadth.** The package exports 182 functions across ten method
     families. Is it in scope as one package, or would the editors
     prefer it split (for example a core with the shared interface and
     separate packages for the neural methods)?
  2. **`torch`.** `torch` is in Suggests. The neural operators and the
     diffusion model use it when it is installed and fall back to pure R
     otherwise; the graph attention network runs in pure R by default,
     with `torch` as an option; the contrastive
     encoders, the ConvLSTM and the neural ODE need it and stop with an
     explanation when it is missing. `options(edaphos.torch = FALSE)`
     turns it off everywhere, which is how the CRAN checks run. Is this
     pattern acceptable?
  3. **CRAN and the paper.** Version 2.0.0 is under CRAN review
     (resubmitted 2026-12-09); 2.1.1, the version the paper describes, is
     on GitHub and Zenodo. A paper describing the package is in
     preparation; we will time the full submission so that it does not
     overlap with the paper's review.

## Use of Generative AI

- [x] Generative AI tools were used to produce some of the material in this submission.

Claude Code (Anthropic) was used throughout the development of the
package: on 2026-12-11, 223 of the 324 commits on `main`
carry a `Co-Authored-By: Claude` trailer, so the history shows which
changes it took part in. It wrote and revised code, tests,
documentation, vignettes and the analysis scripts in `data-raw/`, and
helped draft the manuscript. The repository has no `agents.md`. Codex
(OpenAI) recorded the author's review decisions for the
literature-extraction gold standard
([10.5281/zenodo.25017084](https://doi.org/10.5281/zenodo.25017084));
the decisions are the author's, and each is in
`inst/extdata/cerrado_gold_v2_review_audit.csv`. Version 2.1 of the
gold standard ([10.5281/zenodo.25018184](https://doi.org/10.5281/zenodo.25018184))
keeps those labels and adds evidence positions, a frozen test split and
a sensitivity analysis, all computed by fixed rules; no model decided
any label.

Language models are also a subject of the package. Pillar 1 extracts
causal claims from abstracts with local models, and Claude drafted the
candidate claims of the gold standard, which the author reviewed claim
by claim before any was used.

The safeguards against unchecked generated material are in the
repository:

- Numbers in the README, vignettes and manuscript are computed from
  shipped result bundles rather than typed; `tests/testthat/test-headline-claims.R`
  and related tests fail when a stated figure and its bundle disagree.
- The benchmark analyses state their decision rules before the run (see
  the headers of the `data-raw/` scripts). Where a run contradicted an
  earlier claim, the claim was withdrawn and `NEWS.md` says so.
- The test suite runs 4,619 expectations, with 0 failures.

---

## Appendix: quality-assurance figures

Measured, not typed; regenerated by `tools/status/render-submission-qa.R`
from `tools/status/facts.json`.

<!-- BEGIN GENERATED QA -- edit tools/status/render-submission-qa.R, not this -->

- **Unit tests**: 4 619 passing expectations across 879 `test_that` blocks in 127 test files, from a real run. Coverage spans every pillar's edge cases (NA inputs, degenerate matrices, reproducibility, device dispatch).
- **Examples**: every exported function has at least one `@examples`
  block (none is `\dontrun{}`; those that need Python, a live Ollama
  instance, an API key or a large download run in interactive sessions).
- **Vignettes**: 20 vignettes, plus 0 longer-form articles that are `.Rbuildignore`d to keep the vignette build tractable.
- **`R CMD check --as-cran`**: `Status: 2 NOTEs` (0 error(s), 0 warning(s), 2 note(s)). The per-item breakdown, including which items are package defects and which are artefacts of the checking machine, is in [`cran-comments.md`](../../cran-comments.md); the log itself is committed at [`tools/status/check.log`](../../tools/status/check.log).
- These figures are generated by `tools/status/render-submission-qa.R` from `tools/status/facts.json`, which is written from a real test run and a real check log. Do not edit them by hand: this block previously claimed 1 345 expectations, 14 vignettes and 0 notes, none of which was true.

<!-- END GENERATED QA -->
