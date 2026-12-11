#!/usr/bin/env Rscript
# ---------------------------------------------------------------------------
# data-raw/publish_bundle.R
#
# Re-runnable successor of data-raw/strip_third_party_records.R.
#
# Several generators write their complete output, record-level elements
# included, to inst/extdata/<name>.rds. That file must not ship: the package
# does not redistribute third-party soil measurements. This script, run right
# after a generator, does what the one-shot strip did, in a form that can be
# repeated:
#
#   1. copies the complete bundle to data-raw/build/records/<name>.rds, which
#      is where paper_record_aggregates.R and the other record-level readers
#      look for it;
#   2. computes the aggregates that only exist because the strip computed them
#      (piml_stock_validation $table / $paired, interval_width $by_distance);
#   3. removes the record-level elements, with the same rules as the strip;
#   4. writes the result back to inst/extdata with a provenance block that
#      names the generator (and its hash) and this script as the stripper.
#
# Usage:  Rscript data-raw/publish_bundle.R <name> <generator script> [...]
#         e.g. Rscript data-raw/publish_bundle.R piml_coverage data-raw/piml_coverage.R
# ---------------------------------------------------------------------------

suppressMessages(pkgload::load_all(".", quiet = TRUE))
source("data-raw/records.R")

EXT <- file.path("inst", "extdata")

STRIP_NOTE <- paste(
  "Record-level elements were removed from this bundle because they carried",
  "third-party measurements or upstream identifiers. The complete bundle is",
  "kept outside the package (data-raw/build/records); see",
  "data-raw/publish_bundle.R. The aggregate tables that the published claims",
  "rest on are unchanged."
)

strip_rules <- list(
  piml_stock_validation = function(b) {
    s <- b$stock
    metrics <- function(obs, hat) c(RMSE = sqrt(mean((hat - obs)^2)),
                                    MAE  = mean(abs(hat - obs)),
                                    ME   = mean(hat - obs))
    b$table <- data.frame(
      method = c("ode", "last", "mean"),
      rbind(metrics(s$stock_obs, s$stock_ode),
            metrics(s$stock_obs, s$stock_last),
            metrics(s$stock_obs, s$stock_mean)),
      row.names = NULL, stringsAsFactors = FALSE)
    e <- function(h) abs(h - s$stock_obs)
    b$paired <- data.frame(
      vs = c("last", "mean"),
      ode_wins = c(sum(e(s$stock_ode) < e(s$stock_last)),
                   sum(e(s$stock_ode) < e(s$stock_mean))),
      n = nrow(s),
      p = c(stats::wilcox.test(e(s$stock_ode), e(s$stock_last), paired = TRUE)$p.value,
            stats::wilcox.test(e(s$stock_ode), e(s$stock_mean), paired = TRUE)$p.value),
      stringsAsFactors = FALSE)
    b$n_horizons_scored <- nrow(s)
    b$stock <- NULL
    b
  },
  piml_stock_at_scale = function(b) { b$at_scale <- NULL; b$price <- NULL; b },
  piml_coverage       = function(b) { b$coverage <- NULL; b },
  piml_depth_benchmark = function(b) { b$rows <- NULL; b$top_contributors <- NULL; b },
  pillar8_real_pedons = function(b) { b$cv <- NULL; b },
  capstone_campaign_results = function(b) {
    b$wosis_profiles <- NULL; b$piml_profile_obs <- NULL
    b$piml_profile_id <- NULL
    b
  },
  capstone_native_calibration = function(b) {
    for (p in grep("^p[0-9]", names(b), value = TRUE)) {
      b[[p]]$truth <- NULL; b[[p]]$pedon <- NULL
    }
    b
  },
  piml_prior_sensitivity = function(b) { b$profile_id <- NULL; b },
  interval_width_vs_extrapolation = function(b) { b$per_profile <- NULL; b },
  causal_cerrado_real_v2 = function(b) { b$profiles <- NULL; b }
)

publish_bundle <- function(name, script) {
  if (!name %in% names(strip_rules))
    stop("no strip rule for '", name, "'")
  f <- file.path(EXT, paste0(name, ".rds"))
  b <- readRDS(f)
  if (!is.null(b$strip_note))
    stop(f, " is already stripped; re-run its generator first")
  saveRDS(b, records_path(name), compress = "xz")
  b <- strip_rules[[name]](b)
  b$strip_note <- STRIP_NOTE
  prov <- edaphos_provenance(script)
  h <- edaphos:::.script_hash("data-raw/publish_bundle.R")
  prov$stripped_by <- "data-raw/publish_bundle.R"
  prov$stripped_by_sha256 <- unname(h[["hash"]])
  b$provenance <- prov
  saveRDS(b, f, version = 3, compress = "xz")
  message(sprintf("published %-30s (record copy: %s)", name, records_path(name)))
  invisible(b)
}

if (sys.nframe() == 0L) {
  a <- commandArgs(trailingOnly = TRUE)
  stopifnot(length(a) >= 2L, length(a) %% 2L == 0L)
  for (i in seq(1L, length(a), by = 2L)) publish_bundle(a[i], a[i + 1L])
}
