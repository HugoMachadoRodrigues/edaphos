#!/usr/bin/env Rscript
# ---------------------------------------------------------------------------
# data-raw/check_record_totals.R
#
# Check, before any table is generated, that the local record cache
# (data-raw/build/records/) holds the samples the manuscript describes.
#
# The published results (edaphos 2.1.0) rest on three record-level samples,
# all drawn from the WoSIS extract of April 2026 that
# case_cerrado_prepare.R saved in tools/case_cerrado/, and all clipped to the
# IBGE 2019 Cerrado polygon (cerrado_domain.R):
#
#   benchmark  1,095 topsoil profiles    case_cerrado_prepare.R
#   causal     1,096 topsoil profiles    causal_cerrado_real_rebuild.R
#   depth        281 multi-horizon profiles, 239 of them with monotone
#                training horizons       piml_wosis_multihorizon.R,
#                                        piml_depth_benchmark.R
#
# restore_records.R does NOT produce these: it restores the August 2026
# snapshot, taken before the biome clip, whose causal and depth samples hold
# 3,077 and 1,105 profiles. Running this check after it fails, as it should.
#
# A fresh WFS request can return a different extract, because WoSIS is
# updated. If the totals differ, the record-level tables (6, 7, 20 and the
# depth figures) will not reproduce exactly; every number in the text still
# recomputes from the aggregates shipped in inst/extdata.
#
# Usage, from the package root:  Rscript data-raw/check_record_totals.R
# Exits with status 1 if any total differs.
# ---------------------------------------------------------------------------

source("data-raw/records.R")

expected <- c(benchmark = 1095L, causal = 1096L, depth = 281L, depth_monotone = 239L)

get_or_na <- function(name, f) {
  p <- records_path(name)
  if (!file.exists(p)) return(NA_integer_)
  as.integer(f(readRDS(p)))
}

observed <- c(
  benchmark      = get_or_na("benchmark_wosis_6pillar", function(b) b$n_profiles),
  causal         = get_or_na("causal_cerrado_real_v2",  function(b) nrow(b$profiles)),
  depth          = get_or_na("piml_depth_benchmark",    function(b) b$n_profiles),
  depth_monotone = get_or_na("piml_depth_benchmark",    function(b) b$n_monotone))

# The shipped aggregates must agree with the cache as well as with the paper.
ext <- function(n) readRDS(file.path("inst", "extdata", paste0(n, ".rds")))
shipped <- c(
  benchmark      = as.integer(ext("benchmark_wosis_6pillar")$n_profiles),
  causal         = as.integer(ext("causal_cerrado_real_v2")$n_profiles),
  depth          = as.integer(ext("piml_depth_benchmark")$n_profiles),
  depth_monotone = as.integer(ext("piml_depth_benchmark")$n_monotone))

tab <- data.frame(sample = names(expected), expected = expected,
                  record_cache = observed, shipped = shipped, row.names = NULL)
tab$ok <- with(tab, !is.na(record_cache) & record_cache == expected & shipped == expected)
print(tab, row.names = FALSE)

if (!all(tab$ok)) {
  message("\nThe record cache does not hold the samples of edaphos 2.1.0. ",
          "Rebuild them in the order given in RUN-ORDER.md ",
          "(\"Rebuilding the record-level samples\"), not with restore_records.R.")
  quit(status = 1L)
}
message("\nRecord cache matches the samples of edaphos 2.1.0.")
