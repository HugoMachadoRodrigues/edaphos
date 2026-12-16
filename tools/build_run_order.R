#!/usr/bin/env Rscript
# ---------------------------------------------------------------------------
# tools/build_run_order.R -- write data-raw/RUN-ORDER.md.
#
# The scripts that regenerate the soil-profile and covariate datasets from
# their public sources, train the foundation encoder and produce the result
# bundles live in data-raw/, which `.Rbuildignore` keeps out of the package
# tarball. This writes, next to them, a RUN-ORDER derived from the scripts
# themselves rather than written by hand. (Until edaphos 2.1.1 the same file
# was shipped inside a zip offered as the manuscript's Supplementary File 2;
# the manuscript no longer has supplementary material.) The order is read from what
# each script CONSUMES (readRDS of an inst/extdata bundle) and what it
# PRODUCES (saveRDS to one), so a script that reads another's output is placed
# after it. Anything the parse cannot resolve is listed as unordered rather
# than guessed at.
#
# Also records, per script, whether it needs the network, a Python runtime, or
# torch -- because "reproducible" means something different for a script that
# downloads 2 GB than for one that reads a shipped bundle.
#
# Output: data-raw/RUN-ORDER.md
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
      for (nm in names(var_of)) {
        # perl = TRUE: R's default engine is POSIX extended, where \\b is not a
        # word boundary and this silently never matches.
        if (grepl(paste0("\\b", nm, "\\b"), call_txt, perl = TRUE))
          out <- c(out, var_of[[nm]])
      }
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
  if (grepl("records_path\\(|read_records\\(|records_dir\\(", txt)) n <- c(n, "record cache")
  # Intermediate results another script left in data-raw/build/ (not shipped,
  # not in git). p4_encoder_variants.R reads its three benchmark runs from
  # there through a vector of paths, which the readRDS scan above cannot see,
  # and was listed as "shipped data only".
  build_rds <- unique(basename(regmatches(code, gregexpr(
    '["\']data-raw/build/[^"\'/]+\\.rds["\']', code))[[1]]))
  build_rds <- gsub('["\']', "", build_rds)
  if (length(setdiff(build_rds, writes[[i]])) && !identical(basename(scripts[i]), "records.R"))
    n <- c(n, "local outputs")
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
  "# data-raw RUN-ORDER -- data retrieval and analysis pipeline",
  "",
  sprintf("Generated by tools/build_run_order.R on %s from the edaphos repository.", Sys.Date()),
  "",
  "Every script in `data-raw/` is listed. Run them from the repository root",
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
  "A script marked `local outputs` reads results that another script wrote",
  "into `data-raw/build/`, which is neither shipped nor in git; run that script",
  "first (the section below names it for the benchmark variants).",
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
  "In a fresh checkout, run these in order from the repository root. The",
  "record cache `data-raw/build/records/` need not exist: `records.R` creates",
  "it the first time a script asks for it. Every sample comes from one WoSIS",
  "extract, one topsoil rule and one domain, defined once in `cerrado_domain.R`.",
  "`publish_bundle.R <name> <script>` after a script copies its complete bundle",
  "to the record cache and strips the copy in `inst/extdata/`.",
  "",
  "**The three samples.**",
  "",
  "1. `case_cerrado_prepare.R` (network). Requests the WoSIS `wosis_latest_orgc`",
  "   and `wosis_latest_bdfiod` layers over the Cerrado from the ISRIC web",
  "   feature service and saves them in `tools/case_cerrado/`; the published",
  "   results use the extract of April 2026. Keeps, per profile, the shallowest",
  "   horizon that starts at the surface and ends between 5 and 30 cm, with",
  "   positional uncertainty of at most 2 km, inside the IBGE 2019 Cerrado",
  "   polygon. Extracts SoilGrids 2.0 (0-5 cm), WorldClim 2.1 (country tiles),",
  "   SRTM elevation and slope, and ESA WorldCover 2020 fractions, all at 30",
  "   arc-seconds and resampled to 0.01 degrees, and writes",
  "   `tools/case_cerrado/case_cerrado_bundle.rds`. Its profiles with the ten",
  "   benchmark covariates observed are the benchmark sample: 1,095 profiles.",
  "2. `causal_cerrado_real_rebuild.R` (network). Reads the same extract with the",
  "   same topsoil rule and polygon, and extracts its own covariates at native",
  "   resolution: WorldClim 2.1 bio1, bio12 and elevation at 2.5 arc-minutes",
  "   (slope derived from that elevation), SoilGrids 2.0 clay, sand and bulk",
  "   density at 30 arc-seconds, and the WorldCover 2020 tree fraction at 30",
  "   arc-seconds. Keeps complete cases on these nine variables: 1,096 profiles.",
  "   Then `publish_bundle.R causal_cerrado_real_v2",
  "   data-raw/causal_cerrado_real_rebuild.R`, which writes the record",
  "   `causal_cerrado_real_v2`.",
  "3. `piml_wosis_multihorizon.R`. Reads every horizon of the same extract,",
  "   joins bulk density, clips to the polygon, removes profiles that WoSIS",
  "   serves twice (identical site and horizons) and keeps profiles with at",
  "   least four horizons: 281 profiles, written to the record",
  "   `piml_wosis_cerrado`.",
  "4. `check_record_totals.R`. Counts the four totals from the profiles",
  "   themselves -- the benchmark sample from the file of step 1 with the",
  "   benchmark's own covariate filter, the causal sample from step 2, and the",
  "   281 depth profiles and the 239 of them with monotone training horizons",
  "   from step 3 with the depth benchmark's own rule -- and prints them next to",
  "   the expected 1,095, 1,096, 281 and 239. Each line reads `ok`, `missing`",
  "   (the step that writes its file has not run) or `different sample` (the",
  "   file exists but WoSIS returned another extract); the script stops with an",
  "   error unless all four are `ok`.",
  "",
  "**The analyses that read them.**",
  "",
  "5. Benchmark (Tables 13 to 15). `causal_cerrado_real.R` copies the step-1",
  "   profiles into the record `causal_cerrado_real`, the input of the",
  "   benchmark; then `benchmark_wosis_p4_p5_p7.R`, which writes",
  "   `data-raw/build/benchmark_wosis_p4_p5_p7.rds`; then",
  "   `benchmark_wosis_6pillar.R`, which writes the aggregates to",
  "   `inst/extdata/benchmark_wosis_6pillar.rds` and the complete bundle to the",
  "   record cache; then `interval_width_vs_extrapolation.R`, which reads the",
  "   per-profile intervals both of them recorded, followed by `publish_bundle.R",
  "   interval_width_vs_extrapolation data-raw/interval_width_vs_extrapolation.R`;",
  "   then `p10_mixture_interval.R`, which scores P10's interval against its",
  "   full predictive mixture and writes `inst/extdata/p10_mixture_interval.rds`;",
  "   then `buffer_effect.R`, which reruns the benchmark with and without the",
  "   68 km buffer and writes `inst/extdata/buffer_effect.rds` (Table 14).",
  "   The encoder rows of Table 13 need two more encoders and two more runs of",
  "   the Pillar-4 benchmark. `pretrain_cerrado_train_nosoc.R` trains the",
  "   encoder without the carbon channel into",
  "   `tools/pretrain/edaphos-cerrado-moco-nosoc/`, and",
  "   `pretrain_cerrado_train_v2.R` the 200,000-step encoder into",
  "   `tools/pretrain/edaphos-cerrado-moco-v2/` (both torch). Each is then",
  "   scored by `benchmark_wosis_p4_p5_p7.R`, with the encoder folder and the",
  "   output named in the environment:",
  "",
  "   ```sh",
  "   EDAPHOS_ENCODER=tools/pretrain/edaphos-cerrado-moco-nosoc \\",
  "     EDAPHOS_P457_OUT=data-raw/build/benchmark_wosis_p4_p5_p7_nosoc.rds \\",
  "     Rscript data-raw/benchmark_wosis_p4_p5_p7.R",
  "   EDAPHOS_ENCODER=tools/pretrain/edaphos-cerrado-moco-v2 \\",
  "     EDAPHOS_P457_OUT=data-raw/build/benchmark_wosis_p4_p5_p7_v2.rds \\",
  "     Rscript data-raw/benchmark_wosis_p4_p5_p7.R",
  "   ```",
  "",
  "   `p4_encoder_variants.R` then reads the three runs in `data-raw/build/`",
  "   (the default one above and these two) and writes",
  "   `inst/extdata/p4_encoder_variants.rds`; a run that is missing is left",
  "   out of that file, and the default run is required.",
  "6. Depth (Tables 2 to 11). `piml_depth_benchmark.R`, `piml_coverage.R` and",
  "   `piml_stock_validation.R`, each followed by `publish_bundle.R` with its",
  "   bundle name; `soildata_uberaba_bd.R` (network) and",
  "   `piml_ptf_bulk_density.R`, which write their records directly;",
  "   `piml_stock_at_scale.R` followed by `publish_bundle.R`; and",
  "   `piml_external_anchors.R` and `piml_parameter_variograms.R`, which write",
  "   their records directly.",
  "7. `records_manifest.R`. Writes `data-raw/build/records/MANIFEST.csv`, the",
  "   git blob hash and SHA-256 of every bundle in the record cache.",
  "8. `paper_record_aggregates.R`. Reads the records of steps 2 to 6, the",
  "   benchmark's spatial folds from `data-raw/build/benchmark_wosis_p4_p5_p7.rds`",
  "   and the manifest of step 7, checks its inputs against the aggregates",
  "   already shipped, and writes `inst/extdata/paper_record_aggregates.rds`.",
  "",
  "The remaining scripts marked `record cache` in the table below (the",
  "capstone, Pillar 8 and prior-sensitivity runs) read the same records and",
  "run after the step that writes their input.",
  "",
  "WoSIS is updated, so a fresh request can return a different extract. If",
  "step 4 reports `different sample`, the record-level tables will not",
  "reproduce exactly. Every number in the manuscript still recomputes from the",
  "aggregates shipped in `inst/extdata/`, which carry the provenance of the",
  "extract they came from: a reader can either recompute the tables from those",
  "aggregates, offline, or redo the analysis from the profiles with the steps",
  "above.",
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

writeLines(lines, file.path("data-raw", "RUN-ORDER.md"))

cat(sprintf("\nRUN-ORDER: %d scripts, %d ordered, %d unordered\n",
            length(scripts), length(placed), length(pending)))
cat(sprintf("record cache: %d\n", sum(vapply(needs, function(n) "record cache" %in% n, TRUE))))
cat(sprintf("network-dependent: %d | torch: %d | python: %d | offline: %d\n",
            sum(vapply(needs, function(n) "network" %in% n, TRUE)),
            sum(vapply(needs, function(n) "torch" %in% n, TRUE)),
            sum(vapply(needs, function(n) "python" %in% n, TRUE)),
            sum(vapply(needs, function(n) !length(n), TRUE))))
message("wrote data-raw/RUN-ORDER.md")
