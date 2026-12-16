#!/usr/bin/env Rscript
# =============================================================================
# Figures for the edaphos manuscript (Environmental Data Science).
#
# One visual system (paper/assets/style.R) and one file per figure
# (paper/assets/figs/figNN_*.R). Every figure is drawn at its printed size and
# written at 600 dpi as TIFF (for the journal) and PNG (for the Word build).
#
# Every figure is drawn from data distributed with the package, from public
# boundaries, or -- where it plots records the package does not ship -- from
# the local record cache, rebuilt as RUN-ORDER.md describes and checked by
# data-raw/check_record_totals.R. Nothing is mocked up, and every number
# printed on a figure is computed from the data it plots.
#
#   Rscript paper/assets/figures.R                 # missing figures only
#   EDAPHOS_FIGS_FORCE=1 Rscript paper/assets/figures.R   # all of them
#   Rscript paper/assets/figs/run_one.R <dir> fig14_benchmark   # one, elsewhere
# =============================================================================
suppressPackageStartupMessages({
  library(ggplot2); library(sf); library(patchwork); library(scales)
})
if (!exists("ROOT")) {
  .self <- grep("^--file=", commandArgs(FALSE), value = TRUE)[1]
  ROOT <- if (!is.na(.self) && grepl("figures[.]R$", .self))
    normalizePath(file.path(dirname(sub("^--file=", "", .self)), "..", ".."), mustWork = TRUE) else
    normalizePath(".", mustWork = TRUE)
}
setwd(ROOT)
OUT <- if (exists("OUT_OVERRIDE")) OUT_OVERRIDE else file.path(ROOT, "paper", "figures")
dir.create(OUT, showWarnings = FALSE, recursive = TRUE)
suppressMessages(pkgload::load_all(ROOT, quiet = TRUE))
ex <- function(f) readRDS(system.file("extdata", f, package = "edaphos"))
source(file.path(ROOT, "data-raw", "records.R"))   # record cache, never shipped
source(file.path(ROOT, "paper", "assets", "style.R"))

FORCE <- identical(Sys.getenv("EDAPHOS_FIGS_FORCE", "0"), "1") || exists("ONLY")
need <- function(name) FORCE || !file.exists(file.path(OUT, paste0(name, ".png")))

# factor() with hard-coded levels fails SILENTLY when a level matches no value:
# the rows become NA and the plot loses the distinction it exists to show. An
# earlier Fig 11 shipped that way. This stops instead.
.fct <- function(x, levels, what = deparse(substitute(x))) {
  missing_lv <- setdiff(unique(as.character(x)), levels)
  if (length(missing_lv))
    stop(sprintf("%s: %d value(s) match no level -- {%s}; levels are {%s}",
                 what, length(missing_lv), paste(missing_lv, collapse = ", "),
                 paste(levels, collapse = ", ")), call. = FALSE)
  factor(x, levels = levels)
}

# Shared inputs.
CAU  <- ex("causal_cerrado_real_v2.rds")
PROF <- read_records("causal_cerrado_real_v2")$profiles
GEO  <- local({
  b <- suppressMessages(geobr::read_biomes(year = 2019, showProgress = FALSE))
  list(cerrado = b[b$name_biome == "Cerrado", ],
       brazil  = suppressMessages(geobr::read_country(year = 2020, showProgress = FALSE)))
})

FIGS <- c("fig01_overview", "fig02_area", "fig03_dag", "fig04_ode", "fig05_variograms",
          "fig06_temporal", "fig07_foundation", "fig08_active", "fig09_quantum",
          "fig10_kriging", "fig11_operator", "fig12_diffusion", "fig13_graph",
          "fig14_benchmark", "fig15_causal", "ga_graphical_abstract")
if (exists("ONLY") && length(ONLY)) FIGS <- intersect(FIGS, ONLY)
for (f in FIGS) {
  message("== ", f)
  source(file.path(ROOT, "paper", "assets", "figs", paste0(f, ".R")), local = new.env())
}
message("done -> ", OUT)
