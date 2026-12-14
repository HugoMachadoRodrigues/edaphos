## Headline claims must match the artefacts the package ships.
##
## Every empirical figure quoted in README.md comes from a bundle under
## inst/extdata.  Before this file existed, no test read any of those bundles,
## so the two drifted: README published Sargan p = 0.343 / 0.283 / 0.424 while
## the shipped bundle contained 3.2e-08 / 7.5e-04 / 8.9e-02.  These tests are
## the mechanism that makes that impossible to repeat.
##
## When a benchmark is legitimately re-run, update BOTH the expected values
## here and the README table in the same commit.  That is the point.

bundle <- function(f) {
  p <- system.file("extdata", f, package = "edaphos")
  if (!nzchar(p) || !file.exists(p)) testthat::skip(paste("missing bundle:", f))
  readRDS(p)
}

# README.md is not installed with the package; when the tests run from a
# source checkout we can additionally assert the prose, otherwise we assert
# only the artefacts.
readme_lines <- function() {
  for (p in c("../../README.md", "../../../README.md", "README.md")) {
    if (file.exists(p)) return(readLines(p, warn = FALSE, encoding = "UTF-8"))
  }
  testthat::skip("README.md not reachable from the test working directory")
}

# ---------------------------------------------------------------------------
# Pillar 1 x Pillar 4: instrumental variables from foundation embeddings
# ---------------------------------------------------------------------------

test_that("the IV bundle records honest provenance", {
  b <- bundle("causal_iv_cerrado_real.rds")

  # stack_source must say what happened, not what was requested.  The old
  # field recorded the environment variable, so a run that fell back to a
  # synthetic stack still reported used_real_stack = TRUE.
  expect_true("stack_source" %in% names(b))
  expect_true(b$stack_source %in% c("real", "synthetic-fallback"))
  expect_identical(b$used_real_stack, identical(b$stack_source, "real"))

  # the normalisation actually used must be declared
  expect_true("normalisation_source" %in% names(b))
  expect_true(b$normalisation_source %in% c("aoi", "training"))
  if (identical(b$normalisation_source, "aoi"))
    expect_match(b$normalisation_note, "never persisted|cannot be recovered")
  # the encoder's own statistics are published, so a real-stack run must use
  # them
  if (identical(b$stack_source, "real"))
    expect_identical(b$normalisation_source, "training")

  # channel contract and encoder grid
  expect_identical(b$stack_nlyr, 31)
  expect_equal(b$stack_res_deg, 0.01, tolerance = 1e-9)

  # the encoder was trained on a smaller region than this AoI
  expect_true(b$aoi_exceeds_training)
})

test_that("the IV figures in README match the shipped bundle", {
  b  <- bundle("causal_iv_cerrado_real.rds")
  bt <- b$benchmark_table
  iv <- bt[grepl("2SLS", bt$estimator, fixed = TRUE), ]
  expect_identical(nrow(iv), 3L)

  # Values as published in the README table.  Update both together.
  expected <- data.frame(
    exposure = c("MAP (mm/a)", "Tree cover (fraction)", "Clay (%)"),
    stage1_F = c(815, 15.5, 14.5),
    sargan_p = c(5.8e-8, 0.47, 8.8e-8),
    stringsAsFactors = FALSE
  )
  expect_identical(iv$exposure, expected$exposure)
  expect_equal(round(iv$stage1_F, 1), expected$stage1_F, tolerance = 0.05)
  expect_equal(signif(iv$sargan_p, 2), signif(expected$sargan_p, 2),
               tolerance = 0.02)

  # The qualitative claims the README makes: every first stage clears
  # F = 10, the test rejects for MAP and clay, and the one exposure it does
  # not reject for has an estimate eleven times the backdoor one.
  expect_true(all(iv$stage1_F > 10))
  expect_identical(iv$exposure[iv$sargan_p > 0.05], "Tree cover (fraction)")
  bd <- bt[bt$estimator == "Backdoor OLS", ]
  ratio <- iv$beta[iv$exposure == "Tree cover (fraction)"] /
    bd$beta[bd$exposure == "Tree cover (fraction)"]
  expect_identical(round(ratio), 11)
  expect_identical(b$normalisation_source, "training")
})

test_that("README does not re-publish the withdrawn Sargan figures", {
  skip_on_cran()
  ln <- readme_lines()
  i  <- grep("Sargan", ln, fixed = TRUE)
  skip_if(length(i) == 0L, "no Sargan section in README")
  txt <- paste(ln, collapse = "\n")
  # The withdrawn table claimed all three exposures passed.
  expect_false(grepl("\\*\\*0\\.343\\*\\*\\s*✅", txt))
  expect_false(grepl("The decisive test passes", txt, fixed = TRUE))
  # and the normalisation actually used must be stated
  expect_match(txt, "training normalisation")
})

# ---------------------------------------------------------------------------
# Pillar 1: the multi-backend LLM extraction benchmark
# ---------------------------------------------------------------------------

test_that("the LLM benchmark bundle declares whether it is simulated", {
  b <- bundle("llm_benchmark_results.rds")
  expect_true("mode" %in% names(b))
  expect_true(b$mode %in% c("simulated", "real"))
})

test_that("README does not attribute simulated numbers to named vendors", {
  skip_on_cran()
  b  <- bundle("llm_benchmark_results.rds")
  skip_if(identical(b$mode, "real"), "bundle carries a real run")
  ln <- readme_lines()
  # With mode == "simulated" no vendor-attributed metric TABLE may appear:
  # those figures are the simulator's own inputs.  Naming a vendor in prose
  # -- for instance to say the table was withdrawn -- is fine; what is not
  # fine is a markdown table row that pairs a vendor with scores.
  vendors <- "Gemma|GPT-4|Claude|Sonnet|Llama|Mistral"
  rows <- grep("^\\s*\\|", ln, value = TRUE)          # markdown table rows
  rows <- grep(vendors, rows, value = TRUE)          # naming a vendor
  offending <- rows[vapply(rows, function(r) {
    nums <- unlist(regmatches(r, gregexpr("[0-9]+\\.[0-9]+", r)))
    length(nums) >= 3L                               # at least 3 metric cells
  }, logical(1))]
  expect_equal(
    offending, character(0),
    info = paste("llm_benchmark_results.rds has mode =", b$mode,
                 "-- the README must not present its values as a measured",
                 "vendor comparison.")
  )
})

# ---------------------------------------------------------------------------
# Metrics must not be censored
# ---------------------------------------------------------------------------

test_that("R2 is never clamped at zero anywhere in the package", {
  # A predictor worse than the mean must produce a negative R2.
  set.seed(42L)
  truth <- stats::rnorm(50L)
  expect_lt(edaphos_r2(truth, rep(mean(truth) + 5, 50L)), 0)

  # and no source file may reintroduce the clamp
  skip_on_cran()
  rdir <- system.file("R", package = "edaphos")
  src  <- if (dir.exists("../../R")) Sys.glob("../../R/*.R") else character()
  skip_if(length(src) == 0L, "R/ sources not reachable")
  hits <- unlist(lapply(src, function(f) {
    ln <- readLines(f, warn = FALSE)
    i  <- grep("max\\(\\s*0\\s*,\\s*1\\s*-", ln)
    if (length(i)) sprintf("%s:%d", basename(f), i) else character()
  }))
  expect_identical(hits, character(0))
})

# ---------------------------------------------------------------------------
# Pillar 1: the expert x LLM x data-driven discovery trio
# ---------------------------------------------------------------------------

test_that("the discovery-trio figures in README match the shipped bundle", {
  b <- bundle("causal_discovery_results.rds")
  m <- b$shd_matrix

  # Structural Hamming Distances as published.
  expect_identical(m["Expert", "LLM-augmented"], 0)
  expect_identical(m["bnlearn hc", "bnlearn tabu"], 0)
  expect_identical(m["bnlearn pc-stable", "bnlearn hc"], 12)
  expect_identical(m["Expert", "bnlearn hc"], 29)

  # Adjustment-set sizes for MAP -> SOC.
  at <- b$adjustment_table
  sz <- stats::setNames(at$adj_size, at$method)
  expect_identical(unname(sz["Expert"]), 5L)
  expect_identical(unname(sz["bnlearn pc-stable"]), 1L)
  expect_identical(unname(sz["bnlearn hc"]), 2L)
})

test_that("the LLM edge set is derived from the shipped claims, not typed in", {
  b <- bundle("causal_discovery_results.rds")
  le <- b$llm_extra_edges
  expect_gt(NROW(le), 0L)

  # Every shipped claim carries confidence 0.9; a set of edges with varied
  # confidences cannot have come from that file, which is exactly how the
  # withdrawn hand-typed edges (0.90/0.82/0.78/0.75/0.72/0.71) were spotted.
  claims_path <- system.file("extdata", "cerrado_claims.jsonl",
                             package = "edaphos")
  skip_if(!nzchar(claims_path), "claims file not installed")
  conf <- vapply(readLines(claims_path, warn = FALSE),
                 function(l) as.numeric(jsonlite::fromJSON(l)$confidence),
                 numeric(1), USE.NAMES = FALSE)
  expect_true(all(le$confidence %in% conf))

  # and every endpoint must be a real covariate, never a phantom column
  prof <- names(bundle("causal_cerrado_real.rds")$profiles)
  expect_true(all(le$from %in% prof))
  expect_true(all(le$to   %in% prof))
})

# ---------------------------------------------------------------------------
# Pillar 10: the tuned GAT vs QRF comparison
# ---------------------------------------------------------------------------

test_that("the GAT tuning bundle records an honest nested-CV protocol", {
  b <- bundle("pillar10_gat_tuning.rds")
  # The protocol is the claim: tuning must not have touched the evaluated folds.
  expect_match(b$protocol, "nested CV")
  expect_match(b$protocol, "never tuned on")
  expect_identical(b$response_scale, "log1p(g/kg)")
  expect_identical(b$n_profiles, 1095L)
  # both methods must have had a grid, or the comparison measures the budget
  expect_gt(nrow(b$gat_grid), 1L)
  expect_gt(nrow(b$qrf_grid), 1L)
  # the GAT ensemble is smaller than the forest, so the residual asymmetry
  # favours QRF -- that direction must not silently flip
  expect_lt(b$gat_n_ensemble, min(b$qrf_grid$num.trees))
  # a configuration was recorded for every outer fold
  expect_length(b$chosen_per_fold, 5L)
})

test_that("the GAT vs QRF figures in README match the tuning bundle", {
  b <- bundle("pillar10_gat_tuning.rds")
  p <- b$pooled
  gat <- p[grepl("GAT", p$method, fixed = TRUE), ]
  qrf <- p[grepl("QRF", p$method, fixed = TRUE), ]

  # Values as published. Update these and the README together.
  # (December 2026 re-run: buffered folds, de-duplicated hybrid edges.)
  expect_equal(round(gat$nse_vs_training_fold_mean, 3), 0.111,
               tolerance = 0.002)
  expect_equal(round(qrf$nse_vs_training_fold_mean, 3), 0.161,
               tolerance = 0.002)
  expect_equal(round(gat$pooled_rmse, 3), 0.620, tolerance = 0.002)
  expect_equal(round(qrf$pooled_rmse, 3), 0.602, tolerance = 0.002)

  # The qualitative claim: the forest is ahead on the point estimate but
  # the difference is NOT separable from zero. If a future run makes it
  # separable, or puts the GAT ahead, the README wording has to change.
  expect_lt(gat$nse_vs_training_fold_mean, qrf$nse_vs_training_fold_mean)
  expect_lt(b$boot_diff_ci[[1]], 0)   # CI still spans zero
  expect_gt(b$boot_diff_ci[[2]], 0)
  expect_lt(b$p_gat_beats_qrf, 0.5)
  expect_gt(b$p_gat_beats_qrf, 0.05)  # not a significant loss either
})

test_that("no edge construction dominates, so none may be presented as best", {
  b <- bundle("pillar10_gat_tuning.rds")
  picked <- vapply(b$chosen_per_fold, function(z) as.character(z$gat$edges),
                   character(1))
  expect_true(all(picked %in% c("spatial", "feature", "hybrid")))
  # The default must be one the nested selection actually favours.
  expect_true(formals(gnn_build_graph)$edges[[2L]] %in% picked ||
              eval(formals(gnn_build_graph)$edges)[1L] %in% picked)
})

# ---------------------------------------------------------------------------
# The six-pillar WoSIS head-to-head
#
# This is the most prominent table in README.md and it was the LAST one to get
# assertions -- which is exactly why it drifted: the benchmarks were re-run on
# the log1p scale and the README kept publishing the raw-scale figures. Test
# coverage had followed attention rather than risk. These tests bind the table
# to the bundle so the next scale or metric change cannot pass silently.
# ---------------------------------------------------------------------------

test_that("the six-pillar bundle declares its scale and an achievable null", {
  b <- bundle("benchmark_wosis_6pillar.rds")
  expect_true(b$response_scale %in% c("log1p", "raw"))
  expect_identical(b$response_scale, "log1p")
  expect_identical(b$response_units, "log1p(g/kg)")

  # pooled metrics must exist and be scored against the TRAINING-fold mean,
  # not the global mean (which is an oracle over the scored rows)
  expect_true("cv_pooled" %in% names(b))
  # the R2 column names its reference: a bare `pooled_r2` would leave a reader
  # to guess whether the baseline is the global mean or the training-fold mean
  expect_true(all(c("pooled_rmse", "pooled_r2_vs_global_mean",
                    "nse_vs_training_fold_mean") %in% names(b$cv_pooled)))
  expect_identical(nrow(b$cv_pooled), 6L)

  # temporal provenance must travel with the result
  expect_true("profile_years" %in% names(b))
  expect_lt(b$profile_years$median, 2000)
  expect_match(b$profile_years$covariate_epoch, "WorldCover 2020")

  # per-row budget disclosure, so no table can present unequal budgets as
  # like-for-like
  expect_true(all(c("n_train", "n_ensemble") %in% names(b$cv_fold_table)))
})

test_that("README's six-pillar figures match the shipped bundle", {
  b <- bundle("benchmark_wosis_6pillar.rds")
  p <- b$cv_pooled
  get <- function(m) p$nse_vs_training_fold_mean[p$method == m]

  # Ranking as published. Update the README and these together.
  expect_gt(get("p1"), get("p5"))
  expect_gt(get("p5"), get("p4"))
  expect_gt(get("p4"), get("p7"))
  expect_gt(get("p7"), get("p6"))

  # The qualitative claims the README makes.
  expect_gt(get("p1"), 0)          # the best method beats the achievable null
  expect_lt(get("p6"), 0)          # quantum KRR is below it
  expect_true(all(p$pooled_rmse > 0.4 & p$pooled_rmse < 1.0))  # log1p scale
})

test_that("README does not re-publish the withdrawn raw-scale six-pillar table",
          {
  skip_on_cran()
  b <- bundle("benchmark_wosis_6pillar.rds")
  skip_if(!identical(b$response_scale, "log1p"), "bundle is on the raw scale")
  ln <- readme_lines()
  # The withdrawn table reported ~14.1 g/kg RMSE for three methods at once and
  # concluded they tie. Those figures cannot coexist with a log1p bundle.
  rows <- grep("^\\s*\\|", ln, value = TRUE)
  rows <- grep("P4 Foundation|P5 QRF|P7 BHS|P1 |P6 |P10 ", rows, value = TRUE)
  offending <- rows[grepl("\\|\\s*1[3-5]\\.[0-9]\\s*\\|", rows)]
  expect_equal(
    offending, character(0),
    info = "README still shows raw-scale g/kg RMSE for a log1p bundle"
  )
  expect_false(any(grepl("All three tie at ~14.1 g/kg", ln, fixed = TRUE)))
})

# ---------------------------------------------------------------------------
# The README must be followable
#
# Before 2.0.0 the only install instruction in an 84 KB README pinned
# `@v2.8.0`, a tag that does not exist -- so nobody had ever installed this
# package by following its own documentation. The gap survived because
# tools/status/facts.R MEASURED it and STATUS.md REPORTED it, but nothing
# enforced it. Measuring a defect is not the same as guarding against it.
#
# This resolves the ref against git rather than comparing strings: a test that
# only checked the text would pass on a pin to any plausible-looking tag.
# ---------------------------------------------------------------------------

test_that("every git ref the README tells users to install actually resolves", {
  skip_on_cran()
  skip_if(unname(Sys.which("git")) == "", "git not on PATH")
  repo <- normalizePath("../..", mustWork = FALSE)
  skip_if(!dir.exists(file.path(repo, ".git")) &&
          !file.exists(file.path(repo, ".git")),
          "not a git checkout")

  ln <- readme_lines()
  installs <- grep("install_github", ln, value = TRUE, fixed = TRUE)
  expect_gt(length(installs), 0L)   # the README must say how to install

  refs <- unique(unlist(regmatches(
    installs, gregexpr("(?<=@)[A-Za-z0-9._/-]+", installs, perl = TRUE))))
  for (r in refs) {
    ok <- system2("git", c("-C", shQuote(repo), "rev-parse", "-q", "--verify",
                            shQuote(r)),
                  stdout = FALSE, stderr = FALSE) == 0L
    expect_true(
      ok,
      info = sprintf(
          paste0("README pins install_github(...@%s) but that ref does not",
                 " exist in this repository"), r)
    )
  }
})

test_that("no shipped source claims a version that was never released", {
  skip_on_cran()
  repo <- normalizePath("../..", mustWork = FALSE)
  news <- file.path(repo, "NEWS.md")
  skip_if(!file.exists(news), "NEWS.md not reachable")

  declared <- sub("\\s.*$", "", sub("^# edaphos ", "",
                   grep("^# edaphos ", readLines(news, warn = FALSE),
                        value = TRUE)))
  tagged <- tryCatch(
    sub("^v", "", system2("git", c("-C", shQuote(repo), "tag", "-l"),
                           stdout = TRUE)),
    error = function(e) character())
  # NEWS was collapsed to a single 0.9.0 development entry (the 43+ intra-sprint
  # version-numbered sections were withdrawn as they were labels, not releases).
  # Source comments still annotate the development iteration a change belongs to
  # ("v2.7.0 upgrade"); those labels DID exist as NEWS sections, so mine the git
  # history of NEWS.md for every "# edaphos X.Y.Z" ever declared. A genuine
  # phantom -- a version that was never a section nor a tag anywhere in history
  # -- is still caught.
  news_hist <- tryCatch(
    system2("git", c("-C", shQuote(repo), "log", "-p", "--", "NEWS.md"),
            stdout = TRUE, stderr = FALSE),
    error = function(e) character())
  declared_hist <- sub("\\s.*$", "", sub("^[+]?# edaphos ", "",
                    grep("^[+]?# edaphos [0-9]", news_hist, value = TRUE)))
  known <- unique(c(declared, declared_hist, tagged, "0.0.0"))

  src <- c(Sys.glob(file.path(repo, "R", "*.R")),
           Sys.glob(file.path(repo, "man", "*.Rd")))
  skip_if(length(src) == 0L, "sources not reachable")
  phantom <- unlist(lapply(src, function(f) {
    ln <- readLines(f, warn = FALSE)
    # A version of R is not a version of edaphos. "R 4.4.0" or
    # "R (>= 4.4.0)" names the interpreter, and flagging it as a phantom
    # release is a false positive -- this test fired on exactly that
    # (core_utils.R, on when base R gained `%||%`), and nobody saw it for
    # months because the block is skip_on_cran() and CI cannot reach NEWS.
    ln <- gsub("\\bR \\(?(>= ?)?[0-9]+\\.[0-9]+\\.[0-9]+\\)?", "", ln,
               perl = TRUE)
    v  <- unlist(regmatches(ln, gregexpr(
      "(?<![0-9.])[0-9]+\\.[0-9]+\\.[0-9]+(?![0-9.])", ln, perl = TRUE)))
    bad <- setdiff(v, known)
    if (length(bad)) sprintf("%s: %s", basename(f),
                             toString(unique(bad))) else character()
  }))
  expect_equal(
    phantom, character(0),
    info = "shipped code names a version with no NEWS section and no git tag"
  )
})

# ---------------------------------------------------------------------------
# Pillar 1: Cinelli & Hazlett robustness table
#
# This table went stale once already: causal_iv_cerrado_real.rds was rebuilt
# on the real covariate stack in July 2026 and the sensitivity bundle, and the
# README table read from it, kept the synthetic-stack IV rows until November.
# Every row of the README table is checked against the bundle here.
# ---------------------------------------------------------------------------

test_that("the sensitivity bundle uses the real-stack IV fit", {
  S  <- bundle("causal_sensitivity_cerrado.rds")
  IV <- bundle("causal_iv_cerrado_real.rds")
  expect_identical(S$iv_real_stack, "real")
  iv_s <- S$sensitivity_table[S$sensitivity_table$estimator == "Real MoCo v1 IV", ]
  iv_b <- IV$benchmark_table[IV$benchmark_table$estimator == "2SLS (real MoCo v1)", ]
  expect_identical(iv_s$effect, iv_b$beta[match(iv_s$exposure, iv_b$exposure)])
})

test_that("README robustness table matches causal_sensitivity_cerrado.rds", {
  S  <- bundle("causal_sensitivity_cerrado.rds")$sensitivity_table
  rl <- readme_lines()
  start <- grep("^\\*\\*Robustness table on the 1 095 Cerrado profiles", rl)
  expect_length(start, 1L)
  rows <- rl[start:length(rl)]
  rows <- grep("^\\| [^:|-]", rows, value = TRUE)[-1L]          # drop header
  rows <- rows[seq_len(which(!grepl("%", rows,
                                    fixed = TRUE))[1] - 1L) %||% length(rows)]
  rows <- rows[grepl("%", rows, fixed = TRUE)]
  expect_length(rows, nrow(S))
  cells <- lapply(strsplit(rows, "|", fixed = TRUE), function(x) trimws(x[-1]))
  expo_key <- function(x) sub("^\\*\\*|\\*\\*$", "", sub(" .*", "", x))
  for (cl in cells) {
    r <- S[expo_key(S$exposure) == expo_key(cl[1]) & S$estimator == cl[2], ]
    expect_equal(nrow(r), 1L, info = paste(cl[1:2], collapse = " / "))
    pct <- function(x) as.numeric(sub("%", "", gsub("*", "", x, fixed = TRUE),
                                      fixed = TRUE))
    expect_equal(pct(cl[4]), round(100 * r$rv, 1), info = cl[2])
    expect_equal(pct(cl[5]), round(100 * r$rv_alpha, 1), info = cl[2])
    beta <- as.numeric(sub("−", "-", cl[3], fixed = TRUE))
    expect_equal(beta, signif(r$effect, 3), tolerance = 0.02, info = cl[2])
  }
})
