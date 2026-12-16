# Changelog

## edaphos 2.1.5

This is the version the manuscript submitted to Environmental Data
Science describes. It changes no result of 2.1.4; three result bundles
gain what the manuscript now reports.

- `interval_width_vs_extrapolation.rds` scores the graph attention
  network’s 90% interval a second time, from the exact 5% and 95%
  quantiles of its predictive mixture (`P10mix` in `summary`,
  `width_P10mix` and `picp_P10mix` in `by_distance`), beside the
  interval read from eight draws.
- `piml_unvisited_site.rds` records, over the scored profiles, how many
  carry the covariates of their own site, the median, 95th percentile
  and maximum distance to the covariate source (`cov_match`), and Table
  11’s mean errors re-scored on the profiles within that 95th percentile
  and at matching coordinates (`by_match`).
- `p4_encoder_variants.rds` keeps each encoder’s fold-level RMSE, NSE
  and CRPS (`by_fold`), so the encoder without the carbon channel can be
  compared with least squares fold by fold.

## edaphos 2.1.4

This is the version the manuscript submitted to Environmental Data
Science describes. It renames `spatial_block_folds()` to
[`edaphos_block_folds()`](https://hugomachadorodrigues.github.io/edaphos/reference/edaphos_block_folds.md),
names the diffusion step count `n_steps`, builds the vignettes without
suggested packages, and applies the fixes from the rOpenSci package
checks and the `goodpractice` and `jarl` lints. It also stops shipping
the benchmark’s per-profile targets and changes how the forest intervals
are read, which changes the coverage and width of Pillars 4 and 5 in
Table 13 (point predictions are unchanged).

Changes to the benchmark bundles:

- `benchmark_wosis_6pillar.rds` no longer ships `posterior_bank`, whose
  `truth` vectors were the 1,095 log-transformed WoSIS topsoil values,
  nor the per-profile fold assignment. Reruns of
  `benchmark_wosis_6pillar.R` in December 2026 had written the complete
  bundle to `inst/extdata`, undoing the strip of August 2026. The script
  now writes the complete bundle to the record cache and ships the
  aggregates with `fold_sizes`. The guard test in
  `test-no-third-party-data.R` now also flags any numeric element named
  `truth`, `obs`, `target` or similar with 20 or more values.
- The 90% intervals of the quantile forests (P4 and P5) are the forest’s
  own 5% and 95% conditional quantiles. They were the 5% and 95% sample
  quantiles of the 99 forest quantiles used as draws, which fall near
  the 0.059 and 0.941 levels. The draws, and so the point prediction and
  CRPS, are unchanged. Table 13, Table 15 and Figure 14 use the same
  intervals; the grid-based values are kept as `picp90_grid` and
  `mpiw90_grid`.
- [`benchmark_fit_p10_gat()`](https://hugomachadorodrigues.github.io/edaphos/reference/benchmark_fit_p10_gat.md)
  returns the member predictions and residual scale in
  `metadata$member_means` and `metadata$sigma_resid`, so the full
  predictive mixture can be scored. The new `p10_mixture_interval.R`
  writes `p10_mixture_interval.rds`, which compares P10’s eight-value
  interval with the mixture’s exact quantiles and with more draws per
  member.
- `interval_width_vs_extrapolation.R` reads the intervals the benchmark
  recorded instead of refitting, and adds the correlation between
  interval width and absolute error.
- The `pillar1-causal` vignette builds in CRAN mode: a sentence read a
  value from a chunk that CRAN mode does not evaluate.
- `p4_encoder_variants.rds` keeps R-squared, interval width and time for
  every encoder, including the one trained without the carbon channel.

Changes from the rOpenSci pre-submission check (`pkgcheck`):

- Breaking change: `spatial_block_folds()` is now
  [`edaphos_block_folds()`](https://hugomachadorodrigues.github.io/edaphos/reference/edaphos_block_folds.md),
  because `spatialcvR` exports a function of the same name. The old name
  is no longer exported. It stays as an internal alias so that the
  producer scripts in `data-raw/` whose SHA-256 is recorded in the
  result bundles still re-run unchanged through `load_all()`.
- Six S3 methods gained examples:
  [`autoplot()`](https://ggplot2.tidyverse.org/reference/autoplot.html)
  for `edaphos_posterior`,
  [`predict()`](https://rspatial.github.io/terra/reference/predict.html)
  for the foundation classifier, regressor and ensemble and for the
  neural-ODE ensemble, and
  [`summary()`](https://rspatial.github.io/terra/reference/summary.html)
  for `edaphos_causal_kg`.
- The package no longer uses `<<-`:
  [`causal_ontology_agrovoc_align()`](https://hugomachadorodrigues.github.io/edaphos/reference/causal_ontology_agrovoc_align.md)
  fills its cache in a loop, and the patch reader and the LLM annotation
  loop return the error condition from
  [`tryCatch()`](https://rdrr.io/r/base/conditions.html) instead of
  assigning to the parent frame.
- `sp` is no longer suggested. The active-learning examples use the
  shipped `br_cerrado` grid, the active-learning vignette reads the 155
  `meuse` samples from
  [`gstat::meuse.all`](https://r-spatial.github.io/gstat/reference/meuse.all.html),
  and the great-circle test measures against `sf` on the WGS84 ellipsoid
  (through `lwgeom`, now suggested).
- The vignettes build when suggested packages are missing, which is how
  the editor’s check failed (`dagitty` was not installed). The
  time-varying effect chunks of `bridges` run only when `dagitty` is
  available, the case-study vignettes use base R instead of `dplyr` and
  `tidyr`, and the two-panel figure of the end-to-end case falls back to
  two plots without `patchwork`. With every suggested package installed
  the vignettes render the same output as before. `tidyr` is no longer
  suggested.

Changes from the `jarl` and `goodpractice` lints, none of which alters a
result:

- Idioms: `!all(x)` for `any(!x)`,
  [`lengths()`](https://rdrr.io/r/base/lengths.html) for
  `vapply(x, length, 0L)`,
  [`colMeans()`](https://rspatial.github.io/terra/reference/rowSums.html)
  and
  [`rowMeans()`](https://rspatial.github.io/terra/reference/rowSums.html)
  for `apply(x, k, mean)`, [`anyNA()`](https://rdrr.io/r/base/NA.html)
  for `any(is.na(x))`, and no
  [`sprintf()`](https://rdrr.io/r/base/sprintf.html) around constant
  strings.
- The unused internal `.gat_group_sum()` is removed.
- The tests call internal functions directly instead of through
  `edaphos:::`, and their mocks update a counter through an explicit
  environment instead of `<<-`. The vignettes and the scripts in
  `tools/` no longer use `<<-` either, and six vignettes no longer set
  `dpi` twice.
- Literal patterns are matched with `fixed = TRUE`, and the two
  release-bundle writers share one helper that zips from the parent
  directory and restores the working directory on exit.
- The tests use the specific expectations: `expect_identical()` where
  the values must match exactly (589 calls; 23 that compare a double
  with an integer or with floating-point arithmetic keep
  `expect_equal()`), `expect_length()`, `expect_named()`,
  `expect_type()`, `expect_s3_class()`, `expect_gt()` and its relatives,
  and one condition per expectation.

Further lint fixes:

- The number of diffusion steps in
  [`dm_cosine_schedule()`](https://hugomachadorodrigues.github.io/edaphos/reference/dm_cosine_schedule.md)
  and
  [`dm_fit()`](https://hugomachadorodrigues.github.io/edaphos/reference/dm_fit.md)
  is now `n_steps`. `T` still works, with a deprecation warning, so
  existing calls keep running; a fitted model stores the step count
  where it did, so saved fits load unchanged.
- [`switch()`](https://rdrr.io/r/base/switch.html) statements whose
  default called [`stop()`](https://rdrr.io/r/base/stop.html) now check
  their input first, and the two internal functions that only the tests
  used (`.gnn_gat_layer()` and `.piml_dydz()`) moved to a test helper.
- Fewer anonymous functions where the function can be passed directly,
  [`toString()`](https://rdrr.io/r/base/toString.html) for
  `paste(x, collapse = ", ")`,
  [`file.path()`](https://rdrr.io/r/base/file.path.html) for paths, no
  [`c()`](https://rdrr.io/r/base/c.html) around a single value, and no
  `if (!x) a else b`.
- Consecutive [`stopifnot()`](https://rdrr.io/r/base/stopifnot.html)
  calls are merged, and [`log()`](https://rdrr.io/r/base/Log.html) and
  [`sqrt()`](https://rdrr.io/r/base/MathFun.html) are applied once to a
  vector rather than to each element.
- The tests compare doubles with `expect_equal()` and an explicit
  tolerance, and integers with `expect_identical()`. A map predicted in
  chunks is compared with the whole map within the rounding a BLAS may
  introduce.
- Lines are at most 80 characters, except roxygen tables, `@examplesIf`
  conditions, test titles and long strings.

## edaphos 2.1.3

This is the version the manuscript submitted to Environmental Data
Science describes. It changes no package code and no result: it
completes the guide to rebuilding the benchmark and states the
regression’s advantage and the tree-cover test more exactly, after a
further pre-submission review.

### Reproduction

- The RUN-ORDER rebuild section now covers the encoder rows of Table 13
  and Table 14: the training of the two encoders, the two extra runs of
  `benchmark_wosis_p4_p5_p7.R` with `EDAPHOS_ENCODER` and
  `EDAPHOS_P457_OUT`, `p4_encoder_variants.R`, and `buffer_effect.R`.
- RUN-ORDER marks scripts that read intermediate results from
  `data-raw/build/` as `local outputs`; `p4_encoder_variants.R` was
  listed as `shipped data only`.

### Manuscript

- The advantage of least squares is stated for RMSE only, as in the
  Results: the encoder without the carbon channel has the highest mean
  NSE.
- The conclusion describes the tree-cover over-identification test as a
  failure to reject, not as a pass.

## edaphos 2.1.2

This is the version the manuscript submitted to Environmental Data
Science describes. It changes no package code and no result: it corrects
the guide to rebuilding the record-level samples and states two results
of the manuscript more exactly, after a further pre-submission review.

### Reproduction

- The RUN-ORDER section “Rebuilding the record-level samples” now gives
  the whole sequence from an empty cache: the three samples, a check,
  the benchmark chain (`causal_cerrado_real.R`,
  `benchmark_wosis_p4_p5_p7.R`, `benchmark_wosis_6pillar.R`) with where
  each writes, the depth analyses, the manifest and the aggregates.
- `records.R` creates the record cache on first use, so the first script
  of a rebuild can write into it.
- `check_record_totals.R` counts the four totals from the profiles
  themselves, with the filter of the script that uses them, instead of
  reading them from bundles that the rebuild had not yet written. Each
  line reads `ok`, `missing` or `different sample`, so a changed WoSIS
  extract is no longer confused with a step that has not run.
- `records_manifest.R` (new) writes the `MANIFEST.csv` that
  `paper_record_aggregates.R` records as provenance; until now only
  `restore_records.R` wrote it.

### Manuscript

- Table 13 is described with one ranking, over the seven configurations
  it prints; its runtime column is stated as the total over the five
  folds.
- The instrumental-variable result is stated as what the tests show: the
  over-identifying restrictions are rejected for precipitation and clay,
  not for tree cover, whose instruments are not thereby validated, and a
  rejection may also reflect a wrongly specified outcome equation. The
  first-stage F statistics are reported as observed rather than as “in
  the thousands”.

## edaphos 2.1.1

This is the version the manuscript submitted to Environmental Data
Science describes. It changes no package code and no result: it brings
the manuscript in line with the 2.1.0 results after a further
pre-submission review, and redraws its figures and tables.

### Reproduction

- `data-raw/check_record_totals.R` (new) checks that the local record
  cache holds the samples the manuscript reports, 1,095 benchmark, 1,096
  causal and 281 depth profiles with 239 in the monotone domain, against
  the shipped aggregates as well, and stops with an error if any total
  differs.
- The manuscript no longer has supplementary material. The RUN-ORDER of
  the `data-raw/` scripts, previously shipped inside the zip offered as
  Supplementary File 2, is now written to `data-raw/RUN-ORDER.md` by
  `tools/build_run_order.R` (formerly `tools/build_s2_pipeline.R`), and
  the manuscript’s reproducibility section describes it.
- The RUN-ORDER gains a section, “Rebuilding the record-level samples”,
  giving the order in which the samples are rebuilt from the WoSIS
  extract of April 2026 starting from an empty cache. It no longer
  presents `restore_records.R` as the source of the published samples:
  that script restores the August 2026 snapshot, taken before the biome
  clip, and serves 2.0.0. `restore_records.R`, `records.R` and
  `paper/README.md` say the same.

### Manuscript

- The methods are stated as mathematics: the predictive-posterior class
  and every score (PICP, MPIW, CRPS, interval score, NSE, R-squared),
  the buffered fold definition, each benchmark method’s predictive
  distribution, the backdoor adjustment, cluster bootstrap, robustness
  value, implied-independence test and 2SLS, and the model of each
  pillar, each with its reference and checked against the code. Where
  the code departs from the textbook form the text says so (the
  hierarchical model fixes its correlation rate at a profile estimate;
  the graph network puts the distance weight inside the attention
  logits; the quantile forest’s nominal 90% interval is in effect 88%).

- Every figure is redrawn at print size with one colour per method, and
  a new Figure 1 summarises the protocol; Figure 13 shows the k = 8
  graph the benchmark uses. Every table is set in one `flextable` style.

- Figure and table captions are short; what they used to explain is in
  the text.

- The Pillar 5 example called
  [`al_query()`](https://hugomachadorodrigues.github.io/edaphos/reference/al_query.md)
  with an argument it does not take; it now passes `n`.

- The introduction and discussion no longer say that adjustment
  demonstrated confounding; precipitation and clay are described as
  associations.

- The data section states the covariates, resolutions and complete-case
  filters of the benchmark and of the causal analysis separately.

- Table 13 shows the foundation-embedding pipeline with the encoder
  pre-trained without the SoilGrids carbon channel beside the published
  one; least squares leads in RMSE, and the encoder without the channel
  has the highest NSE of the configurations shown.

- Captions of Tables 1, 7, 13 and 14 and the depth results state what
  each number is computed on.

## edaphos 2.1.0

Every result bundle the manuscript reads was re-run for it; the
Corrections section lists what changed and why.

### New features

- [`causal_llm_ingest_abstract_voted()`](https://hugomachadorodrigues.github.io/edaphos/reference/causal_llm_ingest_abstract_voted.md)
  now votes by weighted confidence by default, with each backend
  weighted by its model’s precision on the extraction benchmark
  ([`causal_llm_vote_weights()`](https://hugomachadorodrigues.github.io/edaphos/reference/causal_llm_vote_weights.md),
  new). On the 260 benchmark abstracts this rule reached F1 0.394
  against 0.174 for the previous default, a 2-of-3 majority
  (`data-raw/llm_vote_benchmark.R`,
  `inst/extdata/llm_vote_benchmark.rds`). Backends whose model was not
  benchmarked fall back to majority voting, with a message; pass
  `voting = "majority"` for the previous behaviour.

- [`llm_evidence_span()`](https://hugomachadorodrigues.github.io/edaphos/reference/llm_evidence_span.md)
  ties a claim to the exact passage of its abstract, and
  [`llm_annotation_agreement()`](https://hugomachadorodrigues.github.io/edaphos/reference/llm_annotation_agreement.md)
  measures agreement between two annotations of the same abstracts
  (positive specific agreement, and Cohen’s kappa where it is defined).
  The annotation app records the reviewer’s certainty in each decision
  and the span of each claim’s evidence.

- Gold standard v2.1 (`cerrado_gold_standard_v2.1.jsonl`) keeps every v2
  label and adds evidence spans, a frozen stratified train/test split
  (`cerrado_gold_v2_split.csv`) and flags. A pre-declared sensitivity
  analysis (`llm_gold_v21_sensitivity.rds`) shows that the benchmark’s
  conclusions (the ranking of the local models, and the weighted vote’s
  advantage over majority voting) hold with up to 20% simulated label
  error and with every flagged claim set aside.

- The reviewed v2 extraction gold standard is archived on Zenodo under
  CC BY 4.0 (DOI 10.5281/zenodo.25017084), built by
  `data-raw/llm_gold_v2_zenodo.R`. Version 2.1 is archived as a new
  version of the same record (DOI 10.5281/zenodo.25018184), built by
  `data-raw/llm_gold_v21_zenodo.R`.

- [`edaphos_map()`](https://hugomachadorodrigues.github.io/edaphos/reference/edaphos_map.md)
  maps a fitted model over a `terra` raster of covariates, an `sf` set
  of points, or a data frame, and returns the prediction with its
  uncertainty (`mean`, `sd` and quantile layers) in the same form as the
  input. It supports Pillar 7
  ([`bhs_fit()`](https://hugomachadorodrigues.github.io/edaphos/reference/bhs_fit.md),
  posterior predictive draws), Pillar 5
  ([`al_fit()`](https://hugomachadorodrigues.github.io/edaphos/reference/al_fit.md),
  quantile regression forest), [`lm()`](https://rdrr.io/r/stats/lm.html)
  (prediction interval), `ranger()` with `quantreg = TRUE`, and, mean
  only, [`glm()`](https://rdrr.io/r/stats/glm.html) and any model whose
  [`predict()`](https://rspatial.github.io/terra/reference/predict.html)
  returns one number per location. The getting-started vignette now ends
  with a map.

- [`foundation_weights_norm_stats()`](https://hugomachadorodrigues.github.io/edaphos/reference/foundation_weights_norm_stats.md)
  returns the per-channel training mean and sd an encoder was
  standardised with, from the `metadata.json` published next to its
  weights (or from a local encoder directory). An encoder is only used
  correctly on inputs standardised this way.

- [`llm_annotation_vocabulary()`](https://hugomachadorodrigues.github.io/edaphos/reference/llm_annotation_vocabulary.md)
  has 48 terms, each with a definition (`definitions = TRUE`): soil
  properties and, above all, management practices with a defined
  direction (`native_vegetation_conversion`, `no_tillage`,
  `cover_crops`, `integrated_systems`, …), so a claim such as
  “converting native Cerrado to pasture lowered carbon” has an
  unambiguous sign. The extraction prompt of
  [`causal_llm_extract()`](https://hugomachadorodrigues.github.io/edaphos/reference/causal_llm_extract.md)
  now lists the vocabulary with its definitions and asks for a polarity,
  which the returned data frame carries.

- A second LLM-extraction gold standard on real text:
  `cerrado_gold_v2_corpus.jsonl` holds 260 open-licence abstracts (CC BY
  or public domain, each with its DOI and licence), and
  `cerrado_gold_standard_v2.jsonl` 350 causal claims over 169 of those
  abstracts (the other 91 carry none), read and decided by the author,
  with every decision in `cerrado_gold_v2_review_audit.csv`. The first
  gold standard’s 30 abstracts were synthetic.

- [`dm_fit()`](https://hugomachadorodrigues.github.io/edaphos/reference/dm_fit.md)
  gains `batch_size` for the torch backend, which now runs one batched
  forward pass instead of a loop over patches, so it trains on thousands
  of patches.

### Corrections

- **The Cerrado samples are now clipped to the biome.** The causal
  sample and the multi-horizon depth sample were drawn from a
  longitude/latitude rectangle, so many of their profiles lay outside
  the Cerrado (1,807 of 3,077 and 817 of 1,105). Both are now clipped to
  the IBGE (2019) biome polygon (`data-raw/cerrado_domain.R`), with the
  benchmark’s topsoil rule (shallowest horizon from 0 cm ending at 5–30
  cm, positional uncertainty ≤ 2 km) applied to the causal sample and
  exact duplicate profiles removed from the depth sample. Every
  downstream analysis was re-run. The causal sample is now 1,096
  profiles and the depth sample 281. What changed:

  - Tree cover no longer demonstrates confounding. Its naive association
    (0.62) moves away from zero under adjustment (1.44, interval
    spanning zero); the “eightfold collapse” reported before came from
    profiles outside the biome.
  - Precipitation and clay remain robust (RV 0.10 and 0.25).
  - The depth benchmark’s RMSE is driven by a single record — a B22
    horizon at 100–150 cm recorded as 430 g/kg under horizons of at most
    7 g/kg — and not by “buried organic horizons”. Its median absolute
    error is 0.70 g/kg.
  - The derived advection–reaction model and the attenuating-rate
    equation are tied on mean absolute error.
  - Neither external anchor supports the interpretation of the
    depth-function parameters: the Hassink slope is negative and not
    significant.
  - The neural depth operator on real pedons is also beaten by carrying
    the shallowest value down.

- `data-raw/buffer_effect.R` now runs buffered and unbuffered folds with
  identical settings, so the only difference between the two columns is
  which training rows are discarded.

- `data-raw/interval_width_vs_extrapolation.R` now reports coverage,
  width and error by distance quartile. All three intervals include
  residual noise.

- `data-raw/piml_specification_checks.R` (new) computes the median κ and
  the lognormal-versus-Gaussian comparison the manuscript quotes, which
  had been typed in by hand.

- `data-raw/publish_bundle.R` (new) strips third-party records from a
  regenerated bundle and keeps the full copy in the local record cache.
  It replaces the one-shot `strip_third_party_records.R` for re-runs.

- Covariate sources are now named correctly: SoilGrids 2.0 (Poggio et
  al.

  2021. and ESA WorldCover 2020, not “Copernicus tree cover”.

- Every README example was re-run on 2026-12-09. The active-learning
  output and the Pillar 2 figures were stale: the loop’s out-of-bag RMSE
  ends at 5.51 g/kg, not 4.94, and does not fall steadily, so the README
  no longer calls it a learning curve; the colusa fit’s deepest horizon
  has travelled 19% of the way to its asymptote, not 0%. The README
  figures were regenerated. The causal-posterior example now creates the
  cluster column it requires, and the voting example uses the weighted
  rule the local-model benchmark favours.

- [`print()`](https://rdrr.io/r/base/print.html) on an encoder from
  [`foundation_weights_load()`](https://hugomachadorodrigues.github.io/edaphos/reference/foundation_weights_load.md)
  showed none of its fields; it now reports the registry name and
  dimensions.

- The
  [`temporal_convlstm_cell()`](https://hugomachadorodrigues.github.io/edaphos/reference/temporal_convlstm_cell.md)
  example still demonstrated the crash on an even `kernel_size` that the
  constructor now refuses, and failed.

- **Five fixes to Pillars 3, 6 and 10, and the bundles that depended on
  them re-run.**

  - [`quantum_krr_posterior()`](https://hugomachadorodrigues.github.io/edaphos/reference/quantum_krr_posterior.md)
    returned a posterior mean on the centred scale:
    [`quantum_krr_fit()`](https://hugomachadorodrigues.github.io/edaphos/reference/quantum_krr_fit.md)
    subtracts `mean(y)` and
    [`predict()`](https://rspatial.github.io/terra/reference/predict.html)
    adds it back, but the posterior did not, so its intervals sat near
    zero. It now adds the intercept and agrees with
    [`predict()`](https://rspatial.github.io/terra/reference/predict.html).
  - [`benchmark_fit_p6_quantum()`](https://hugomachadorodrigues.github.io/edaphos/reference/benchmark_fit_p6_quantum.md)
    fitted its PCA and its `[-pi, pi]` rescaling on training and test
    rows together. Both are now fitted on the training rows and applied
    to the test rows.
  - The RBF-KRR baseline in
    [`qf_krr_benchmark()`](https://hugomachadorodrigues.github.io/edaphos/reference/qf_krr_benchmark.md)
    solved the ridge on the uncentred response; it now centres it, as
    the quantum KRR does.
  - [`temporal_kalman_update()`](https://hugomachadorodrigues.github.io/edaphos/reference/temporal_kalman_update.md)
    stored one gain norm per observation under the name `gain_row_norm`.
    `gain_row_norm` is now the per-cell H × W map it was documented as,
    and the per-observation norms are in `gain_obs_norm`.
  - The inner cross-validation that calibrates Pillar 10’s interval now
    uses the same spatial buffer as the outer folds it runs inside.

  Re-run: `benchmark_wosis_6pillar.rds` (P6 rows only),
  `buffer_effect.rds`, `quantum_foundation_cerrado.rds`,
  `quantum_foundation_real_moco-v1.rds`,
  `capstone_native_calibration.rds` and `capstone_campaign_results.rds`.
  Shipped numbers that changed:

  - P6 in the six-method benchmark: pooled RMSE 0.663 → 0.661, pooled
    NSE −0.019 → −0.011, fold-mean PICP90 0.663 → 0.676. It is still
    fifth of six and still below the achievable null.
  - The buffer comparison: P6 is now marginally better with the buffer
    (Δ RMSE −0.002) instead of worse. The ranking is unchanged.
  - P6 native calibration: PICP90 0.613 → 0.853 and RMSE 23.11 → 16.41.
    The interval was being scored off-centre; Q-KRR now under-covers
    modestly instead of failing.
  - The synthetic-stack quantum benchmark: the order by pooled R² is now
    ranger, quantum KRR on foundation PCs, quantum KRR on raw
    covariates, then RBF-KRR. Previously quantum KRR on raw covariates
    led. Every pooled R² is still negative, and 16 of the 20 fold values
    are negative (previously 17). On the real stack, 15 of 20 are
    negative.

- **[`piml_prior_literature()`](https://hugomachadorodrigues.github.io/edaphos/reference/piml_prior_literature.md)
  read its noise scale on the wrong scale.** `sigma_scale = 2` was meant
  as 2 g/kg but, under the lognormal likelihood that
  [`piml_profile_fit_bayesian()`](https://hugomachadorodrigues.github.io/edaphos/reference/piml_profile_fit_bayesian.md)
  uses by default, it was a coefficient of variation of 200%. The
  default now depends on the new `family` argument (for lognormal and
  gamma it is the equivalent CV, 0.231), and the Bayesian fit warns when
  the prior’s family differs from the fit’s.
  `piml_prior_sensitivity.rds` was re-run: the widest arm then needed
  longer chains, so all three arms now run 150,000 iterations with
  50,000 of burn-in (maximum split-R-hat 1.004). The conclusion holds
  and is milder: only mu moves by more than half a posterior standard
  deviation (0.53, previously 0.67), the rest between 0.04 and 0.24
  (previously 0.10 to 0.34).

- **Pillar 10 graphs and the GAT tuning.** With `edges = "hybrid"`, a
  pair of profiles near in both covariate and geographic space entered
  the graph twice and took double weight in the attention softmax (about
  9% of hybrid edges on the Cerrado benchmark). It now enters once. The
  nested-CV comparison with QRF (`data-raw/pillar10_gat_tuning.R`) also
  used outer folds without the 68 km buffer of the six-method benchmark;
  it now scores exactly that buffered split, with buffered inner folds.
  Re-run, the tuned GAT no longer leads the tuned QRF: pooled NSE 0.111
  against 0.161 (previously 0.184 against 0.165), difference −0.050 with
  a 95% block-bootstrap interval of \[−0.166, +0.026\].
  [`gnn_build_graph()`](https://hugomachadorodrigues.github.io/edaphos/reference/gnn_build_graph.md)
  refuses missing coordinates, `gnn_fit_ensemble(seed = NULL)` no longer
  means seed 0, and the torch backend now honours `weight_decay`,
  `residual` and `average_heads`, which it used to ignore.

- **Pillar 4 encoder variants**
  (`inst/extdata/p4_encoder_variants.rds`). An encoder trained without
  the SoilGrids carbon channel scores no worse than the published v1
  (NSE 0.202 against 0.182), so the embeddings’ benchmark position does
  not come from that leak. A v2 encoder trained 10 times longer (200 k
  steps) scores worse (NSE 0.147, paired p = 0.001), and over its
  embeddings the quantum kernel still does not beat raw covariates
  (`quantum_foundation_real_moco-v2.rds`). v1 stays the default.

- **A full review of every exported function** found and fixed about 80
  smaller defects, each with a regression test. Among them:
  [`causal_structure_learn()`](https://hugomachadorodrigues.github.io/edaphos/reference/causal_structure_learn.md)
  with `method = "mmhc"` always failed; `causal_al_query()` ranked by
  leverage instead of by the reduction in the exposure coefficient’s
  variance;
  [`causal_dag_test()`](https://hugomachadorodrigues.github.io/edaphos/reference/causal_dag_test.md)
  ignored latent nodes; `foundation_finetune()` modified the caller’s
  encoder in place and validated in training mode;
  [`no_fno_fit()`](https://hugomachadorodrigues.github.io/edaphos/reference/no_fno_fit.md)
  did not truncate modes above `n_modes` and failed on GPU devices;
  [`predict.edaphos_bhs()`](https://hugomachadorodrigues.github.io/edaphos/reference/predict.edaphos_bhs.md)
  recycled rows with missing covariates;
  [`llm_preannotate()`](https://hugomachadorodrigues.github.io/edaphos/reference/llm_preannotate.md)
  cached failed extractions and keyed its cache without the model;
  [`causal_corpus_scielo()`](https://hugomachadorodrigues.github.io/edaphos/reference/causal_corpus_scielo.md)
  now reaches SciELO through Crossref, because the SciELO search API it
  used has gone. None of these changed a shipped result.

- **The v1 encoder’s training normalisation was never lost.** The
  weights registry, the README and the documentation said its
  per-channel mean and sd were “never persisted” and “unrecoverable”,
  and the real-stack IV and Pillar 4 benchmark standardised over their
  own area instead. The statistics are in the `metadata.json` deposited
  with the weights on Zenodo in April 2026. The registry now points to
  it, and both analyses were re-run with them: the Pillar 4 embeddings
  move from fourth to second by skill in the six-method benchmark (NSE
  0.125 to 0.182), and in the real-stack IV the over-identification test
  now rejects the instruments for mean annual precipitation (p = 5.8e-8)
  as well as clay.

- [`foundation_build_cerrado_stack()`](https://hugomachadorodrigues.github.io/edaphos/reference/foundation_build_cerrado_stack.md)
  snaps its box to the resolution grid, so a stack coincides cell for
  cell with the encoders’ training stack (it used to sit half a cell off
  it).

- Tree cover is a fraction from 0 to 1; the IV, sensitivity and capstone
  results labelled it “%”.

- [`llm_preannotate()`](https://hugomachadorodrigues.github.io/edaphos/reference/llm_preannotate.md)
  no longer gives a claim polarity `"+"` when the model returned none,
  and the annotation app reads the package vocabulary instead of a stale
  22-term copy.

- `data-raw/capstone_campaign_run.R` keeps its record-level slots in the
  local record cache, so re-running it no longer puts third-party
  coordinates back into `inst/extdata`.

- The Cinelli–Hazlett robustness table
  (`causal_sensitivity_cerrado.rds`, the README and
  [`vignette("pillar1-pillar4-iv")`](https://hugomachadorodrigues.github.io/edaphos/articles/pillar1-pillar4-iv.md))
  is rebuilt from the current real-stack IV fit. Its IV rows had been
  computed from an earlier fit on a synthetic covariate stack, and its
  proxy-IV rows referred to a fit that no longer exists. The vignette
  now computes its numbers from the bundle, and a test checks the README
  table against it.

- The README, two vignettes and a script comment said the real covariate
  stack for the IV refit was not implemented. It is:
  `data-raw/causal_iv_benchmark_real.R` builds it when
  `EDAPHOS_IV_REAL_STACK=1`, and the shipped IV fit used it.

- [`vignette("edaphos-paper")`](https://hugomachadorodrigues.github.io/edaphos/articles/edaphos-paper.md):
  the fold count, the number of methods below the achievable null, and
  the least accurate method are now computed rather than typed (they
  read “0 folds”, 3 and quantum; they are 5, 2 and GAT).

## edaphos 2.0.0

edaphos is a research package for digital soil mapping beyond
regression-tree models, organised around ten methodological pillars: (1)
causal inference — backdoor adjustment on pedogenetic DAGs, instrumental
variables, Cinelli–Hazlett sensitivity, and LLM knowledge-graph
extraction; (2) physics-informed ML — a parametric pedogenetic ODE and a
differentiable Neural ODE; (3) 4D pedometry — stacked ConvLSTM with an
Ensemble Kalman Filter; (4) foundation models — SimCLR / MoCo-v2
contrastive pre-training on raster patches; (5) autonomous active
learning; (6) quantum ML — a ZZFeatureMap state-vector simulator and
quantum kernel ridge regression; (7) Bayesian hierarchical spatial
models (Gibbs / RcppArmadillo); (8) neural operators (DeepONet, Fourier
Neural Operator); (9) diffusion models (DDPM) for soil-map patches; and
(10) graph attention networks. A unified `edaphos_posterior` class lets
seven of the ten pillars be scored with the same calibration
diagnostics; Pillars 8, 9 and 10 have no coercion method and are absent
from that comparison. The deep-learning pillars default to
`backend = "auto"` — the trained torch model when a working libtorch is
present, otherwise a pure-R reference path.
`options(edaphos.torch = FALSE)` keeps `"auto"` on the pure-R path
without loading torch.

This is the first release since 1.6.0 and the first prepared for CRAN
submission. The API may still change before that submission.

### Release status

Versions 0.1.0 to 1.6.0 were published on 2026-04-21–23 as GitHub
Releases, each archived on Zenodo with its own DOI under the concept DOI
10.5281/zenodo.19683708; none went to CRAN. The code released here was
numbered 0.9.0 while it was being developed, until November 2026, which
collided with the published 0.9.0 (DOI 10.5281/zenodo.19697669) – a
permanent record of a different package. This release is therefore
**2.0.0**, the major version above the last public release. (An earlier
version of this paragraph said the package “has never been released”;
the seventeen GitHub Releases and Zenodo deposits say otherwise.)

Between 1.6.0 and this entry, `NEWS.md` carried 43+ version-numbered
sections (up to 4.1.0) written within a single development sprint. Those
were internal labels, not releases: none was tagged, released or
deposited. They are preserved in the git history; `NEWS.md` is reset
here to a single honest development entry. Live, measured status (test
counts, check result, install size) is generated into `STATUS.md` and
`cran-comments.md` by the scripts in `tools/status/`, not written by
hand.

### The v1 encoder’s training statistics are published

- The weights registry and the help pages said the training mean and sd
  of `edaphos-cerrado-moco-v1` were unrecoverable. They are in the
  `metadata.json` deposited with the weights;
  [`foundation_weights_list()`](https://hugomachadorodrigues.github.io/edaphos/reference/foundation_weights_list.md)
  now reports `norm_stats_status = "published"` and the address. The
  shipped instrumental-variable figures were computed with
  area-of-interest statistics and still say so.

### Output paths are the caller’s choice

- [`llm_preannotate()`](https://hugomachadorodrigues.github.io/edaphos/reference/llm_preannotate.md)
  and
  [`llm_annotation_launch()`](https://hugomachadorodrigues.github.io/edaphos/reference/llm_annotation_launch.md)
  no longer have a default `output_path`: it must be given, and neither
  writes anywhere the caller did not name. To review a draft in place,
  pass its path twice.
- No help page uses `\dontrun{}` or `:::`. Examples that need Python, an
  Ollama server, an API key or a large download run in interactive
  sessions; the rest run.

### English throughout; “pilar” renamed to “pillar”

- Every vignette, figure, comment and label is now in English. Five
  vignettes were in Portuguese and have been translated; `DESCRIPTION`
  declares `Language: en-US`.
- Identifiers used “pilar”, the Portuguese word. They now say “pillar”:
  `vignette("pilar6-quantum")` is
  [`vignette("pillar6-quantum")`](https://hugomachadorodrigues.github.io/edaphos/articles/pillar6-quantum.md),
  and so on for all fifteen pillar vignettes and articles. On the
  pkgdown site the old article addresses redirect to the new ones. No
  exported function carried either spelling.
- Three bundles are renamed — `pillar8_real_pedons.rds`,
  `benchmark_wosis_6pillar.rds`, `pillar10_gat_tuning.rds` — and the two
  capstone bundles’ labels are translated (“Tree cover (%)”, “Clay (%)”,
  “SOC (g/kg)”, column `pillar`). No value changed: the script that did
  it, `data-raw/rename_bundles_to_english.R`, checks that reversing the
  relabelling gives back the original object exactly, and it records
  itself in each bundle’s provenance with the previous producer kept in
  the chain.

### Print methods that misstated what they printed

Found by snapshot-testing every print and summary method; each fix has a
test that fails on the old output.

- `print(<edaphos_dag_test>)` declared a DAG “not compatible with the
  data” when any single conditional-independence test rejected at 5%,
  with no correction for the number of tests (6 of 66 rejected where 3.3
  are expected by chance). The verdict now uses Holm’s correction, and
  the print shows the unadjusted count beside the number expected by
  chance.
  [`causal_dag_test()`](https://hugomachadorodrigues.github.io/edaphos/reference/causal_dag_test.md)
  stores `n_rejected_holm`.
- `print(<edaphos_gnn_gat>)` reported the last epoch’s loss as “final
  MSE” for a model whose returned weights came from the early-stopping
  epoch – sometimes epoch 1, the untrained weights. It now names the
  epoch whose weights were returned and labels the loss as what it is
  (standardised scale, ridge penalty included).
- `print(<edaphos_piml_bayes>)` headlined the MAP noise sigma, which can
  lie outside the same print’s 95% interval, under a “natural scale”
  heading. It is now labelled as the posterior mode, with its meaning
  per family (a coefficient of variation under the lognormal).
- `print(<edaphos_causal_effect>)` said the naive effect was “likely
  confounded” whatever the numbers; it now prints adjusted minus naive.
- Smaller: the GAT and GAT-embedding prints counted embedding columns
  differently; the GAT ensemble counted held-out nodes as trained on;
  spatial-fold percentages had the wrong denominator; ConvLSTM-ensemble
  losses below 5e-5 printed as 0.0000.

### Results that were wrong without saying so

- `bhs_fit(backend = "spBayes")` is a full peer of `"gibbs"` and
  `"rcpp"`. It used to return draws and nothing else:
  [`predict()`](https://rspatial.github.io/terra/reference/predict.html)
  and
  [`al_query_bhs()`](https://hugomachadorodrigues.github.io/edaphos/reference/al_query_bhs.md)
  refused it and
  [`as_edaphos_posterior()`](https://hugomachadorodrigues.github.io/edaphos/reference/as_edaphos_posterior.md)
  crashed. It now carries the same fields, and
  [`predict()`](https://rspatial.github.io/terra/reference/predict.html)
  delegates to
  [`spBayes::spPredict()`](https://finleya.github.io/spBayes/reference/spPredict.html),
  so the uncertainty in the sampled `phi` reaches the predictive
  interval. New field `phi_method` says whether `phi_hat` is a profile
  MLE or a posterior median.
- [`al_query_bhs()`](https://hugomachadorodrigues.github.io/edaphos/reference/al_query_bhs.md)
  serves `backend = "rcpp"` fits, which store the same draws as
  `"gibbs"`; it gates on the fields it reads, not on the backend’s name.
- [`foundation_embed_at_coords()`](https://hugomachadorodrigues.github.io/edaphos/reference/foundation_embed_at_coords.md)
  no longer turns a failed raster read, or a patch over NoData, into an
  embedding. Both used to be filled with channel means and encoded like
  data. Those rows are now `NA` with a warning; new argument
  `max_na_share` (default 0.5) sets how much missing data a patch may
  have; attribute `na_share` reports each row’s imputed share.
- [`quantum_kernel()`](https://hugomachadorodrigues.github.io/edaphos/reference/quantum_kernel.md)
  refuses a `reps` that is not a whole number \>= 1 (`reps = 0` returned
  an all-ones kernel), and both backends stop before allocating more
  than 8 GB of state vectors (`backend = "r"` had no guard at all).
- `quantum_vqe_fit(seed =)` did not make a run reproducible, though its
  documentation said so: it seeded numpy’s global generator, while
  qiskit-algorithms draws the initial point and SPSA’s perturbations
  from its own, and Aer samples shot noise from a third. It now seeds
  all three; a seeded run repeats to the last bit. On `"aer_shots"` this
  means the same noise draw at every evaluation (Aer’s semantics), which
  the help page states.
- [`causal_iv_fit_2sls()`](https://hugomachadorodrigues.github.io/edaphos/reference/causal_iv_fit_2sls.md)
  refuses designs that do not identify the effect and drops redundant
  covariates and instruments with a warning; previously a pseudo-inverse
  returned values with no meaning.
  [`causal_iv_posterior()`](https://hugomachadorodrigues.github.io/edaphos/reference/causal_iv_posterior.md)
  counts the replicates it drops and records them in its metadata.

### Removed before first release

- `foundation_tile_source_modis()` and `foundation_tile_source_era5()`
  are removed. Both were exported stubs that could only throw an error:
  MODIS and ERA5 need an account and a client package, and edaphos never
  wrapped either. The guidance their error messages carried — which
  client to use, the MOD13Q1 scale factor and fill value, the reversed
  CDS bounding-box order, and the 9 km resolution of ERA5-Land — now
  lives in the “MODIS and ERA5” section of
  [`?foundation_tile_align`](https://hugomachadorodrigues.github.io/edaphos/reference/foundation_tile_align.md),
  the function a pre-processed raster is passed to. `ecmwfr` is no
  longer a suggested dependency.

### Pillar 2 reworked around the equation’s closed-form solution

The depth-profile ODE `dy/dz = -lambda0 * exp(-mu*z) * (y - y_inf)` is
separable and has an analytic solution. Using it instead of a numerical
integrator exposed a mislabelling and a mis-parameterisation that had
propagated into the shipped results, the active-learning gate and the
manuscript.

- **`y_inf` is not the deep asymptote and is no longer reported as
  one.** Since the rate decays with depth, the profile traverses only
  `1 - exp(-kappa)` of the `y0 -> y_inf` gap, with `kappa = lambda0/mu`,
  and settles at `y(Inf) = y_inf + (y0 - y_inf) exp(-kappa)`. Across the
  1,105 shipped WoSIS profiles the median `kappa` is 1.6, so the median
  profile closes 80% of its gap and stops; on shallow profiles the two
  quantities routinely differ in sign.
  [`print()`](https://rdrr.io/r/base/print.html) now labels `y_inf` as
  an ODE coordinate and reports `y(Inf)` and `kappa` alongside it.
- **The model is estimated in the identified, positive coordinates**
  `(y0, A, kappa, mu)` with `A = y(Inf)`, all exponentiated; `lambda0`
  and `y_inf` are recovered unchanged for the public interface.
  Refitting 207 multi-horizon WoSIS profiles under both
  parameterisations: the old one returned a physically inadmissible fit
  for 116 of them (56%) — 113 with `mu < 0`, a decay rate growing
  exponentially with depth, and two with negative surface carbon —
  against none under the new one. Genuinely ascending profiles (argillic
  clay) are still fitted as such.
- **The posterior now identifies what matters.** On the shipped pedon
  the 95% interval for the attainable deep value is \[0.95, 4.48\] g/kg,
  against \[−20.5, 3.2\] for the quantity previously reported as the
  asymptote: 6.7 times narrower and no longer reaching into impossible
  values.
  [`summary()`](https://rspatial.github.io/terra/reference/summary.html)
  gains `kappa` and `y_asym` rows, and the Bayesian priors are placed on
  the identified coordinates rather than on `y_inf`.
- **[`al_physics_gate_piml()`](https://hugomachadorodrigues.github.io/edaphos/reference/al_physics_gate_piml.md)
  no longer certifies negative carbon as plausible.** Its envelope was
  built from `y_inf`; it is now the range the solution actually spans,
  floored at zero. See the section below for the measured effect on 300
  real pedons.
- **Horizon-average observation operator.**
  [`piml_profile_fit()`](https://hugomachadorodrigues.github.io/edaphos/reference/piml_profile_fit.md)
  and
  [`piml_profile_fit_bayesian()`](https://hugomachadorodrigues.github.io/edaphos/reference/piml_profile_fit_bayesian.md)
  accept `top`/`bottom` horizon boundaries and compare each datum to the
  model’s depth-average over its horizon (8-node Gauss–Legendre on the
  closed form) rather than to a point evaluation at the mid-depth.
  Across 207 profiles this moves the fitted `y0` by a median 0.28 g/kg
  and the deep value by 0.03 – the correction is concentrated in the
  thick, strongly curved surface horizons.
- **The L2 regulariser is centred on the data-driven start.** It
  previously penalised the raw `y_inf`, so it scaled with the square of
  the property’s units and silently did part of the fitting: on the
  [`aqp::sp4`](https://ncss-tech.github.io/aqp/reference/sp4.html)
  colusa pedon it pinned `y_inf` at 61.9% clay, which the README
  reported as the argillic-horizon asymptote. The same four horizons
  with the penalty removed give 533%. The number was imposed, not
  estimated.
- **[`piml_profile_fit()`](https://hugomachadorodrigues.github.io/edaphos/reference/piml_profile_fit.md)
  reports an extrapolation diagnostic.** The new `progress` component is
  the fraction of the `y0 -> y(Inf)` journey the deepest horizon
  actually travelled; below 0.5
  [`print()`](https://rdrr.io/r/base/print.html) states that the deep
  value is an extrapolation rather than an estimate. It flags two of the
  ten [`aqp::sp4`](https://ncss-tech.github.io/aqp/reference/sp4.html)
  pedons, and neither of those two beats a straight line. Two companion
  diagnostics, `surface_ratio` and `in_scope`, were added later.
- A non-positive observed value is now an error rather than a silent
  fit, and the fitter uses several starting points instead of one.
- Evaluating the closed form is ~281x faster than integrating with
  `deSolve` and agrees with it to 4e-5 g/kg; the equivalence is pinned
  in `tests/testthat/test-piml-closed-form.R`.
- The Pillar-2 parameter table in
  `inst/extdata/capstone_campaign_results.rds` was regenerated from a
  real Laplace fit under the new parameterisation, and again after the
  pedon was replaced with a real WoSIS profile (below).

### Pillar 2 refitted to real data, and its domain declared

A panel of five specialist pedometric reviewers read this pillar. Four
of the five gave the same worst problem, and it was not the
parameterisation: the pillar was calibrated on seven numbers typed into
`data-raw/capstone_campaign_run.R` while 1,105 real multi-horizon WoSIS
Cerrado profiles sat unused in `tools/case_cerrado/`, downloaded by this
repository’s own scripts, which then kept only the shallowest horizon of
each.

- **Real data.** `data-raw/piml_wosis_multihorizon.R` keeps every
  horizon: 1,105 profiles, 5,853 horizons, median 150 cm and maximum 740
  cm, written to the local record cache as `piml_wosis_cerrado.rds` (see
  `data-raw/records.R`); it is third-party record-level data and is not
  shipped in `inst/extdata`. The capstone pedon is now WoSIS profile
  1115679 — nine horizons to 550 cm — selected by a criterion fixed
  before any fit was inspected.
- **A derivable alternative.**
  [`piml_profile_fit_mechanistic()`](https://hugomachadorodrigues.github.io/edaphos/reference/piml_profile_fit_mechanistic.md)
  implements the advection-reaction limit of the standard soil-carbon
  depth balance, `v dC/dz = I(z) - kC` with root input
  `I(z) = I0 exp(-z/z_r)`: constant rate, depth-varying target. Closed
  form, analytic layer averages, every parameter positive with a
  literature prior. It fits the shipped pedon markedly better (RMSE 0.44
  vs 2.52), but across the profiles in the model’s domain the two are
  statistically indistinguishable once both are fitted with a correct
  likelihood — see the likelihood section below, which cost this entry
  its original claim.
- **A benchmark, reported whatever it says.**
  `data-raw/piml_depth_benchmark.R` runs two pre-declared tasks over all
  1,105 profiles against six competitors, including an equal-area spline
  and a pooled depth-as-covariate random forest. On mean absolute error
  the mechanism helps – 1.82 g/kg for the ODE against 2.06 for copying
  the nearest measured horizon and 2.67 for the random forest, winning
  the paired comparison against every baseline. On RMSE every method
  lands near 14 g/kg, because ten profiles carry 99% of the squared
  error; the gap between the two statistics is itself the finding. The
  equal-area spline does not extrapolate and abstains from the second
  task, which is reported rather than papered over. The restriction to
  the model’s domain was originally computed in a way that leaked the
  held-out horizon; see the method-defects section below.
- **The domain is now declared and enforced.** `lambda0 > 0` with a
  first-order relaxation makes the solution monotone, so an argillic
  bulge, an E horizon under an A or a buried A cannot be represented.
  15.4% of the shipped profiles are not monotone even in their training
  horizons, and those that break monotonicity only at the horizon being
  predicted cannot be excluded in advance at all.
  [`piml_profile_fit()`](https://hugomachadorodrigues.github.io/edaphos/reference/piml_profile_fit.md)
  records `in_scope`, `progress` (how far the deepest horizon travelled
  toward `y(Inf)`) and `surface_ratio` (`y0` reached 775 g/kg on one
  real profile), and [`print()`](https://rdrr.io/r/base/print.html) says
  so.

### The parameters were confronted with something outside the fit

Pillar 2 claimed its parameters were identified and interpretable.
Identified it demonstrated; interpretable it asserted.
`data-raw/piml_external_anchors.R` tests two directional predictions the
mechanism makes and a curve-fitting device does not. They come out
differently, and both are reported.

- **Hassink (1997) saturation: passes, weakly.** If `y(Inf)` is a
  mineral-associated floor it must rise with clay + silt. Across 812
  monotone profiles with a texture estimate within 5 km it does — slope
  +0.0067 per percentage point, p = 0.03, Spearman rho = 0.10 — and the
  attained value of the attenuating-rate form gives the same sign more
  strongly (p = 0.002). Texture explains 0.5% of the variance, though,
  and it is a SoilGrids prediction from a product trained partly on the
  same WoSIS archive. Reported as consistent with the mechanism and much
  weaker than a confirmation.
- **Jobbagy & Jackson (2000) beta: fails, and is withdrawn as an
  anchor.** The implied beta is plausible in level (median 0.971, 5-95%
  0.957-0.980) but moves with nothing outside the fit: tree cover R^2 =
  0.00003, clay R^2 \< 0.0001, precipitation R^2 = 0.0005. The one
  external variable it tracks is how deep the profile happened to be dug
  (R^2 = 0.024), a property of the survey. Meanwhile 63% of its variance
  is explained by our own fitted surface concentration. A statistic
  two-thirds determined by a parameter of the model it is meant to
  validate is not external evidence.

The constant-density assumption behind the beta calculation was measured
rather than asserted: on the eight profiles carrying bulk density,
computing the cumulative from mass rather than concentration moves the
median beta by less than 0.0001.

### Three method defects that invalidated published numbers

A full verification sweep of the specialist panel’s 266 findings –
deduplicated to 190 unique defects and each re-checked against the
current tree – surfaced three defects of method, not of implementation.
Each one had produced a number that appears in the manuscript.

**The benchmark’s skill column was scored against an oracle.**
`edaphos_r2(truth, pred)` divides by the variance of the test values
about *their own* mean, which is computed from the very rows being
scored. The manuscript’s Table 4 described that column as “measured
against each fold’s training mean”, and its introduction states in as
many words that scoring against the mean of the rows being scored is an
oracle rather than a baseline. The roxygen of
[`edaphos_r2()`](https://hugomachadorodrigues.github.io/edaphos/reference/edaphos_r2.md)
carried the same warning. The benchmark called it anyway. New
`edaphos_nse(observed, predicted, null_prediction)` takes the null as a
**required** argument and errors without it. Against the achievable null
two methods score below zero, not three.

**Spatially blocked folds had no buffer.** The training set was the
exact complement of the test block, with a measured minimum
training-to-test distance of 15.2 km on the 1,095 benchmark profiles –
well inside the range at which the fitted depth-function parameters are
still correlated. (That range was given as 55-68 km from two identified
parameters; re-running the variograms under the lognormal likelihood
leaves ONE identified parameter, at 69 km.) New
`spatial_block_folds(coords, k, buffer_km, seed)` discards training rows
within the buffer, reports how many, and returns both the realised
minimum distance and the one the unbuffered split would have allowed. At
68 km it costs 88 training rows across the five folds, 2.0% of the
fold-wise training rows.

CORRECTED IN A LATER RELEASE. This entry originally read “Only one
method moved: P10 GAT went from RMSE 0.617 to 0.679 … fifth place to
last”, and gave the distance as 12.3 km. Both were wrong. 12.3 km
belongs to the denser 3,077-profile causal extract, not to the
benchmark. And the buffer comparison was made by hand, was never
scripted, and does not reproduce – it also predated the correction of
the Pillar-10 graph to great-circle distance, so it compared two
different models. `data-raw/buffer_effect.R` now measures it: the buffer
changes fold-mean RMSE by between −0.002 and +0.007 — it costs four of
the five methods a little, the graph network the most, and leaves P6
marginally better — and **the ranking is identical with and without
it**. The buffer is kept because it is the right protocol, not because
it changes the answer.

**The depth benchmark’s validity-domain stratifier read the held-out
horizon.** It judged a profile monotone from its *complete* record,
including the deepest horizon that the extrapolation task holds out – so
it excluded precisely the profiles whose held-out horizon jumps.
Computed from training horizons only, as it must be, the subset grows
from 875 to 935 profiles and the ODE’s RMSE goes from 1.51 to 14.74. The
manuscript’s claim that declaring the validity domain moved the RMSE
from 14.04 to 1.51 was an artefact of the leak; the largest jump in the
held-out horizon is 17 g/kg among the profiles the leaking criterion
admitted and 427 g/kg among those the honest one admits.

What replaced it is a better result. Ten profiles out of 935 – 1.1% –
carry 99% of the squared error, and removing them takes the RMSE to
1.54. The median absolute error is 0.76 g/kg. The extreme case is a
buried organic horizon, 430 g/kg at 125 cm with 3.0 g/kg immediately
above it, and nothing available at fit time predicts it: the correlation
between the size of the jump and the number of training horizons, the
prediction depth, or the model’s own extrapolation diagnostic is below
0.03 in absolute value. A depth function fitted to the horizons above
cannot know a buried horizon is coming, and no scope statement made from
the same information can either.

### The likelihood was wrong for a soil concentration

[`piml_profile_fit()`](https://hugomachadorodrigues.github.io/edaphos/reference/piml_profile_fit.md),
[`piml_profile_fit_bayesian()`](https://hugomachadorodrigues.github.io/edaphos/reference/piml_profile_fit_bayesian.md)
and
[`piml_profile_fit_mechanistic()`](https://hugomachadorodrigues.github.io/edaphos/reference/piml_profile_fit_mechanistic.md)
gain a `family` argument, and the default is now `"lognormal"` rather
than Gaussian on g/kg.

A Gaussian likelihood on a concentration makes three errors. It places
predictive mass below zero; it assumes additive error where laboratory
error is multiplicative; and — the one that costs accuracy — it weights
every horizon by the same *absolute* discrepancy, so a profile running
from 29 g/kg at the surface to 2.3 g/kg at 5 m is fitted almost entirely
by its topsoil while the deep horizons that carry the asymptote
contribute almost nothing.

- Both alternatives are parameterised so that the model’s prediction is
  the **mean** of the observation, and `sigma` is a coefficient of
  variation. Mean- preserving matters because the prediction is a
  horizon average, a mass- preserving quantity; a median-preserving
  lognormal would bias every layer down by `exp(sigma^2/2)`.
- On the shipped pedon the Gaussian fit misses the deepest horizon by
  90% of its value; the lognormal caps its worst relative residual at
  23%.
- On leave-the-deepest-horizon-out prediction across all 1,105 WoSIS
  profiles the lognormal wins on 720 of them (paired Wilcoxon p =
  2e-30), improving mean absolute error from 2.20 to 2.00 g/kg, and wins
  on RMSE too — even though RMSE is the criterion the Gaussian optimises
  by construction, because over-weighting the topsoil is what makes a
  profile extrapolate its deepest horizon badly. (These figures were
  first measured on a subset selected by the leaking stratifier
  described below and have been remeasured without it.)
- [`predict()`](https://rspatial.github.io/terra/reference/predict.html)
  draws observation noise from the family the model was fitted with.
  Adding Gaussian noise to a positive fit would reintroduce the defect
  the argument exists to remove.

**This changed a published conclusion.** Under the Gaussian, the derived
advection-reaction model appeared to beat the attenuating-rate ODE
decisively on held-out prediction (p = 2e-6). Fitting both with a
correctly specified likelihood removes the difference: MAE 1.76 against
1.82 g/kg, winning on 486 of 935 profiles against 449, p = 0.25. The
Gaussian had been penalising the attenuating-rate form more, because
over-weighting the topsoil hurts the model whose flexibility lies in the
deep tail. The derived model is now recommended on the grounds that it
can be derived, not on grounds of accuracy, where the honest answer is a
tie.

Two related corrections to the native calibration table. Its predictive
interval excluded observation noise while being scored against measured
values, which a mean-function interval structurally cannot cover:
restoring it takes the Pillar-2 PICP from 0.44 to 0.67, and the
lognormal takes it to 0.78 while eliminating negative predictive draws
entirely.

### Inference and unit-consistency fixes

- **`sigma` is sampled, not plugged in.** It was estimated once from the
  MAP residuals and held fixed through the whole MCMC — empirical Bayes
  that guarantees under-wide intervals. It now carries a half-t(3)
  prior; the predictive interval on the shipped pedon widens from 3.6 to
  7.1 g/kg.

- **MCMC convergence is now reported.** The sampler ran one chain and
  reported only an acceptance rate, so R-hat could not be computed even
  in principle. It now runs `n_chains` from dispersed starts and reports
  rank-normalised split-R-hat and bulk ESS (Vehtari et al. 2021), and
  [`print()`](https://rdrr.io/r/base/print.html) says NOT CONVERGED when
  they fail. That immediately caught the old defaults: 5000/2000 gives
  max R-hat 1.015 and min ESS 361, against 1.004 and 1113 at 20000
  iterations. The default is now the converging one.

- **The default prior is empirical Bayes and says so.** Three of its
  hyperparameters are functions of the response.
  [`piml_prior_literature()`](https://hugomachadorodrigues.github.io/edaphos/reference/piml_prior_literature.md)
  provides a non-circular alternative built from published values, so
  the dependence can be measured rather than assumed harmless: on the
  shipped pedon it moves the attainable deep value from 2.22 \[0.95,
  4.48\] to 2.45 \[1.18, 4.56\], so the circularity is not load-bearing
  here — but that is now a measurement rather than an assumption.

  EXTENDED IN A LATER RELEASE. That was one parameter of seven under one
  alternative prior, and reading “the circularity is not load-bearing”
  off it was too generous. `data-raw/piml_prior_sensitivity.R` now runs
  all seven under three priors, by MCMC on every arm and at a budget
  where all three converge. One parameter, mu, moves by more than half a
  posterior standard deviation (0.67); the rest move between 0.10 and
  0.34. So the conclusion survives, narrowly, and it is concentrated on
  the depth-attenuation rate – the same parameter whose variogram fails
  to identify a range.

- **[`al_physics_gate_piml()`](https://hugomachadorodrigues.github.io/edaphos/reference/al_physics_gate_piml.md)
  no longer certifies negative carbon.** Rebuilding its envelope from
  the attained value closed one route to a negative floor; the
  `(safety_factor - 1) * span` widening was the other. On 300 real WoSIS
  pedons the documented default gave a negative floor on 247 and
  accepted an SOC of -5 g/kg on 73. It now floors at zero for the
  parametric branch, which is by construction a fit to a positive
  property.

- **Pillar 3’s mass-balance loss divided by a z-scored mean.** That mean
  is zero to machine precision, so the `1e-6` guard turned the outflow
  term into a 1e6 amplification: the physics residual arrived 2.6e7
  times heavier than the data term, its sign flipped with the seed, and
  it destroyed the fit it was meant to regularise (fit loss 1.007 at
  `physics_lambda = 1` against 0.085 at 0).
  [`temporal_convlstm_fit()`](https://hugomachadorodrigues.github.io/edaphos/reference/temporal_convlstm_fit.md)
  now takes `physics_scaling` and forms the residual in the raw units
  the rate constants are written in. The same run now gives 0.072
  against 0.085: the physics term helps for the first time. Without the
  scaling constants it errors rather than evaluating on the wrong scale.

### Corrections to withdrawn pre-release notes

The withdrawn version-numbered notes contained claims that were never
verified. They are corrected here rather than merely deleted:

- **“R CMD check: 0 errors / 0 notes”** was never checked against a log;
  a real `R CMD check --as-cran` on the v3.10.0 tree produced 2 ERRORs,
  1 WARNING and 6 NOTEs. All are fixed, and the current status is
  generated into `cran-comments.md`.
- **Test counts** (“1 345 tests pass”, “1 308”, …) were quoted without
  their environment and did not always reconcile between sections.
  Current figures are measured into `STATUS.md` with platform and
  dependency context.
- **Pillar 1 × Pillar 4 (instrumental variables).** Earlier notes and
  the README reported Sargan p = 0.343 / 0.283 / 0.424 and concluded
  that foundation-model embeddings are valid instruments. That run used
  placeholder normalisation (`means = 0`, `sds = 1`) over synthetic
  (noise) covariates. Re-run with a real MoCo-v2 encoder on real WoSIS
  Cerrado profiles, the embedding-PC instruments are strong (stage-1 F
  ≈ 1955) but **fail** the Sargan over-identification test (p ≈
  3×10⁻¹³): a learned representation does not manufacture a valid
  instrument. The README and the `pillar1-pillar4-iv` vignette now
  report this negative result, and
  `tests/testthat/test-causal-real-bundle.R` binds the figures to the
  shipped bundle so they cannot drift again.
- **Multi-backend LLM benchmark** (Gemma 4 / GPT-4o-mini / Claude). The
  shipped bundle carried `mode = "simulated"` — a deterministic noise
  model, not measurements, with no API called. The vendor-attributed
  table was withdrawn. The causal-discovery “LLM-augmented” DAG, once
  six hand-typed edges, is now a real Gemma-4 extraction over the
  shipped Cerrado abstracts.

Nothing here changes what the code does; it changes what the project
claims about what the code showed.
