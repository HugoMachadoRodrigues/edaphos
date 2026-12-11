#!/usr/bin/env Rscript
# ---------------------------------------------------------------------------
# tools/build_s2_pipeline.R -- assemble Supplementary File 2 (S2_File_pipeline.zip).
#
# The manuscript offers "Scripts that regenerate the soil-profile and covariate
# datasets from their public sources, train the foundation encoder, and produce
# the result bundles" as supporting information, and until now no artefact
# existed: `.Rbuildignore` excludes `data-raw` from the package tarball, so a
# reader following Supplementary File 2 found nothing to download.
#
# This builds one: every data-raw script, plus a RUN-ORDER derived from the
# scripts themselves rather than written by hand. The order is read from what
# each script CONSUMES (readRDS of an inst/extdata bundle) and what it
# PRODUCES (saveRDS to one), so a script that reads another's output is placed
# after it. Anything the parse cannot resolve is listed as unordered rather
# than guessed at.
#
# Also records, per script, whether it needs the network, a Python runtime, or
# torch -- because "reproducible" means something different for a script that
# downloads 2 GB than for one that reads a shipped bundle.
#
# Output: paper/S2_File_pipeline.zip
# ---------------------------------------------------------------------------

root <- normalizePath(".")
setwd(root)
scripts <- sort(list.files("data-raw", pattern = "[.]R$", full.names = TRUE))
stopifnot(length(scripts) > 0)

reads <- writes <- needs <- vector("list", length(scripts))
names(reads) <- names(writes) <- names(needs) <- basename(scripts)

for (i in seq_along(scripts)) {
  txt <- paste(readLines(scripts[i], warn = FALSE), collapse = "\n")
  # what it consumes and produces, by the bundle names it names
  # A call like saveRDS(list(a = 1), "x.rds") defeats a [^)]* scan, because
  # the scan stops at the ')' closing list(). Take instead the FIRST .rds
  # literal that follows each readRDS/saveRDS token.
  after <- function(tok) {
    pos <- gregexpr(tok, txt, fixed = TRUE)[[1]]
    if (pos[1] == -1L) return(character(0))
    out <- character(0)
    for (p0 in pos) {
      tail_txt <- substr(txt, p0, min(nchar(txt), p0 + 4000L))
      m <- regmatches(tail_txt, regexpr('["\'][^"\']+\\.rds["\']', tail_txt))
      if (length(m)) out <- c(out, gsub('^["\']|["\']$', "", m))
    }
    unique(basename(out))
  }
  # Some scripts write through a variable -- `saveRDS(out, OUT)` with
  # `OUT <- "inst/extdata/x.rds"` above -- so the literal is not adjacent to
  # the call. Resolve simple top-level assignments of .rds paths and treat a
  # saveRDS whose target is such a name as writing that file. Without this the
  # WoSIS builder looked like it produced nothing and ten dependent scripts
  # fell into "unordered".
  assign_rds <- regmatches(txt, gregexpr(
    '[A-Za-z._][A-Za-z0-9._]*[ ]*<-[ ]*["\'][^"\']+\\.rds["\']', txt))[[1]]
  var_of <- list()
  for (a in assign_rds) {
    nm <- trimws(sub("<-.*", "", a))
    fl <- basename(gsub('.*["\']([^"\']+\\.rds)["\'].*', "\\1", a))
    var_of[[nm]] <- fl
  }
  via_var <- function(tok) {
    pos <- gregexpr(tok, txt, fixed = TRUE)[[1]]
    if (pos[1] == -1L) return(character(0))
    out <- character(0)
    for (p0 in pos) {
      call_txt <- substr(txt, p0, min(nchar(txt), p0 + 300L))
      for (nm in names(var_of))
        # perl = TRUE: R's default engine is POSIX extended, where \\b is not a
        # word boundary and this silently never matches.
        if (grepl(paste0("\\b", nm, "\\b"), call_txt, perl = TRUE))
          out <- c(out, var_of[[nm]])
    }
    unique(out)
  }
  r_lit <- after("readRDS(");  w_lit <- after("saveRDS(")
  # Variable resolution only fills a GAP. Using it additively made
  # piml_depth_benchmark.R appear to write the bundle it reads, because a
  # variable holding that path happens to sit near its saveRDS call.
  reads[[i]]  <- if (length(r_lit)) r_lit else via_var("readRDS(")
  writes[[i]] <- if (length(w_lit)) w_lit else via_var("saveRDS(")
  # A script cannot be its own producer.
  writes[[i]] <- setdiff(writes[[i]], reads[[i]])
  # what it needs from the environment
  n <- character(0)
  # A link in a comment, or a DOI or repository link quoted in a citation
  # string, is not a download.
  code <- paste(sub("^\\s*#.*$", "", strsplit(txt, "\n")[[1]]), collapse = "\n")
  if (grepl("download\\.file|httr2|req_perform|GET\\(|WFS|https://(?!(doi\\.org|github\\.com)/)",
            code, perl = TRUE)) n <- c(n, "network")
  if (grepl("reticulate|qiskit|import\\(", txt)) n <- c(n, "python")
  if (grepl("torch::|torch_is_installed", txt)) n <- c(n, "torch")
  if (grepl("ollama|causal_llm_extract", txt)) n <- c(n, "local LLM")
  if (grepl("records_path\\(|read_records\\(", txt)) n <- c(n, "record cache")
  needs[[i]] <- n
}

# Topological-ish ordering: a script comes after any script that writes a
# bundle it reads. Cycles and unresolved names fall through to "unordered",
# which is reported rather than silently linearised.
produced_by <- list()
for (i in seq_along(scripts))
  for (w in writes[[i]]) produced_by[[w]] <- c(produced_by[[w]], names(writes)[i])

placed <- character(0); pending <- names(reads); guard <- 0L
while (length(pending) && guard < 100L) {
  guard <- guard + 1L
  ready <- pending[vapply(pending, function(s) {
    dep <- unlist(produced_by[reads[[s]]])
    dep <- setdiff(dep, s)
    all(dep %in% placed) || !length(dep)
  }, TRUE)]
  if (!length(ready)) break
  placed <- c(placed, ready); pending <- setdiff(pending, ready)
}

fmt_needs <- function(n) if (!length(n)) "shipped data only" else paste(n, collapse = ", ")
lines <- c(
  "# Supplementary File 2 -- data retrieval and analysis pipeline",
  "",
  sprintf("Generated by tools/build_s2_pipeline.R on %s from the edaphos repository.", Sys.Date()),
  "",
  "Every script in `data-raw/` is included. Run them from the repository root",
  "with `Rscript data-raw/<name>`.",
  "",
  "**On the ordering.** The `Consumes` and `Produces` columns are parsed from",
  "the scripts by matching `.rds` literals near `readRDS`/`saveRDS`, and the",
  "order places a script after whatever produces what it reads. That parse is",
  "a heuristic: a path built at run time, or held in a variable far from its",
  "call, is not resolved. Scripts it could not place are listed separately",
  "rather than folded into a sequence that would look authoritative and be",
  "guesswork. Check the header comment of any script before relying on its",
  "position here.",
  "",
  "The `Requires` column matters: a script marked `shipped data only` runs",
  "against the bundles in `inst/extdata/` and reproduces offline, while one",
  "marked `network` re-downloads from WoSIS, SoilData or Copernicus and will",
  "differ if those archives have changed.",
  "",
  "A script marked `record cache` reads soil-profile records that the package",
  "does not ship, because they are third-party measurements under per-record",
  "licences. It reads them from `data-raw/build/records/`, which `records.R`",
  "defines. That folder starts empty; the section \"Rebuilding the record-level",
  "samples\" below fills it with the samples the manuscript describes.",
  "Re-running a generator writes its full bundle, records included, into",
  "`inst/extdata/`; `publish_bundle.R` moves the records to the cache and strips",
  "the shipped copy, and the package test `test-no-third-party-data.R` fails",
  "until that is done.",
  "",
  "`restore_records.R` is not the route to the published samples. It restores",
  "the August 2026 snapshot from the git history, taken before the samples were",
  "clipped to the Cerrado biome (edaphos 2.1.0); its causal and depth samples",
  "hold 3,077 and 1,105 profiles, not the 1,096 and 281 of the manuscript. It",
  "remains useful for the bundles of edaphos 2.0.0 and for scripts whose inputs",
  "did not change.",
  "",
  "## Rebuilding the record-level samples",
  "",
  "In a fresh checkout, with `data-raw/build/records/` empty, run these in order",
  "from the repository root. Every sample comes from one WoSIS extract, one",
  "topsoil rule and one domain, defined once in `cerrado_domain.R`.",
  "",
  "1. `case_cerrado_prepare.R` (network). Requests the WoSIS `wosis_latest_orgc`",
  "   and `wosis_latest_bdfiod` layers over the Cerrado from the ISRIC web",
  "   feature service and saves them in `tools/case_cerrado/`; the published",
  "   results use the extract of April 2026. Keeps, per profile, the shallowest",
  "   horizon that starts at the surface and ends between 5 and 30 cm, with",
  "   positional uncertainty of at most 2 km, inside the IBGE 2019 Cerrado",
  "   polygon. Extracts SoilGrids 2.0 (0-5 cm), WorldClim 2.1 (country tiles),",
  "   SRTM elevation and slope, and ESA WorldCover 2020 fractions, all at 30",
  "   arc-seconds and resampled to 0.01 degrees, and keeps profiles with every",
  "   covariate observed: 1,095 profiles, the benchmark sample.",
  "2. `causal_cerrado_real_rebuild.R` (network). Reads the same extract with the",
  "   same topsoil rule and polygon, and extracts its own covariates at native",
  "   resolution: WorldClim 2.1 bio1, bio12 and elevation at 2.5 arc-minutes",
  "   (slope derived from that elevation), SoilGrids 2.0 clay, sand and bulk",
  "   density at 30 arc-seconds, and the WorldCover 2020 tree fraction at 30",
  "   arc-seconds. Keeps complete cases on these nine variables: 1,096 profiles.",
  "   Then `Rscript data-raw/publish_bundle.R causal_cerrado_real_v2",
  "   data-raw/causal_cerrado_real_rebuild.R`.",
  "3. `piml_wosis_multihorizon.R`. Reads every horizon of the same extract,",
  "   joins bulk density, clips to the polygon, removes profiles that WoSIS",
  "   serves twice (identical site and horizons) and keeps profiles with at",
  "   least four horizons: 281 profiles, written to the record cache.",
  "4. `piml_depth_benchmark.R` and `piml_coverage.R`, each followed by",
  "   `publish_bundle.R` with its bundle name. The depth benchmark marks 239 of",
  "   the 281 profiles as having monotone training horizons.",
  "5. `check_record_totals.R`. Prints the totals of the record cache next to the",
  "   expected 1,095, 1,096, 281 and 239, and stops with an error if any",
  "   differs. Run it before generating Tables 6, 7 and 20 or the aggregates.",
  "6. `paper_record_aggregates.R` and the other scripts marked `record cache`.",
  "",
  "WoSIS is updated, so a fresh request can return a different extract. If",
  "step 5 fails for that reason, the record-level tables will not reproduce",
  "exactly. Every number in the manuscript still recomputes from the aggregates",
  "shipped in `inst/extdata/`, which carry the provenance of the extract they",
  "came from.",
  "",
  "| # | Script | Requires | Produces |",
  "|---:|:---|:---|:---|")
for (i in seq_along(placed)) {
  s <- placed[i]
  lines <- c(lines, sprintf("| %d | `%s` | %s | %s |", i, s, fmt_needs(needs[[s]]),
                            if (length(writes[[s]])) paste0("`", paste(writes[[s]], collapse = "`, `"), "`") else "--"))
}
if (length(pending)) {
  lines <- c(lines, "",
    "## Unordered",
    "",
    "The parse could not place these: it did not resolve a producer for",
    "something they read, or they participate in a cycle it cannot break.",
    "Each names its inputs in its own header comment. Listed rather than",
    "guessed at:",
    "", paste0("- `", pending, "`"))
}
lines <- c(lines, "",
  "## What cannot be reproduced from here",
  "",
  "- Scripts marked `record cache` need the record-level samples, rebuilt as",
  "  described above from a fresh pull from WoSIS and SoilData, which can",
  "  differ from the published extract as those archives change.",
  "- The foundation encoder's training data is a 2 GB Sentinel-2 / Copernicus",
  "  extract that is downloaded, not shipped; `case_cerrado_prepare.R` fetches it.",
  "- The LLM extraction needs a local Ollama; without one the capstone builder",
  "  records that fact and leaves the slot empty rather than substituting",
  "  hand-written rows.",
  "- Scripts marked `torch` fall back to a pure-R reference implementation that",
  "  announces itself; the reference path is not the trained one.")

dir.create("paper", showWarnings = FALSE)
tmp <- file.path(tempdir(), "S2_File_pipeline")
unlink(tmp, recursive = TRUE); dir.create(tmp, recursive = TRUE)
invisible(file.copy(scripts, file.path(tmp, basename(scripts))))
writeLines(lines, file.path(tmp, "RUN-ORDER.md"))

zipfile <- file.path(root, "paper", "S2_File_pipeline.zip")
unlink(zipfile)
old <- getwd(); setwd(dirname(tmp))
utils::zip(zipfile, basename(tmp), flags = "-rq")
setwd(old)

cat(sprintf("\nSupplementary File 2: %d scripts, %d ordered, %d unordered, %.0f KB\n",
            length(scripts), length(placed), length(pending),
            file.size(zipfile) / 1024))
cat(sprintf("record cache: %d\n", sum(vapply(needs, function(n) "record cache" %in% n, TRUE))))
cat(sprintf("network-dependent: %d | torch: %d | python: %d | offline: %d\n",
            sum(vapply(needs, function(n) "network" %in% n, TRUE)),
            sum(vapply(needs, function(n) "torch" %in% n, TRUE)),
            sum(vapply(needs, function(n) "python" %in% n, TRUE)),
            sum(vapply(needs, function(n) !length(n), TRUE))))
message("wrote paper/S2_File_pipeline.zip")
