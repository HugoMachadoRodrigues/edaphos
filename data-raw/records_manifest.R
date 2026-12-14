#!/usr/bin/env Rscript
# ---------------------------------------------------------------------------
# data-raw/records_manifest.R
#
# Write data-raw/build/records/MANIFEST.csv: one line per bundle in the local
# record cache with its git blob hash, SHA-256 and size.
# paper_record_aggregates.R reads this file and stores the bundle, git_blob
# and sha256 columns in the provenance of paper_record_aggregates.rds, so
# that the aggregates name the exact record files they were computed from.
#
# restore_records.R writes the same file for the August 2026 snapshot (with
# the commit each bundle was restored from). After a rebuild from WoSIS
# (RUN-ORDER.md, "Rebuilding the record-level samples"), run this script
# once every record-cache script has run and before paper_record_aggregates.R.
#
# Usage, from the package root:  Rscript data-raw/records_manifest.R
# ---------------------------------------------------------------------------

source("data-raw/records.R")

files <- sort(list.files(records_dir(), pattern = "[.]rds$", full.names = TRUE))
if (!length(files)) stop("the record cache ", records_dir(), " is empty")

man <- do.call(rbind, lapply(files, function(f) data.frame(
  bundle   = sub("[.]rds$", "", basename(f)),
  from     = sub("^\\./", "", f),
  git_blob = system2("git", c("hash-object", shQuote(f)), stdout = TRUE),
  sha256   = digest::digest(f, algo = "sha256", file = TRUE),
  bytes    = file.size(f),
  written  = format(file.mtime(f), "%Y-%m-%dT%H:%M:%S%z"),
  stringsAsFactors = FALSE)))

utils::write.csv(man, file.path(records_dir(), "MANIFEST.csv"),
                 row.names = FALSE)
cat(sprintf("MANIFEST.csv: %d bundles in %s\n", nrow(man), records_dir()))
