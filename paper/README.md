# Manuscript

Submission-formatted version of the edaphos paper, prepared as a Methods paper
for *Environmental Data Science* (Cambridge University Press). A condensed,
executable version ships with the package as the vignette
`vignettes/edaphos-paper.Rmd`. The manuscript has no supplementary material:
the methods, their equations and every result are in the body of the text.

| File | What it is |
| --- | --- |
| `eds-manuscript.Rmd` | R Markdown source; every number in the text is computed at render time |
| `eds-manuscript.docx` | the rendered Word manuscript |
| `cover-letter.md`, `cover-letter.docx` | cover letter to the editor |
| `references.bib`, `cambridge-a.csl` | bibliography and the journal's author-date style (Cambridge A) |
| `figures/` | Fig1-Fig15, drawn at print size (174 mm wide), 600 dpi, `.png` for the Word build and `.tiff` for submission |
| `assets/` | figure scripts (`figures.R`, `style.R`, one file per figure in `figs/`), Word reference style, docx clean-up |
| `slides.Rmd`, `slides.pdf` | talk slides |

## Where the numbers come from

The text reads only result bundles shipped in `inst/extdata/`, so the
installed package alone reproduces every number in it. The bundles hold
aggregate results, not records: the WoSIS and SoilData profiles behind them
are third-party measurements under per-record licences, and the package does
not redistribute them (see `PROVENANCE.md`).

Numbers that used to be computed at render time from records removed on
2026-08-28 now come from `inst/extdata/paper_record_aggregates.rds`, built by
`data-raw/paper_record_aggregates.R`. That script first checks that its input
records reproduce the aggregates already shipped, so the new numbers come from
the same records as the published ones.

## Regenerate

From the repository root. Steps 1 and 2 are needed only for the figures and
for `data-raw/` scripts that read records; the manuscript text needs neither.

```sh
# 1. local record cache: data-raw/build/records/ (gitignored, never shipped).
#    Rebuild the samples in the order of data-raw/RUN-ORDER.md
#    ("Rebuilding the record-level samples"), then confirm them:
Rscript data-raw/check_record_totals.R   # expects 1,095 / 1,096 / 281 / 239

# 2. figures (Figures 1, 2, 4, 5, 6, 13 and 15 read records from that cache)
Rscript paper/assets/figures.R          # EDAPHOS_FIGS_FORCE=1 to redraw all

# 3. the order of the data-raw scripts (data-raw/RUN-ORDER.md)
Rscript tools/build_run_order.R

# 4. the manuscript
cd paper && Rscript -e 'rmarkdown::render("eds-manuscript.Rmd")'
Rscript paper/assets/clean_docx.R paper/eds-manuscript.docx   # strip bookmarks
```

The record-level samples come from one WoSIS extract (April 2026, saved by
`data-raw/case_cerrado_prepare.R` in `tools/case_cerrado/`), clipped to the
IBGE 2019 Cerrado polygon by `data-raw/cerrado_domain.R`. A fresh request can
return a different extract as WoSIS is updated; if `check_record_totals.R`
then fails, the record-level tables will not reproduce exactly, while every
number in the text still recomputes from the aggregates in `inst/extdata`.

`restore_records.R` is not the route to these samples. It reads the records
back out of the git history (the last commit before the 2026-08-28 strip),
which predates the biome clip of edaphos 2.1.0: its causal and depth samples
hold 3,077 and 1,105 profiles. It serves the bundles of edaphos 2.0.0.

**Caveat for `data-raw/` producers.** Re-running a producer writes its full
bundle, records included, into `inst/extdata/`.
`tests/testthat/test-no-third-party-data.R` fails until the records are removed
again, so a re-run cannot slip records into a release unnoticed.
