#!/usr/bin/env Rscript
# ---------------------------------------------------------------------------
# data-raw/paper_record_aggregates.R
#
# The aggregates the manuscript states that the 2026-08-28 strip left without
# a shipped source.
#
# The strip kept each bundle's scored tables and removed its records. Some of
# the manuscript's numbers had been computed at render time from those
# records -- a coverage rate over 150 fits, the depth range of 24 held-out
# horizons, a DAG falsification test over 3,077 profiles -- so after the strip
# the manuscript no longer rendered. This script computes exactly those
# numbers, from the pre-strip records in the local cache, and ships them as
# aggregates. Nothing in the output identifies a profile or carries a
# measured value of one.
#
# Each block first checks that the cached records reproduce the aggregate the
# shipped bundle already holds. That check is what makes the new numbers
# trustworthy: they come from the same records as the published ones, not
# from a re-fetch that may have moved.
#
# Input:  data-raw/build/records/*.rds   (Rscript data-raw/restore_records.R)
# Output: inst/extdata/paper_record_aggregates.rds
# ---------------------------------------------------------------------------

suppressMessages(pkgload::load_all(".", quiet = TRUE))
source("data-raw/records.R")

shipped <- function(n) readRDS(file.path("inst", "extdata", paste0(n, ".rds")))
same <- function(a, b, what, tol = 1e-12) {
  if (!isTRUE(all.equal(a, b, tolerance = tol, check.attributes = FALSE)))
    stop("cached records do not reproduce the shipped ", what, call. = FALSE)
  message("  reproduces shipped ", what)
}

# -- 1. Pillar-2 interval coverage (piml_coverage.R) -------------------------
message("coverage")
cv <- read_records("piml_coverage")$coverage
same(cv$covered[cv$band == "100-200"] |> mean(),
     with(shipped("piml_coverage")$by_depth, picp[band == "100-200"]),
     "piml_coverage$by_depth")
ok <- cv$converged
coverage <- data.frame(
  subset    = c("all fits", "converged fits only"),
  n         = c(nrow(cv), sum(ok)),
  picp      = c(mean(cv$covered), mean(cv$covered[ok])),
  mpiw      = c(mean(cv$width), mean(cv$width[ok])),
  int_score = c(stats::median(cv$int_score), stats::median(cv$int_score[ok])),
  stringsAsFactors = FALSE)

# -- 2. Stock on measured density (piml_stock_validation.R) ------------------
message("stock validation")
sv <- read_records("piml_stock_validation")$stock
SVs <- shipped("piml_stock_validation")
same(mean(abs(sv$stock_ode - sv$stock_obs)),
     SVs$table$MAE[SVs$table$method == "ode"], "piml_stock_validation$table")
stock_validation <- list(
  n            = nrow(sv),
  depth_range  = range(sv$depth),
  stock_obs_range = range(sv$stock_obs))

# -- 3. Bulk-density pedotransfer function (piml_ptf_bulk_density.R) ---------
# The bundle was deleted whole because it carried its calibration set three
# times over. Its cross-validated summary table is a statement about four
# models, not about any horizon, and is what Table 9 prints.
message("pedotransfer function")
pt <- read_records("piml_ptf_bulk_density")
same(pt$aggregate$skill_vs_constant[1],
     shipped("piml_stock_at_scale")$ptf$skill_vs_constant,
     "piml_stock_at_scale$ptf")
ptf_cv <- pt$aggregate
rownames(ptf_cv) <- NULL

# -- 4. The PTF applied off its basin (piml_stock_at_scale.R) ---------------
message("pedotransfer function in application")
pr <- read_records("piml_stock_at_scale")$price
ptf_in_application <- list(
  n                  = nrow(pr),
  rel_rmse           = sqrt(mean((pr$bd_ptf - pr$bd)^2)) / mean(pr$bd),
  bd_range           = range(pr$bd),
  bd_ptf_min         = min(pr$bd_ptf),
  stock_mae_measured = mean(abs(pr$stock_ode - pr$stock_obs)),
  stock_mae_ptf      = mean(abs(pr$stock_ode_ptf - pr$stock_obs_ptf)))

# -- 5. Distance to the nearest training profile (interval_width_...R) ------
message("extrapolation distance")
pp <- read_records("interval_width_vs_extrapolation")$per_profile
same(stats::cor(pp$w_p7, pp$d_km, method = "spearman"),
     with(shipped("interval_width_vs_extrapolation")$summary, width_rho[method == "P7"]),
     "interval_width_vs_extrapolation$summary")
extrapolation_distance <- list(
  n = nrow(pp), min_km = min(pp$d_km), max_km = max(pp$d_km),
  median_km = stats::median(pp$d_km))

# -- 6. Is the pedogenetic DAG compatible with the data? ---------------------
# causal_dag_test() on the causal extract. The manuscript ran this at render
# time on $profiles, which the strip removed; it now runs here.
message("DAG falsification test (thin-plate residualisation, ~1 min)")
dd <- read_records("causal_cerrado_real_v2")$profiles
same(nrow(dd), shipped("causal_cerrado_real_v2")$n_profiles,
     "causal_cerrado_real_v2$n_profiles")
dd$soc_topsoil_gkg <- dd$soc; dd$wc_bio_01 <- dd$mat; dd$wc_bio_12 <- dd$map
dd$wc_landcover_trees <- dd$trees; dd$soilgrids_clay <- dd$clay
dd$soilgrids_sand <- dd$sand; dd$soilgrids_bdod <- dd$bdod
dag <- causal_cerrado_real_dag()
DT <- causal_dag_test(dag, dd, coords = c("lon", "lat"))
dag_test <- list(
  n_nodes            = length(names(dagitty::coordinates(dag)$x)),
  nodes_tested       = DT$nodes_tested,
  nodes_without_data = DT$nodes_without_data,
  n                  = DT$n,
  n_tests            = DT$n_tests,
  n_rejected         = DT$n_rejected,
  n_rejected_spatial = DT$n_rejected_spatial,
  n_rejected_holm    = DT$n_rejected_holm,
  n_rejected_spatial_holm = DT$n_rejected_spatial_holm,
  max_abs_r          = DT$max_abs_r,
  max_abs_r_test     = rownames(DT$pooled)[which.max(abs(DT$pooled$estimate))],
  # independencies whose verdict at 5% differs between the two tests
  n_verdict_changes  = sum((DT$pooled$p.value < 0.05) != (DT$spatial$p.value < 0.05)),
  # Clay and sand are fractions of one composition (with silt they sum to
  # 100%), so an implied independence between them cannot hold whatever the
  # pedogenesis. Count those implications separately so the rejections that
  # say something about the graph's soil science can be read on their own.
  compositional      = local({
    # localTests() abbreviates its row names, so identify the tests from the
    # implied independencies of the same marginalised graph, which it lists
    # in the same order.
    allnodes <- names(dagitty::coordinates(dag)$x)
    sub <- dag
    dagitty::latents(sub) <- union(dagitty::latents(dag),
                                   setdiff(allnodes, DT$nodes_tested))
    ici <- dagitty::impliedConditionalIndependencies(sub)
    stopifnot(length(ici) == nrow(DT$pooled))
    vapply(ici, function(t) all(c("soilgrids_clay", "soilgrids_sand") %in%
                                  c(t$X, t$Y)), logical(1))
  }),
  pooled             = DT$pooled,
  spatial            = DT$spatial)
# Distances between training and test rows of the benchmark folds, with and
# without the buffer, from the fold object itself.
SFb <- readRDS("data-raw/build/benchmark_wosis_p4_p5_p7.rds")$spatial_folds
fold_distances <- list(
  buffer_km = SFb$buffer_km, n_buffered = sum(SFb$n_buffered),
  share_buffered = sum(SFb$n_buffered) / sum(lengths(SFb$train) + SFb$n_buffered),
  min_km_unbuffered = min(SFb$min_dist_km_unbuffered),
  min_km_buffered = min(SFb$min_dist_km))

# External anchors of the depth-function parameters (the "Do the parameters
# mean what they are called?" paragraphs), computed from the record-level
# bundle of data-raw/piml_external_anchors.R. These were typed into the text
# by hand before; every figure in those paragraphs now comes from here.
XA <- read_records("piml_external_anchors")
xp <- XA$profiles
r2 <- function(f, d) summary(stats::lm(f, d))$r.squared
pv <- function(m) summary(m)$coefficients[2, 4]
A1 <- xp[xp$monotone & xp$cov_ok & is.finite(xp$A) & xp$A > 0 & is.finite(xp$fines), ]
A2 <- xp[xp$monotone & is.finite(xp$beta), ]
A2c <- A2[A2$cov_ok, ]
fr <- range(A1$fines)
external_anchors <- list(
  hassink = list(
    n = nrow(A1), slope = unname(stats::coef(XA$hassink$model)[2]),
    p = pv(XA$hassink$model), r2 = summary(XA$hassink$model)$r.squared,
    rho = unname(XA$hassink$spearman$estimate), rho_p = XA$hassink$spearman$p.value,
    p_yasym = pv(XA$hassink$model_yasym),
    fines_range = fr,
    fold_over_range = exp(unname(stats::coef(XA$hassink$model)[2]) * diff(fr))),
  beta = list(
    n = nrow(A2), n_cov = nrow(A2c),
    quantiles = XA$beta$quantiles,
    trees_slope = unname(stats::coef(XA$beta$model_trees)[2]),
    trees_p = pv(XA$beta$model_trees),
    trees_r2 = summary(XA$beta$model_trees)$r.squared,
    clay_r2 = r2(beta ~ clay, A2c), map_r2 = r2(beta ~ map, A2c),
    zmax_r2 = r2(beta ~ z_max, A2), zmax_p = pv(stats::lm(beta ~ z_max, A2)),
    y0_r2 = r2(beta ~ log(y0), A2)))

# Bulk-density availability in the depth sample: share of horizons with a
# measured density, and profiles whose deepest horizon carries one.
.hz <- read_records("piml_wosis_cerrado")$horizons
.hz <- .hz[order(.hz$profile_id, .hz$top), ]
.deep <- .hz[!duplicated(.hz$profile_id, fromLast = TRUE), ]
bulk_density <- list(
  frac_horizons = mean(is.finite(.hz$bd_g_cm3)),
  n_deepest_with_bd = sum(is.finite(.deep$bd_g_cm3)))

# Sampling years of the same profiles: the exposure products are 2020
# (ESA WorldCover) and the outcome is a WoSIS measurement, so the gap between
# them is a property of THIS sample, not of the benchmark sample.
yr <- dd$year
sampling_years <- list(
  n = length(yr), n_missing = sum(is.na(yr)),
  median = stats::median(yr, na.rm = TRUE),
  q25 = unname(stats::quantile(yr, 0.25, na.rm = TRUE)),
  q75 = unname(stats::quantile(yr, 0.75, na.rm = TRUE)),
  n_after_1990 = sum(yr > 1990, na.rm = TRUE),
  gap_to_2020 = 2020 - stats::median(yr, na.rm = TRUE))
dag_test$n_compositional <- sum(dag_test$compositional)
dag_test$n_rejected_noncompositional <-
  sum(DT$pooled$p.value[!dag_test$compositional] < 0.05)
dag_test$n_rejected_spatial_noncompositional <-
  sum(DT$spatial$p.value[!dag_test$compositional] < 0.05)

# -- 7. Are the fitted depth-function parameters mappable? -------------------
# piml_parameter_variograms.rds was deleted on 2026-08-27 (d8c1998) because
# $params carried real profile ids and coordinates. Its $table is a statement
# about four variograms, and is what the "Can the fitted profile be mapped?"
# paragraph and Fig 4 report.
message("parameter variograms")
V <- read_records("piml_parameter_variograms")
stopifnot(nrow(V$table) == 4L)
variograms <- list(
  table       = V$table,
  n_profiles  = V$n_profiles,
  n_fitted    = nrow(V$params),
  n_pairs     = sum(V$raw[[1]]$vg$np),
  first_lag_km = V$raw[[1]]$lag1,
  cutoff_km   = V$cutoff)

out <- list(
  provenance = edaphos_provenance(
    records_manifest = utils::read.csv(file.path(records_dir(), "MANIFEST.csv"),
                                       stringsAsFactors = FALSE)[, c("bundle", "git_blob", "sha256")]),
  coverage = coverage,
  stock_validation = stock_validation,
  ptf_cv = ptf_cv,
  ptf_in_application = ptf_in_application,
  extrapolation_distance = extrapolation_distance,
  dag_test = dag_test,
  sampling_years = sampling_years,
  fold_distances = fold_distances,
  external_anchors = external_anchors,
  bulk_density = bulk_density,
  variograms = variograms,
  built_by = "data-raw/paper_record_aggregates.R")

saveRDS(out, "inst/extdata/paper_record_aggregates.rds", version = 3, compress = "xz")
message("wrote inst/extdata/paper_record_aggregates.rds")
str(out[setdiff(names(out), c("provenance", "dag_test"))], vec.len = 3)
str(dag_test[setdiff(names(dag_test), c("pooled", "spatial"))])
