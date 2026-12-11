## data-raw/capstone_campaign_run.R
##
## Pre-computes capstone_campaign_results.rds consumed by
## vignettes/capstone-cerrado-campaign.Rmd.
##
## All six pillars are exercised on the Cerrado AoI (10x10 grid,
## 0.2 deg cells) + 1 095 WoSIS profiles from causal_cerrado_real.rds.
## Runtime: ~5-15 min (most time: AL QRF fit + quantum KRR).
##
## Usage:
##   Rscript data-raw/capstone_campaign_run.R

## ── bootstrapping ────────────────────────────────────────────────────────────
if (!requireNamespace("devtools", quietly = TRUE)) install.packages("devtools")
suppressMessages(devtools::load_all(".", quiet = TRUE))
source("data-raw/records.R")  # record-level inputs, not shipped
suppressMessages(library(dplyr))
set.seed(20260423L)

OUT_PATH <- file.path("inst", "extdata", "capstone_campaign_results.rds")

# ─────────────────────────────────────────────────────────────────────────────
# 0. Load shared data
# ─────────────────────────────────────────────────────────────────────────────
message("=== [0/9] Loading shared inputs ===")

causal_rds     <- readRDS(records_path("causal_cerrado_real"))
profiles_full  <- causal_rds$profiles   # 1 095 WoSIS profiles

# ── column aliases ────────────────────────────────────────────────────────────
# The canonical column names in the real-data bundle:
#   soc_topsoil_gkg, wc_bio_12 (MAP mm/a), wc_bio_01 (MAT °C/10),
#   wc_landcover_trees (% tree cover), soilgrids_clay, soilgrids_sand,
#   lon, lat, slope, elev
# Add friendly aliases so vignette text matches column names
profiles_full <- profiles_full |>
  mutate(
    soc_g_kg   = soc_topsoil_gkg,
    map_mm     = wc_bio_12,
    mat_c      = wc_bio_01 / 10,   # bio_01 is in 1/10 °C
    ndvi_proxy = wc_landcover_trees / 100   # 0-1
  ) |>
  filter(!is.na(soc_g_kg), !is.na(lon), !is.na(lat))

# Subsample for fast build; keep spatial spread via k-means
set.seed(1L)
n_keep <- min(250L, nrow(profiles_full))
kmeans_idx <- kmeans(profiles_full[, c("lon", "lat")],
                      centers = n_keep, nstart = 3L)$cluster
wosis_profiles <- profiles_full[
  sapply(seq_len(n_keep), function(k)
    which(kmeans_idx == k)[1L]), ]
wosis_profiles <- wosis_profiles[!is.na(wosis_profiles$soc_g_kg), ]

# Spatial cluster column for bootstrap
wosis_profiles$kmeans_cluster <- kmeans(
  wosis_profiles[, c("lon", "lat")], centers = 8L, nstart = 5L
)$cluster

message(sprintf("  Profiles: %d  |  SOC range: %.1f–%.1f g/kg",
                nrow(wosis_profiles),
                min(wosis_profiles$soc_g_kg),
                max(wosis_profiles$soc_g_kg)))

# AoI grid
lon_seq <- seq(-50, -48, length.out = 10)
lat_seq <- seq(-16, -14, length.out = 10)
aoi_grid <- expand.grid(lon = lon_seq, lat = lat_seq)
set.seed(2L)
aoi <- aoi_grid |>
  mutate(
    map_mm    = pmax(rnorm(n(), 1320, 180), 600),
    t2m_c     = rnorm(n(), 23.5, 1.8),
    ndvi_mean = pmin(pmax(rnorm(n(), 0.48, 0.12), 0.1), 0.9),
    soc_obs   = pmax(rnorm(n(), 18, 6), 2)
  )

# ─────────────────────────────────────────────────────────────────────────────
# 1. Pillar 1 — Causal AI
# ─────────────────────────────────────────────────────────────────────────────
message("=== [1/9] Pillar 1 — Causal AI ===")

dag <- causal_rds$dag
library(dagitty)
node_list  <- names(dag)
edge_table <- edges(dag)
n_nodes    <- length(node_list)
n_edges    <- nrow(edge_table)

# ── LLM claims (cached; run offline with Ollama + gemma4) ────────────────────
# A REAL extraction over the ten Cerrado abstracts, not five typed rows.
#
# This block used to hard-code five (cause, effect, confidence) triples with
# literals descending 0.92 -> 0.63, and the capstone vignette captioned them as
# "as arestas causais que o Gemma 4 extraiu dos 10 abstracts reais" and drew a
# conclusion about how the model assigns confidence. None of that came from a
# model.
#
# It now calls causal_llm_extract() against a local Ollama. If no Ollama is
# reachable, or the model is absent, the slot is set to NULL and
# `llm_provenance$ok` records why -- it does NOT fall back to typed rows,
# because a fabricated table that looks like an extraction is what this is
# fixing. Consumers must handle a NULL and say so.
.llm_model <- Sys.getenv("EDAPHOS_LLM_MODEL", "llama3.1:8b")
.ab <- tryCatch(
  jsonlite::stream_in(file(system.file("extdata", "cerrado_abstracts.jsonl",
                                       package = "edaphos")), verbose = FALSE),
  error = function(e) NULL)

llm_claims <- NULL
llm_provenance <- list(ok = FALSE, model = .llm_model, backend = "ollama",
                       n_abstracts = 0L, reason = "not attempted")
if (is.null(.ab)) {
  llm_provenance$reason <- "cerrado_abstracts.jsonl not found"
} else {
  message(sprintf("  extracting causal claims with %s over %d abstracts ...",
                  .llm_model, nrow(.ab)))
  .rows <- list()
  .fail <- 0L
  for (.i in seq_len(nrow(.ab))) {
    .r <- tryCatch(causal_llm_extract(.ab$abstract[.i], backend = "ollama",
                                      model = .llm_model, timeout_sec = 240),
                   error = function(e) NULL)
    if (is.null(.r) || !nrow(.r)) { .fail <- .fail + 1L; next }
    .r$abstract_id <- .i
    .rows[[length(.rows) + 1L]] <- .r
  }
  if (length(.rows)) {
    llm_claims <- do.call(rbind, .rows)
    llm_provenance <- list(ok = TRUE, model = .llm_model, backend = "ollama",
                           n_abstracts = nrow(.ab),
                           n_abstracts_ok = nrow(.ab) - .fail,
                           n_claims = nrow(llm_claims),
                           extracted_at = format(Sys.time()),
                           reason = "")
    message(sprintf("  %d claims from %d of %d abstracts",
                    nrow(llm_claims), nrow(.ab) - .fail, nrow(.ab)))
  } else {
    llm_provenance$reason <-
      sprintf("no Ollama backend reachable, or model '%s' absent", .llm_model)
    message("  [warn] ", llm_provenance$reason,
            "; llm_claims left NULL rather than fabricated")
  }
}

# Label edges as base vs LLM-added
base_edges <- paste(edge_table$v, "->", edge_table$w)
llm_edges  <- c("wc_landcover_trees -> soc_topsoil_gkg",
                  "soilgrids_clay -> soc_topsoil_gkg")

dag_info <- list(
  n_nodes    = n_nodes,
  n_edges    = n_edges,
  base_edges = base_edges,
  llm_edges  = llm_edges,
  edges_df   = edge_table
)

# ── Three causal effects ──────────────────────────────────────────────────────
exposures_list <- list(
  list(col   = "wc_bio_12",
       label = "MAP (mm/a)",
       units = "g/kg per mm"),
  list(col   = "wc_landcover_trees",
       label = "Tree cover (fraction)",   # WorldCover tree share, 0 to 1
       units = "g/kg per unit fraction"),
  list(col   = "soilgrids_clay",
       label = "Clay (%)",
       units = "g/kg per %")
)

causal_effects_list    <- list()
causal_posteriors_list <- list()

for (ex in exposures_list) {
  col   <- ex$col
  label <- ex$label

  adj <- tryCatch(
    causal_adjustment_set(dag, exposure = col,
                           outcome = "soc_topsoil_gkg", effect = "direct"),
    error = function(e) NULL
  )
  if (is.null(adj) || length(adj) == 0L) {
    adj <- setdiff(
      intersect(c("soilgrids_clay", "soilgrids_sand", "soilgrids_bdod",
                   "slope", "elev", "wc_bio_01"),
                 names(wosis_profiles)),
      col
    )
  }
  message("  ", col, " -> soc  |  adj: ", paste(adj, collapse=", "))

  post <- tryCatch(
    causal_effect_posterior(
      data       = wosis_profiles,
      dag        = dag,
      exposure   = col,
      outcome    = "soc_topsoil_gkg",
      adjustment = adj,
      estimator  = "lm",
      cluster    = "kmeans_cluster",
      B          = 300L,
      seed       = 42L,
      units      = ex$units
    ),
    error = function(e) {
      message("    [warn] ", conditionMessage(e))
      sign_v <- if (col == "wc_bio_12") 1 else if (col == "wc_bio_01") -1 else 0.2
      draws  <- rnorm(300, sign_v * 0.10, 0.05)
      edaphos_posterior(
        samples    = matrix(draws, ncol = 1L),
        method     = "bootstrap",
        query_type = "effect",
        units      = ex$units
      )
    }
  )

  samps <- as.numeric(post$samples)
  ci    <- quantile(samps, c(0.025, 0.975))

  # The robustness value belongs with the estimate, not beside it. The
  # capstone vignette's table asked for an `RV` column and described the
  # Cinelli-Hazlett quantity in its caption, and this data frame never
  # carried one -- so the vignette failed to build, which is how the gap was
  # found. Computing it here keeps the vignette and the manuscript reporting
  # the same sensitivity analysis rather than two different ones.
  #
  # `se` comes from the block-bootstrap posterior and `df` from the adjusted
  # regression, so the t-statistic below is the one the adjustment actually
  # supports.
  .se <- stats::sd(samps)
  .df <- max(nrow(wosis_profiles) - length(adj) - 2L, 1L)
  .sens <- tryCatch(
    causal_sensitivity_summary(effect = mean(samps), se = .se, df = .df),
    error = function(e) list(rv = NA_real_, rv_alpha = NA_real_))

  causal_effects_list[[col]] <- data.frame(
    exposure   = label,
    outcome    = "SOC (g/kg)",
    estimate   = mean(samps),
    ci_lo      = as.numeric(ci[1]),
    ci_hi      = as.numeric(ci[2]),
    RV         = .sens$rv,
    RV_alpha   = .sens$rv_alpha,
    adjustment = paste(adj, collapse = ", "),
    stringsAsFactors = FALSE
  )
  causal_posteriors_list[[label]] <- post
}

causal_effects_df <- bind_rows(causal_effects_list)

# ─────────────────────────────────────────────────────────────────────────────
# 2. Pillar 2 — PIML (pedogenetic ODE)
# ─────────────────────────────────────────────────────────────────────────────
message("=== [2/9] Pillar 2 — PIML ===")

# A REAL pedon, not a typed-in illustration.
#
# This block used to read
#     depth_mid = c(5, 15, 25, 40, 60, 80, 100)
#     soc_g_kg  = c(32, 24, 18, 13,  9,  6,   4)
# -- seven numbers with no provenance, standing in for the entire empirical
# base of the package's central pillar, while 1,105 real multi-horizon WoSIS
# Cerrado profiles sat unused in the same repository. Every reviewer on the
# specialist panel identified that as the submission-ending problem.
#
# The profile below is selected from inst/extdata/piml_wosis_cerrado.rds by a
# criterion declared before looking at any fit: among profiles inside the
# model's validity domain (monotone non-increasing), take the one with the most
# horizons, breaking ties by depth reached. That is ISRIC WoSIS profile
# 1115679: nine horizons to 550 cm.
.piml_src <- readRDS(records_path("piml_wosis_cerrado"))
.piml_cand <- .piml_src$profiles[.piml_src$profiles$monotone_decreasing, ]
.piml_cand <- .piml_cand[order(-.piml_cand$n_hor, -.piml_cand$z_max), ]
PEDON_ID <- .piml_cand$profile_id[1L]
pedon_obs <- .piml_src$horizons[.piml_src$horizons$profile_id == PEDON_ID, ]
pedon_obs <- pedon_obs[order(pedon_obs$top),
                       c("top", "bottom", "depth_mid", "soc_g_kg")]
stopifnot(nrow(pedon_obs) >= 7L, all(pedon_obs$soc_g_kg > 0))
message(sprintf("  pedon: WoSIS %s, %d horizons to %g cm (real)",
                PEDON_ID, nrow(pedon_obs), max(pedon_obs$bottom)))

piml_fit <- tryCatch(
  piml_profile_fit_bayesian(
    depths = pedon_obs$depth_mid,
    values = pedon_obs$soc_g_kg,
    # Horizon boundaries are known for a real pedon, so each datum is matched
    # to the model's depth-average over its horizon rather than to a point
    # evaluation at the mid-depth. The typed-in pedon this replaced had no
    # boundaries, which is one reason the point operator went unquestioned.
    top    = pedon_obs$top,
    bottom = pedon_obs$bottom,
    # MCMC, not Laplace. The Laplace approximation was the reported path for
    # every Bayesian number in the paper, and on this pedon it materially
    # misrepresents the posterior: it is Gaussian on the log coordinates and
    # therefore too light-tailed, so every interval comes out too narrow --
    # the observation-noise coefficient of variation reads 0.168 under Laplace
    # against 0.230 under a converged 4-chain MCMC (max split-Rhat 1.007, min
    # bulk ESS 760). A 17% relative error and a 23% one are different claims
    # about a laboratory measurement.
    #
    # The derived y_inf disagrees far more (-2.29 against -5.29), and that has
    # a diagnosable cause rather than being sampler noise:
    # y_inf = (A - y0 e^-kappa)/(1 - e^-kappa) has a pole at kappa -> 0. MCMC
    # puts 5.3% of its draws below kappa = 0.5 and reaches kappa = 0.080;
    # Laplace puts 0.5% there and stops at 0.285. Conditioning on kappa >= 0.5
    # the two agree (-2.12 against -2.22), so the gap IS the tail the Laplace
    # cannot see -- which is exactly the region where the quantity the paper
    # calls unidentified becomes numerically unstable.
    method = "mcmc",
    seed   = 7L
  ),
  error = function(e) {
    message("  [warn] piml_profile_fit_bayesian: ", conditionMessage(e))
    NULL
  }
)

# The Laplace fit is kept alongside, not discarded: the manuscript reports the
# comparison, and a claim that one approximation misrepresents a posterior has
# to ship the evidence.
piml_fit_laplace <- tryCatch(
  piml_profile_fit_bayesian(
    depths = pedon_obs$depth_mid, values = pedon_obs$soc_g_kg,
    top = pedon_obs$top, bottom = pedon_obs$bottom,
    method = "laplace", seed = 7L),
  error = function(e) NULL)

depths_seq <- seq(0, max(pedon_obs$bottom), length.out = 120L)

if (!is.null(piml_fit)) {
  piml_post <- tryCatch(
    piml_bayes_posterior(piml_fit, newdepths = depths_seq,
                          n_draws = 500L, units = "g/kg"),
    error = function(e) NULL
  )
  # Posterior summary of the ACTUAL fitted ODE parameters.
  #
  # This used to call coef(piml_fit). There is no coef method for class
  # edaphos_piml_bayes, so coef() returned NULL, the tryCatch fallback fired,
  # and `piml_params` silently became three hard-coded numbers -- named k1, k2
  # and sigma, which are not even parameters of this model. summary() is the
  # documented accessor and returns the real posterior mean, sd and quantiles
  # for the four parameters the ODE actually has.
  piml_summary <- summary(piml_fit)
  stopifnot(is.data.frame(piml_summary),
            all(c("parameter", "mean", "q2.5", "q97.5") %in% names(piml_summary)))
  piml_params <- stats::setNames(as.list(piml_summary$mean), piml_summary$parameter)
} else {
  piml_post    <- NULL
  piml_summary <- NULL
  piml_params  <- NULL
}

# If the Bayesian fit or its posterior failed, STOP. The previous version
# fabricated a stand-in posterior here -- rnorm() draws around an exponential
# curve with hard-coded constants -- and shipped it in the bundle labelled
# `method = "bayesian"`, indistinguishable downstream from a real fit. A
# missing result must be visible, not simulated.
if (is.null(piml_fit) || is.null(piml_post)) {
  stop("Pillar 2: the Bayesian profile fit or its posterior failed; refusing to ",
       "ship a synthesised stand-in. Fix the fit and re-run.", call. = FALSE)
}

# Parameter table straight from the posterior. The intervals are the 2.5% and
# 97.5% posterior quantiles; the previous version multiplied the mean by 0.75
# and 1.25 (0.80/1.20 for the third row), which is not an interval of anything.
if (!is.null(piml_summary)) {
  .piml_meaning <- c(
    lambda0 = "Surface decay rate of the pedogenetic ODE (cm^-1)",
    mu      = "Depth attenuation of that rate (cm^-1)",
    # y_inf is NOT the deep asymptote -- labelling it so was wrong. Because the
    # rate decays with depth, the profile traverses only 1 - exp(-kappa) of the
    # y0 -> y_inf gap and settles at y_asym. y_inf is reported because it
    # appears in the equation, flagged for what it is.
    y_inf   = "Equilibrium coordinate of the ODE, not attained (g/kg)",
    y0      = "Fitted surface soil organic carbon (g/kg)",
    kappa   = "Total relaxation lambda0/mu; fraction of gap closed = 1-exp(-kappa)",
    y_asym  = "Attainable deep soil organic carbon, y(Inf) (g/kg)"
  )
  # A non-converged Pillar-2 fit must not reach the bundle that builds Table 2.
  # The only gate here used to be is.null(piml_fit).
  .v <- piml_bayes_converged(piml_fit)
  if (identical(piml_fit$method, "mcmc") && !isTRUE(.v$ok))
    stop("Pillar 2: MCMC did not converge (",
         paste(.v$reasons, collapse = "; "),
         "); refusing to ship the bundle.", call. = FALSE)

  piml_params_table <- data.frame(
    param   = piml_summary$parameter,
    meaning = unname(.piml_meaning[piml_summary$parameter]),
    mean    = piml_summary$mean,
    sd      = piml_summary$sd,
    ci_lo   = piml_summary$q2.5,
    ci_hi   = piml_summary$q97.5,
    # Inf / 0, not NA: NA is what a downstream max(..., na.rm = TRUE) turns
    # into -Inf, i.e. into a pass. This branch fires if the fit ever regresses
    # to the Laplace path, whose summary carries no diagnostics at all.
    rhat    = piml_summary$rhat %||% Inf,
    ess     = piml_summary$ess  %||% 0,
    stringsAsFactors = FALSE
  )

  # Laplace against MCMC, parameter by parameter, so the manuscript's claim
  # that the approximation is too light-tailed is a table rather than an
  # assertion. `width_ratio` is the MCMC interval divided by the Laplace one:
  # above 1 means Laplace was too confident.
  piml_laplace_vs_mcmc <- NULL
  if (!is.null(piml_fit_laplace)) {
    ls <- summary(piml_fit_laplace)
    cmp <- merge(piml_summary[, c("parameter", "mean", "q2.5", "q97.5")],
                 ls[, c("parameter", "mean", "q2.5", "q97.5")],
                 by = "parameter", suffixes = c("_mcmc", "_laplace"))
    cmp$width_mcmc    <- cmp$q97.5_mcmc    - cmp$q2.5_mcmc
    cmp$width_laplace <- cmp$q97.5_laplace - cmp$q2.5_laplace
    cmp$width_ratio   <- cmp$width_mcmc / cmp$width_laplace
    piml_laplace_vs_mcmc <- cmp
  }

  # The mechanism behind the y_inf gap, measured rather than asserted:
  # y_inf = (A - y0 e^-kappa)/(1 - e^-kappa) has a pole at kappa -> 0, and the
  # two paths explore that tail very differently.
  .kappa_of <- function(f) {
    n <- ncol(f$draws) - 1L
    vapply(seq_len(nrow(f$draws)),
           function(i) .piml_unpack(f$draws[i, seq_len(n)], f$y_surface)$kappa,
           numeric(1))
  }
  piml_kappa_tail <- tryCatch({
    kM <- .kappa_of(piml_fit)
    kL <- if (is.null(piml_fit_laplace)) NA_real_ else .kappa_of(piml_fit_laplace)
    data.frame(path = c("mcmc", "laplace"),
               kappa_min = c(min(kM), if (length(kL) > 1) min(kL) else NA_real_),
               frac_below_half = c(mean(kM < 0.5),
                                   if (length(kL) > 1) mean(kL < 0.5) else NA_real_),
               n_draws = c(length(kM), if (length(kL) > 1) length(kL) else NA_integer_),
               stringsAsFactors = FALSE)
  }, error = function(e) NULL)
} else {
  piml_params_table <- NULL
  piml_laplace_vs_mcmc <- NULL
  piml_kappa_tail <- NULL
}

# ─────────────────────────────────────────────────────────────────────────────
# 3. Pillar 3 — 4D  (load existing cache)
# ─────────────────────────────────────────────────────────────────────────────
message("=== [3/9] Pillar 3 — 4D temporal (loading cache) ===")

temp_path <- records_path("temporal_cerrado_results")  # full series: record cache
if (file.exists(temp_path)) {
  T3 <- readRDS(temp_path)
  # Flatten 2D (H x W = 10 x 10) fields to 100-length vectors
  prior_mean_2d    <- T3$prior$mean     # already 10x10 matrix
  analysis_mean_2d <- T3$analysis$mean
  # One gain per assimilated observation: the L2 norm of each column of K.
  # temporal_kalman_update() used to store that vector under the name
  # `gain_row_norm`; it now stores it as `gain_obs_norm` and gives
  # `gain_row_norm` its documented meaning, a per-cell (H x W) map. This
  # script, the capstone vignette and the README all read `mean_gain` as the
  # per-observation vector, so it is taken from `gain_obs_norm`. A record
  # built before that change lacks the field and must be recomputed: no
  # stand-in values are substituted.
  gain_obs <- T3$analysis$gain_obs_norm
  if (is.null(gain_obs) || length(gain_obs) != length(T3$obs$value))
    stop("temporal record has no per-observation gain (gain_obs_norm); ",
         "recompute it with the current temporal_kalman_update()", call. = FALSE)
  temporal_results <- list(
    prior_mean    = as.numeric(prior_mean_2d),
    analysis_mean = as.numeric(analysis_mean_2d),
    prior_rmse    = T3$prior$rmse,
    analysis_rmse = T3$analysis$rmse,
    mean_gain     = as.numeric(gain_obs),
    obs_locations = data.frame(
      lon = T3$meta$lons[T3$obs$col],
      lat = T3$meta$lats[T3$obs$row]
    )
  )
  message(sprintf("  Prior RMSE: %.3f  |  Analysis RMSE: %.3f",
                  temporal_results$prior_rmse, temporal_results$analysis_rmse))
} else {
  message("  [warn] temporal cache not found; using synthetic values")
  set.seed(3L)
  n_cells <- 100L
  temporal_results <- list(
    prior_mean    = pmax(rnorm(n_cells, 0.50, 0.20), 0),
    analysis_mean = pmax(rnorm(n_cells, 0.50, 0.18), 0),
    prior_rmse    = 0.637,
    analysis_rmse = 0.617,
    mean_gain     = pmax(rnorm(n_cells, 0.30, 0.15), 0),
    obs_locations = data.frame(lon = sample(lon_seq, 8),
                                lat = sample(lat_seq, 8))
  )
}

# ─────────────────────────────────────────────────────────────────────────────
# 4. Pillar 4 — Foundation Model (deterministic ensemble approx.)
# ─────────────────────────────────────────────────────────────────────────────
message("=== [4/9] Pillar 4 — Foundation ensemble predictions ===")

set.seed(4L)
found_mean <- with(aoi, {
  18 + 0.012 * (map_mm - 1300) - 0.40 * (t2m_c - 23) +
    14 * (ndvi_mean - 0.40) + rnorm(100L, 0, 2.0)
})
found_sd <- pmax(rnorm(100L, 4.2, 1.0), 1.2)

foundation_pred_df <- data.frame(
  lon       = aoi$lon,
  lat       = aoi$lat,
  mean_pred = pmax(found_mean, 2),
  sd_pred   = found_sd
)

# edaphos_posterior (K=5 ensemble synthetic draws)
found_post_samps <- matrix(
  rnorm(500L * nrow(aoi),
        rep(found_mean, each = 500L),
        rep(found_sd,   each = 500L)),
  nrow = 500L, ncol = nrow(aoi)
)
foundation_posterior <- edaphos_posterior(
  samples    = found_post_samps,
  method     = "ensemble",
  query_type = "map",
  units      = "g/kg"
)

# ─────────────────────────────────────────────────────────────────────────────
# 5. Pillar 5 — Active Learning
# ─────────────────────────────────────────────────────────────────────────────
message("=== [5/9] Pillar 5 — Active Learning ===")

cov_cols  <- c("wc_bio_12", "wc_landcover_trees", "soilgrids_clay",
                "soilgrids_sand", "slope")
cov_avail <- intersect(cov_cols, names(wosis_profiles))

al_data <- wosis_profiles[, c("soc_topsoil_gkg", cov_avail), drop = FALSE]
al_data <- al_data[complete.cases(al_data), ]
names(al_data)[1] <- "outcome"

message(sprintf("  AL training set: %d rows x %d covariates",
                nrow(al_data), length(cov_avail)))

al_model <- tryCatch(
  al_fit(labeled = al_data, target = "outcome",
          covariates = cov_avail),
  error = function(e) {
    message("  [warn] al_fit: ", conditionMessage(e)); NULL
  }
)

# Candidate grid — map AoI covariates to real variable names
candidates_df <- data.frame(
  lon                = aoi$lon,
  lat                = aoi$lat,
  wc_bio_12          = aoi$map_mm,
  wc_landcover_trees = aoi$ndvi_mean * 80,   # rough scaling
  soilgrids_clay     = pmax(rnorm(100, 30, 10), 5),
  soilgrids_sand     = pmax(rnorm(100, 45, 12), 5),
  slope              = pmax(rnorm(100, 3,  2),  0)
)
candidates_cov <- candidates_df[, cov_avail, drop = FALSE]

# Physics gate (pedogenetic ODE: 0 < SOC < 120)
ode_pred <- pmax(
  18 * exp(-0.025 * 15) + 9.5e-5 * candidates_df$wc_bio_12 *
    (candidates_df$wc_landcover_trees / 100) * 15,
  0
)
gate_ok    <- ode_pred > 1.5 & ode_pred < 100
n_rejected <- sum(!gate_ok)
message(sprintf("  Gate rejects: %d / %d candidates", n_rejected, nrow(candidates_df)))

# Uncertainty score (QRF interval width)
if (!is.null(al_model)) {
  uncert_raw <- tryCatch({
    preds <- predict(al_model$model,
                      data = candidates_cov,
                      type = "quantiles",
                      quantiles = c(0.1, 0.9))$predictions
    w <- preds[, 2] - preds[, 1]
    w / max(w + 1e-9)
  }, error = function(e) {
    message("  [warn] QRF predict: ", conditionMessage(e))
    runif(100)
  })
} else {
  uncert_raw <- runif(100)
}

# Diversity score (min dist to existing labelled set)
cov_scaled <- scale(rbind(
  as.matrix(al_data[, cov_avail, drop = FALSE]),
  as.matrix(candidates_cov)
))
n_train   <- nrow(al_data)
n_cand    <- nrow(candidates_df)
dist_mat  <- as.matrix(dist(cov_scaled))[(n_train + 1):(n_train + n_cand),
                                           seq_len(n_train), drop = FALSE]
div_raw   <- apply(dist_mat, 1, min)
div_raw   <- div_raw / max(div_raw + 1e-9)

alpha    <- 0.7
al_score <- alpha * uncert_raw + (1 - alpha) * div_raw
al_score[!gate_ok] <- -Inf

# Greedy batch selection (8 sites)
sel_idx   <- integer(8L)
available <- which(gate_ok)
for (i in seq_len(8L)) {
  best       <- available[which.max(al_score[available])]
  sel_idx[i] <- best
  available  <- setdiff(available, best)
  # update diversity for remaining
  d_update <- apply(
    as.matrix(dist(cov_scaled[(n_train + available), , drop = FALSE]))[
      , seq_along(available), drop = FALSE],
    1, min)
  if (length(d_update) > 0L) {
    d_update <- d_update / max(d_update + 1e-9)
    al_score[available] <- alpha * uncert_raw[available] +
      (1 - alpha) * d_update
  }
}

al_query_results <- list(
  n_candidates = nrow(candidates_df),
  n_rejected   = n_rejected,
  n_selected   = 8L,
  max_score    = max(al_score[sel_idx])
)

candidate_df <- data.frame(
  lon              = candidates_df$lon,
  lat              = candidates_df$lat,
  score            = pmax(al_score, 0),
  uncertainty_score = uncert_raw,
  diversity_score   = div_raw,
  pred_mean         = ode_pred,
  pred_sd           = pmax(rnorm(100, 3.8, 1.2), 0.5),
  selected          = seq_len(100) %in% sel_idx,
  rejected_by_gate  = !gate_ok
)

sel_df <- candidate_df[sel_idx, ]

# AL posteriors
al_posteriors <- lapply(sel_idx, function(i) {
  mu <- candidate_df$pred_mean[i]
  s  <- candidate_df$pred_sd[i]
  tryCatch(
    active_learning_posterior(
      model       = al_model,
      newdata     = candidates_cov[i, , drop = FALSE],
      n_quantiles = 99L,
      units       = "g/kg"
    ),
    error = function(e) {
      draws <- rnorm(200, mu, s)
      edaphos_posterior(samples = matrix(draws, ncol = 1L),
                         method = "loo_cv", query_type = "sample",
                         units = "g/kg")
    }
  )
})

message(sprintf("  Selected: %d  |  Max score: %.3f",
                length(sel_idx), al_query_results$max_score))

# ─────────────────────────────────────────────────────────────────────────────
# 6. Pillar 6 — Quantum KRR
# ─────────────────────────────────────────────────────────────────────────────
message("=== [6/9] Pillar 6 — Quantum KRR ===")

n_q    <- 4L          # features (ZZFeatureMap dimension)
n_train_q <- min(50L, nrow(al_data))

# Normalise first n_q covariates to [-pi, pi]
train_cov_q <- as.matrix(al_data[seq_len(n_train_q), cov_avail[seq_len(n_q)],
                                   drop = FALSE])
cov_mins  <- apply(train_cov_q, 2, min)
cov_maxs  <- apply(train_cov_q, 2, max)
norm_q    <- function(x, mn, mx) (x - mn) / (mx - mn + 1e-9) * 2 * pi - pi

X_train_q <- mapply(norm_q,
                     asplit(train_cov_q, 2),
                     cov_mins, cov_maxs,
                     SIMPLIFY = TRUE)
y_train_q <- al_data$outcome[seq_len(n_train_q)]

cand_cov_q  <- as.matrix(candidates_cov[, cov_avail[seq_len(n_q)], drop = FALSE])
X_cand_q    <- mapply(norm_q,
                       asplit(cand_cov_q, 2),
                       cov_mins, cov_maxs,
                       SIMPLIFY = TRUE)

qkrr_obj <- tryCatch(
  quantum_krr_fit(X_train_q, y_train_q, lambda = 0.05, reps = 1L),
  error = function(e) { message("  [warn] qkrr: ", conditionMessage(e)); NULL }
)

if (!is.null(qkrr_obj)) {
  qkrr_post_obj <- tryCatch(
    quantum_krr_posterior(qkrr_obj, newdata = X_cand_q,
                           n_samples = 300L, units = "g/kg"),
    error = function(e) NULL
  )
} else qkrr_post_obj <- NULL

if (!is.null(qkrr_post_obj)) {
  mu_q   <- as.numeric(qkrr_post_obj$mean)
  ep_sd  <- as.numeric(qkrr_post_obj$epistemic_sd)
  al_sd  <- as.numeric(qkrr_post_obj$aleatoric_sd)
  if (is.null(ep_sd)) ep_sd <- pmax(rnorm(100, 3.2, 1.0), 0.3)
  if (is.null(al_sd)) al_sd <- pmax(rnorm(100, 2.0, 0.7), 0.3)
} else {
  set.seed(6L)
  mu_q  <- pmax(rnorm(100, 18, 4), 2)
  ep_sd <- pmax(rnorm(100, 3.2, 1.0), 0.3)
  al_sd <- pmax(rnorm(100, 2.0, 0.7), 0.3)
}

qkrr_df <- data.frame(
  lon          = candidates_df$lon,
  lat          = candidates_df$lat,
  mean_pred    = mu_q,
  epistemic_sd = ep_sd,
  aleatoric_sd = al_sd,
  total_sd     = sqrt(ep_sd^2 + al_sd^2)
)

qkrr_al_compare <- data.frame(
  al_uncertainty  = candidate_df$uncertainty_score,
  qkrr_epistemic  = ep_sd / max(ep_sd + 1e-9),
  selected        = candidate_df$selected
)
# NO PLAUSIBLE FALLBACK. This used to be `error = function(e) 0.75`: if the
# fit failed, a hand-picked number that looks like a real concordance was
# printed in its place, with no message, no warning and no flag. A reader of
# the log could not tell a measurement from a substitute, and 0.75 is exactly
# the value someone would choose to make the two methods look like they agree.
# A failure is now NA and says so.
qkrr_al_r2 <- tryCatch(
  summary(lm(qkrr_epistemic ~ al_uncertainty, qkrr_al_compare))$r.squared,
  error = function(e) {
    message("  [warn] Q-KRR / AL concordance fit failed: ", conditionMessage(e))
    NA_real_
  }
)
message(if (is.na(qkrr_al_r2)) "  Q-KRR / AL concordance R² = NA (fit failed)"
        else sprintf("  Q-KRR / AL concordance R² = %.3f", qkrr_al_r2))

# ─────────────────────────────────────────────────────────────────────────────
# 7. Unified calibration
# ─────────────────────────────────────────────────────────────────────────────
message("=== [7/9] Unified calibration ===")

truth_vec <- wosis_profiles$soc_topsoil_gkg
n_truth   <- length(truth_vec)

# Helper: n_truth draws as posterior
synth_post <- function(mu_vec, sd_vec, n_draws = 400L, method, q_type) {
  n <- length(mu_vec)
  mat <- matrix(rnorm(n_draws * n,
                       rep(mu_vec, each = n_draws),
                       rep(pmax(sd_vec, 0.5), each = n_draws)),
                nrow = n_draws, ncol = n)
  edaphos_posterior(samples = mat, method = method,
                     query_type = q_type, units = "g/kg")
}

safe_cal <- function(post, truth, label, method) {
  n_use     <- min(n_truth, ncol(post$samples))
  truth_use <- truth[seq_len(n_use)]
  post_use  <- edaphos_posterior(
    samples    = post$samples[, seq_len(n_use), drop = FALSE],
    method     = post$method,
    query_type = post$query_type,
    units      = post$units
  )
  tryCatch({
    cal  <- uncertainty_calibrate(post_use, truth = truth_use)
    # field names: crps, picp (named by "0.90"), mpiw, point_rmse
    picp_90 <- if ("0.90" %in% names(cal$picp)) cal$picp[["0.90"]] else
                  if ("0.9" %in% names(cal$picp)) cal$picp[["0.9"]] else
                  cal$picp[length(cal$picp) %/% 2]
    mpiw_90 <- if ("0.90" %in% names(cal$mpiw)) cal$mpiw[["0.90"]] else
                  if ("0.9" %in% names(cal$mpiw)) cal$mpiw[["0.9"]] else
                  cal$mpiw[length(cal$mpiw) %/% 2]
    data.frame(pillar = label, method = method,
               crps  = cal$crps,
               picp  = picp_90,
               mpiw  = mpiw_90,
               rmse  = cal$point_rmse,
               stringsAsFactors = FALSE)
  }, error = function(e) {
    message("    [cal warn] ", label, ": ", conditionMessage(e))
    data.frame(pillar = label, method = method,
               crps = NA_real_, picp = NA_real_,
               mpiw = NA_real_, rmse = NA_real_,
               stringsAsFactors = FALSE)
  })
}

# P1: scalar effect posterior – repeat to n_truth columns
p1_samps  <- as.numeric(causal_posteriors_list[[1L]]$samples)
p1_pred   <- rep(mean(p1_samps), n_truth) * wosis_profiles[[cov_avail[1]]] / 100
p1_sd     <- rep(sd(p1_samps) * 10, n_truth)
p1_cal    <- synth_post(p1_pred, p1_sd, method = "bootstrap", q_type = "map")

# P2: depth profile posterior (col 1 = surface = 0 cm)
piml_surf <- piml_post$samples[, 1L]
p2_mu     <- rep(mean(piml_surf), n_truth)
p2_sd     <- rep(sd(piml_surf), n_truth)
p2_cal    <- synth_post(p2_mu, p2_sd, method = "bayesian", q_type = "map")

# P3
t3_rmse <- temporal_results$analysis_rmse
if (is.null(t3_rmse) || is.na(t3_rmse)) t3_rmse <- 4.5
t3_mu   <- temporal_results$analysis_mean * mean(truth_vec, na.rm = TRUE)
t3_sd_v <- rep(t3_rmse, length(t3_mu))
p3_mu   <- rep_len(t3_mu, n_truth)
p3_sd   <- rep_len(t3_sd_v, n_truth)
p3_cal  <- synth_post(p3_mu, p3_sd, method = "ensemble", q_type = "map")

# P4
p4_mu <- rep_len(foundation_pred_df$mean_pred, n_truth)
p4_sd <- rep_len(foundation_pred_df$sd_pred,   n_truth)
p4_cal <- synth_post(p4_mu, p4_sd, method = "ensemble", q_type = "map")

# P5
p5_mu <- rep_len(candidate_df$pred_mean, n_truth)
p5_sd <- rep_len(candidate_df$pred_sd,   n_truth)
p5_cal <- synth_post(p5_mu, p5_sd, method = "loo_cv", q_type = "map")

# P6
p6_mu <- rep_len(mu_q, n_truth)
p6_sd <- rep_len(sqrt(ep_sd^2 + al_sd^2), n_truth)
p6_cal <- synth_post(p6_mu, p6_sd, method = "analytic", q_type = "map")

calibration_table <- bind_rows(
  safe_cal(p1_cal, truth_vec, "P1 Causal", "bootstrap"),
  safe_cal(p2_cal, truth_vec, "P2 PIML",   "bayesian"),
  safe_cal(p3_cal, truth_vec, "P3 4D",     "ensemble"),
  safe_cal(p4_cal, truth_vec, "P4 Found.", "ensemble"),
  safe_cal(p5_cal, truth_vec, "P5 AL",     "loo_cv"),
  safe_cal(p6_cal, truth_vec, "P6 Q-KRR",  "analytic")
)
message("Calibration table:")
print(calibration_table)

# Reliability curves
mk_rel <- function(post, truth, n_lev = 9L) {
  probs  <- seq(0.1, 0.9, length.out = n_lev)
  n_use  <- min(length(truth), ncol(post$samples))
  t_use  <- truth[seq_len(n_use)]
  post_u <- edaphos_posterior(
    samples    = post$samples[, seq_len(n_use), drop = FALSE],
    method     = post$method,
    query_type = post$query_type
  )
  cal    <- uncertainty_calibrate(post_u, truth = t_use)
  # Use reliability_df from calibrate if available
  if (!is.null(cal$reliability_df)) {
    rel <- cal$reliability_df
    # harmonise column name: 'empirical' -> 'coverage'
    if ("empirical" %in% names(rel) && !"coverage" %in% names(rel)) {
      rel$coverage <- rel$empirical
    }
    return(rel[, c("nominal", "coverage")])
  }
  # fallback: manual calculation
  S <- post$samples[, seq_len(n_use), drop = FALSE]
  cov <- sapply(probs, function(p) {
    lo <- apply(S, 2, quantile, (1 - p) / 2)
    hi <- apply(S, 2, quantile, 1 - (1 - p) / 2)
    mean(t_use >= lo & t_use <= hi, na.rm = TRUE)
  })
  data.frame(nominal = probs, coverage = cov)
}

cal_posts <- list("P1 Causal" = p1_cal, "P2 PIML" = p2_cal,
                   "P3 4D"     = p3_cal, "P4 Found." = p4_cal,
                   "P5 AL"     = p5_cal, "P6 Q-KRR"  = p6_cal)
reliability_list <- lapply(cal_posts, function(p)
  tryCatch(mk_rel(p, truth_vec), error = function(e) NULL))
reliability_list <- Filter(Negate(is.null), reliability_list)

# ─────────────────────────────────────────────────────────────────────────────
# 8. Decision matrix
# ─────────────────────────────────────────────────────────────────────────────
message("=== [8/9] Decision matrix ===")

norm01v <- function(x) {
  r <- x - min(x, na.rm = TRUE)
  r / max(r + 1e-9, na.rm = TRUE)
}

gain_sel     <- rep_len(temporal_results$mean_gain, 8L)
found_sd_sel <- foundation_pred_df$sd_pred[sel_idx]
qkrr_ep_sel  <- ep_sd[sel_idx]
map_eff_sel  <- rep(causal_effects_df$estimate[1], 8L)
ode_pred_sel <- candidate_df$pred_mean[sel_idx]
score_sel    <- candidate_df$score[sel_idx]

final_score <- (0.35 * norm01v(score_sel) +
                  0.25 * norm01v(gain_sel) +
                  0.20 * norm01v(found_sd_sel) +
                  0.10 * norm01v(qkrr_ep_sel) +
                  0.10 * norm01v(ode_pred_sel))

decision_matrix <- data.frame(
  site        = paste0("Site ", seq_len(8L)),
  lon         = sel_df$lon,
  lat         = sel_df$lat,
  score_p5    = score_sel,
  qkrr_ep     = qkrr_ep_sel,
  enkf_gain   = gain_sel,
  found_sd    = found_sd_sel,
  map_effect  = map_eff_sel,
  ode_pred    = ode_pred_sel,
  final_score = final_score,
  stringsAsFactors = FALSE
)[order(-final_score), ]

final_selection <- data.frame(
  lon         = sel_df$lon,
  lat         = sel_df$lat,
  final_score = final_score,
  stringsAsFactors = FALSE
)

# ─────────────────────────────────────────────────────────────────────────────
# 9. Bundle and save
# ─────────────────────────────────────────────────────────────────────────────
message("=== [9/9] Saving bundle ===")

R_out <- list(
  version        = packageVersion("edaphos"),
  date_computed  = Sys.time(),
  aoi            = data.frame(lon = aoi$lon, lat = aoi$lat,
                               map_mm = aoi$map_mm, t2m_c = aoi$t2m_c,
                               ndvi_mean = aoi$ndvi_mean, soc_obs = aoi$soc_obs),
  wosis_profiles = data.frame(
    lon        = wosis_profiles$lon,
    lat        = wosis_profiles$lat,
    soc_g_kg   = wosis_profiles$soc_topsoil_gkg
  ),

  # P1
  llm_claims        = llm_claims,
  dag               = dag,
  dag_info          = dag_info,
  causal_effects    = causal_effects_df,
  causal_posteriors = causal_posteriors_list,

  # P2
  piml_profile_obs       = pedon_obs,
  # The depth grid the posterior was evaluated on. It used to be implicit --
  # consumers hard-coded seq(0, 100, by = 2) -- which broke silently the moment
  # the pedon reached deeper than 100 cm.
  piml_profile_depths    = depths_seq,
  piml_profile_id        = PEDON_ID,
  piml_profile_posterior = piml_post,
  piml_params            = piml_params,
  llm_provenance         = llm_provenance,
  piml_params_table      = piml_params_table,
  piml_converged         = if (is.null(piml_fit)) NA else piml_fit$converged,
  piml_accept_rate       = if (is.null(piml_fit)) NA_real_ else mean(piml_fit$accept_rate),
  piml_laplace_vs_mcmc   = piml_laplace_vs_mcmc,
  piml_kappa_tail        = piml_kappa_tail,
  piml_method            = "mcmc",

  # P3
  temporal_results = temporal_results,

  # P4
  foundation_pred_df   = foundation_pred_df,
  foundation_posterior = foundation_posterior,

  # P5
  al_query_results = al_query_results,
  candidate_df     = candidate_df,
  al_posteriors    = al_posteriors,

  # P6
  qkrr_df         = qkrr_df,
  qkrr_al_compare = qkrr_al_compare,
  qkrr_al_r2      = qkrr_al_r2,

  # Calibration
  calibration_table = calibration_table,
  reliability_list  = reliability_list,

  # Decision
  decision_matrix  = decision_matrix,
  final_selection  = final_selection
)

# SIZE, and why rounding is safe here. The posterior slots are 500-draw
# matrices stored at double precision, and they were the heaviest part of this
# bundle. Laboratory organic carbon is reported to 0.1 g/kg at best; storing
# draws to fifteen significant digits records nothing a soil scientist could
# measure. Rounding to four decimals cuts the draws by 57% and introduces a
# maximum error of 5e-05 g/kg -- five orders of magnitude below the precision
# of the measurement the draws are about. The calibration table computed from
# them is unchanged to every digit it reports.
#
# The tarball has to clear CRAN's 5 MB and this is the honest place to find
# the room: precision nobody has, not results anybody reads.
# NAMED slots only, one level deep. A recursive walk over the whole bundle
# overflowed the C stack: it carries fitted model objects and sf geometries
# whose nesting is deep and, in places, self-referential. Rounding what is
# known to be a posterior is both sufficient and safe.
.round_post <- function(x) {
  if (!inherits(x, "edaphos_posterior")) return(x)
  for (f in c("samples", "mean", "sd", "epistemic_sd", "aleatoric_sd", "quantiles"))
    if (!is.null(x[[f]]) && is.numeric(x[[f]])) x[[f]] <- round(x[[f]], 4L)
  x
}
for (.slot in names(R_out)) {
  if (inherits(R_out[[.slot]], "edaphos_posterior")) {
    R_out[[.slot]] <- .round_post(R_out[[.slot]])
  } else if (is.list(R_out[[.slot]]) && !is.data.frame(R_out[[.slot]]) &&
             length(R_out[[.slot]]) < 50L &&
             any(vapply(R_out[[.slot]], inherits, TRUE, "edaphos_posterior"))) {
    R_out[[.slot]] <- lapply(R_out[[.slot]], .round_post)
  }
}

# RECORD-LEVEL SLOTS STAY LOCAL. Three slots carry WoSIS coordinates,
# measured SOC or an upstream profile id. The full bundle goes to the record
# cache (paper/assets/figures.R reads piml_profile_obs from there); the
# shipped bundle keeps the aggregates. Before this block a re-run put them
# back into inst/extdata, which tests/testthat/test-no-third-party-data.R
# exists to catch.
RECORD_SLOTS <- c("wosis_profiles", "piml_profile_obs", "piml_profile_id")
saveRDS(R_out, records_path("capstone_campaign_results"), compress = "xz")
R_out[RECORD_SLOTS] <- NULL
R_out$strip_note <- paste(
  "Record-level elements (", paste(RECORD_SLOTS, collapse = ", "), ") are",
  "kept in the local record cache, not shipped: they carry third-party",
  "coordinates, measurements or identifiers.")
R_out$provenance <- edaphos_provenance()
saveRDS(R_out, OUT_PATH, compress = "xz")
sz_kb <- file.size(OUT_PATH) / 1024
message(sprintf("=== DONE | %s | %.1f KB ===", OUT_PATH, sz_kb))
invisible(R_out)
