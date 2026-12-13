# ---------------------------------------------------------------------------
# data-raw/records.R
#
# Where record-level inputs live now that the package no longer ships them.
#
# Since the 2026-08-28 strip (commit 8f23ddf) inst/extdata holds aggregate
# tables only. The per-profile and per-horizon records that produced them --
# WoSIS profiles, the SoilData calibration set, held-out truths -- are
# third-party measurements under per-record licences, so they are neither
# shipped nor committed. Scripts that need them read them from a local cache:
#
#     data-raw/build/records/<bundle>.rds        (gitignored)
#
# The cache holds each bundle as it was BEFORE the strip, so a script that
# reads `read_records("piml_coverage")$coverage` gets the exact table the
# published aggregates were computed from. Two ways to fill it:
#
#   The samples of edaphos 2.1.0 (the ones the manuscript reports): rebuild
#   them from the WoSIS extract in the order given in RUN-ORDER.md,
#   "Rebuilding the record-level samples", then confirm them with
#       Rscript data-raw/check_record_totals.R
#   Rscript data-raw/restore_records.R   # the August 2026 snapshot, from git
#                                        # history, offline, sha256-checked;
#                                        # it predates the biome clip of 2.1.0
#                                        # (3,077 causal and 1,105 depth
#                                        # profiles), so it serves 2.0.0
#
# After a rebuild, Rscript data-raw/records_manifest.R writes MANIFEST.csv,
# the hash of every bundle in the cache, which paper_record_aggregates.R
# records as its provenance.
#
# Source this file; it defines records_dir(), records_path() and
# read_records().
# ---------------------------------------------------------------------------

records_dir <- function() {
  root <- if (file.exists("DESCRIPTION")) "." else
    if (file.exists("../DESCRIPTION")) ".." else
      stop("run from the package root or from paper/")
  d <- file.path(root, "data-raw", "build", "records")
  # created on first use, so the first script of a rebuild from an empty
  # checkout can write into it
  dir.create(d, recursive = TRUE, showWarnings = FALSE)
  d
}

records_path <- function(name) {
  name <- sub("[.]rds$", "", name)
  file.path(records_dir(), paste0(name, ".rds"))
}

read_records <- function(name) {
  p <- records_path(name)
  if (!file.exists(p))
    stop(sprintf(paste0(
      "record-level input '%s' is not in the local cache (%s).\n",
      "  Rebuild it as RUN-ORDER.md describes (\"Rebuilding the record-level\n",
      "  samples\") and check it with  Rscript data-raw/check_record_totals.R\n",
      "  These records are third-party measurements and are not shipped ",
      "with the package; see PROVENANCE.md."), basename(p), records_dir()),
      call. = FALSE)
  readRDS(p)
}
