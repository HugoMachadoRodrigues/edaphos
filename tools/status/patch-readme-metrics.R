#!/usr/bin/env Rscript
# ---------------------------------------------------------------------------
# tools/status/patch-readme-metrics.R -- rewrite README.md's measurable claims
#
# README.md carries live claims about the package: a test-count badge, a
# vignette-count badge, and a "Testing and continuous integration" section
# stating a check result.  All of them were typed by hand and all of them were
# wrong (the badge said 1345, the section said "109+ ... on v1.7.0").
#
# This script rewrites exactly those spans from tools/status/facts.json.  It
# touches nothing else in the README and fails loudly if an anchor it expects
# has moved, rather than silently doing nothing.
#
#   Rscript tools/status/facts.R
#   Rscript tools/status/patch-readme-metrics.R
# ---------------------------------------------------------------------------

root <- normalizePath(file.path(dirname(sub("^--file=", "", grep("^--file=",
          commandArgs(FALSE), value = TRUE)[1])), "..", ".."), mustWork = TRUE)
setwd(root)

facts <- jsonlite::fromJSON("tools/status/facts.json", simplifyVector = TRUE)
tr <- facts$tests_run
ck <- facts$check
if (is.null(tr$passed) || is.na(tr$passed))
  stop("facts.json has no test run. Run Rscript tools/status/facts.R first.",
       call. = FALSE)

readme <- readLines("README.md", warn = FALSE, encoding = "UTF-8")
Encoding(readme) <- "UTF-8"
changed <- character()

# Returns the line index and its new text; the caller applies it, so the
# function does not assign into the calling environment.
replace_one <- function(readme, pattern, value, what) {
  i <- grep(pattern, readme, perl = TRUE)
  if (length(i) != 1L)
    stop(sprintf("expected exactly 1 match for %s, found %d", what, length(i)),
         call. = FALSE)
  new <- sub(pattern, value, readme[i], perl = TRUE)
  list(i = i, new = new,
       note = if (!identical(readme[i], new)) sprintf("README.md:%d  %s", i, what))
}
apply_one <- function(r) {
  readme[r$i] <- r$new
  readme
}

# --- badges ----------------------------------------------------------------
r <- replace_one(readme, "(?<=badge/tests-)[0-9]+(?=%20pass)",
                 format(tr$passed, scientific = FALSE), "tests badge")
readme <- apply_one(r); changed <- c(changed, r$note)
# The version badge read 3.10.0 -- ten minor versions behind DESCRIPTION -- and
# linked to releases/tag/v3.10.0. Take the number from DESCRIPTION, and note
# that the LINK must stay on /releases rather than /releases/tag/vX: the
# DESCRIPTION version is routinely ahead of any tag (last tag here is
# git$last_tag), so a per-tag link is a 404 waiting to happen.
# The badge may carry a status suffix -- "0.9.0--dev" -- which says more than
# the bare version and should not be erased to satisfy a regex. Match the
# numeric part wherever it sits and leave any suffix alone.
r <- replace_one(readme,
                 "(?<=badge/version-)[0-9]+[.][0-9]+[.][0-9]+(?=(--[a-z]+)?-informational)",
                 facts$description$version, "version badge")
readme <- apply_one(r); changed <- c(changed, r$note)
r <- replace_one(readme, "(?<=badge/vignettes-)[0-9]+(?=-)",
                 format(facts$docs$vignette_count, scientific = FALSE),
                 "vignettes badge")
readme <- apply_one(r); changed <- c(changed, r$note)

# --- the Testing and CI section --------------------------------------------
start <- grep("^## Testing and continuous integration\\s*$", readme)
if (length(start) != 1L)
  stop("could not locate a unique '## Testing and continuous integration' heading",
       call. = FALSE)
# the section runs to the next horizontal rule
rest  <- readme[(start + 1L):length(readme)]
stop_rel <- which(trimws(rest) == "---")[1]
if (is.na(stop_rel)) stop("no '---' terminator after the testing section",
                          call. = FALSE)
end <- start + stop_rel - 1L

miss <- facts$dependencies$suggests_missing
gates <- facts$tests_static$gate_counts
gated <- if (NROW(gates)) gates$dependency[gates$gate_sites > 0] else character()

section <- c(
  "",
  sprintf(paste0("- **%s passing expectations** across %s `test_that` blocks in ",
                 "%s test files (`testthat`), measured on %s, R %s. %s; ",
                 "every skip is an explicit `skip_if_not_installed()` gate."),
          format(tr$passed, big.mark = " "),
          format(facts$tests_static$test_that_blocks, big.mark = " "),
          format(tr$files, big.mark = " "),
          facts$environment$platform, facts$environment$r_version,
          # The skip count is down to 1 on this machine, so the sentence has to
          # agree with the number it is given rather than assume a plural.
          if (identical(as.integer(tr$skipped), 0L))
            "Nothing is skipped here"
          else if (identical(as.integer(tr$skipped), 1L))
            "One expectation is skipped here, because its optional dependency is absent"
          else sprintf(paste("%s expectations are skipped here, because their",
                             "optional dependencies are absent"),
                       format(tr$skipped, big.mark = " "))),
  sprintf("- **Gated dependencies:** %s.",
          if (length(gated)) paste0("`", gated, "`", collapse = ", ") else "none"),
  sprintf(paste0("- **`R CMD check --as-cran`:** `%s` at commit `%s`. ",
                 "The per-item breakdown, including which items are package ",
                 "defects and which are artefacts of the checking machine, is ",
                 "in [`cran-comments.md`](https://github.com/HugoMachadoRodrigues/edaphos/blob/main/cran-comments.md); the log itself is ",
                 "committed at [`tools/status/check.log`](https://github.com/HugoMachadoRodrigues/edaphos/blob/main/tools/status/check.log)."),
          if (length(ck$status_line)) sub("^Status:\\s*", "", ck$status_line[1])
            else "not measured",
          facts$git$head_sha_short),
  paste0("- **CI:** GitHub Actions matrix on ",
         paste0("`", vapply(facts$ci$matrix_legs, function(leg) {
                  os <- trimws(sub("^.*\\{os:\\s*([^,}]+).*$", "\\1", leg))
                  r  <- trimws(gsub("'", "", sub("^.*r:\\s*([^,}]+).*$", "\\1", leg)))
                  if (identical(os, r)) os else paste0(os, " / R ", r)
                }, character(1)), "`", collapse = ", "),
         # MEASURED, NOT ASSERTED. This sentence used to state as a constant
         # that libtorch is never installed on any leg, and it kept saying so
         # after a libtorch leg was added -- a false claim regenerated on
         # every run. It now counts the legs that carry `torch: true`.
         local({
           n <- facts$ci$n_torch_legs %||% 0L
           if (n > 0L)
             paste0(". ", n, " of these ", length(facts$ci$matrix_legs),
                    if (n == 1L) " legs installs" else " legs install",
                    " libtorch, so the torch-gated tests execute",
                    " in CI rather than skipping.")
           else
             paste0(". No leg installs libtorch, so the torch-gated tests do",
                    " not execute in CI.")
         })),
  "- These figures are generated by `tools/status/patch-readme-metrics.R`",
  "  from a real test run and a real check log. Do not edit them by hand.",
  ""
)

readme <- c(readme[seq_len(start)], section, readme[(end):length(readme)])
changed <- c(changed, sprintf("README.md:%d  Testing and CI section (%d lines)",
                              start, length(section)))

con <- file("README.md", open = "w", encoding = "UTF-8")
writeLines(readme, con)
close(con)

cat("patched README.md:\n")
cat(paste0("  ", changed, collapse = "\n"), "\n")

# ---------------------------------------------------------------------------
# The `inst/extdata` inventory table's Size column.
#
# WHY IT IS PATCHED RATHER THAN LEFT ALONE. Ten of its sixteen rows were wrong
# by more than a third, and in two distinct ways. Some were STALE -- 
# causal_cerrado_real.rds is listed at ~2 MB and is 62 KB, because the bundle
# was regenerated and the row was not. Others were NEVER TRUE:
# cerrado_abstracts.jsonl has been byte-identical since the single commit that
# added it and has never been the ~40 KB claimed, so that figure was not
# measured and then outdated -- it was invented.
#
# Only the Size column is generated. The description and the "Used by" column
# are editorial judgements and stay hand-written; a file's size is a
# measurement and has no business being typed.
#
# Files present in inst/extdata but absent from the table are reported, not
# added: what a bundle is FOR cannot be derived, and a row with an empty
# description would be worse than an honest omission.
# ---------------------------------------------------------------------------

inv_hdr <- grep("^\\| File\\s+\\|\\s+Size\\s+\\|", readme)
if (length(inv_hdr) == 1L) {
  i <- inv_hdr + 2L                       # skip the |:---| rule
  listed <- character(0)
  n_fix <- 0L
  while (i <= length(readme) && grepl("^\\| `", readme[i])) {
    cells <- strsplit(readme[i], "\\|", perl = TRUE)[[1]]
    nm <- gsub("`| ", "", cells[2])
    listed <- c(listed, nm)
    p <- file.path("inst", "extdata", nm)
    if (file.exists(p)) {
      b <- file.size(p)
      sz <- if (b >= 1048576) sprintf("~%.1f MB", b / 1048576) else
            sprintf("~%.0f KB", b / 1024)
      # Keep the column's right-alignment width so the table stays readable
      # in raw markdown.
      w <- nchar(cells[3])
      if (trimws(cells[3]) != sz) n_fix <- n_fix + 1L
      cells[3] <- formatC(paste0(sz, " "), width = w, flag = " ")
      # strsplit() drops the trailing empty field, so the row's closing "|"
      # has to be put back or every patched row loses its last cell border.
      readme[i] <- paste0(paste(cells, collapse = "|"), "|")
    }
    i <- i + 1L
  }
  missing_rows <- setdiff(list.files("inst/extdata"), listed)
  cat(sprintf("  README.md:%d  extdata inventory (%d of %d sizes corrected)\n",
              inv_hdr, n_fix, length(listed)))
  if (length(missing_rows))
    cat(sprintf("  NOTE: %d bundles in inst/extdata are not in the table: %s\n",
                length(missing_rows), paste(missing_rows, collapse = ", ")))
  writeLines(readme, "README.md")
}
