# =============================================================================
# paper/assets/tables.R -- one table style for the manuscript.
#
# Sourced by eds-manuscript.Rmd. tab() takes the same data frame and `align`
# string the manuscript used to pass to knitr::kable(), and returns a flextable
# in a single house style: booktabs rules, 9 pt Times New Roman to match the
# body text, a bold header, numbers right-aligned, the table fitted to the text
# width. It formats; it never computes. Every value still arrives as a column
# of the data frame the chunk built from a bundle.
#
# Optional arguments:
#   groups  a named integer vector of header spans, e.g. c(" " = 1,
#           "Accuracy" = 3, "Uncertainty" = 3): adds a grouped header row
#   best    a named list col = "min" | "max" | target value: bolds the best
#           entry in that column (the column may hold formatted strings)
#   code    columns set in a monospace face (function names)
#   notes   character vector of footnotes, set under the bottom rule
# =============================================================================
suppressPackageStartupMessages(library(flextable))

TAB_FONT <- "Times New Roman"
TAB_CODE <- "Consolas"
TAB_SIZE <- 9
TAB_WIDTH <- 6.3   # inches of text width in the reference document

.num <- function(v) suppressWarnings(as.numeric(gsub("[^0-9eE.+-]", "", sub("^[−–]", "-", v))))

tab <- function(x, align = NULL, row.names = FALSE, groups = NULL, best = NULL,
                code = NULL, notes = NULL, widths = NULL, ...) {
  x <- as.data.frame(x, check.names = FALSE, stringsAsFactors = FALSE)
  if (isTRUE(row.names)) x <- cbind(` ` = rownames(x), x)
  rownames(x) <- NULL
  shown <- names(x)
  names(x) <- make.unique(ifelse(nzchar(names(x)), names(x), " "))
  ft <- flextable(x)
  # repeated labels under a grouped header (P7 | P5 | P10 three times) keep
  # their printed name; only the internal keys are made unique
  ft <- set_header_labels(ft, values = stats::setNames(as.list(trimws(shown)), names(x)))
  ft <- theme_booktabs(ft)
  ft <- font(ft, fontname = TAB_FONT, part = "all")
  ft <- fontsize(ft, size = TAB_SIZE, part = "all")
  ft <- bold(ft, part = "header")
  ft <- padding(ft, padding.top = 1.5, padding.bottom = 1.5, padding.left = 3,
                padding.right = 3, part = "all")
  if (!is.null(align)) {
    a <- strsplit(align, "")[[1]]
    a <- rep_len(a, ncol(x))
    for (j in seq_len(ncol(x)))
      ft <- align(ft, j = j, align = c(l = "left", r = "right", c = "center")[a[j]], part = "all")
  }
  if (!is.null(code))
    ft <- font(ft, j = code, fontname = TAB_CODE, part = "body")
  if (!is.null(best)) for (col in names(best)) {
    v <- .num(x[[col]]); rule <- best[[col]]
    i <- if (identical(rule, "min")) which(v == min(v, na.rm = TRUE)) else
         if (identical(rule, "max")) which(v == max(v, na.rm = TRUE)) else {
           d <- abs(v - as.numeric(rule)); which(d == min(d, na.rm = TRUE)) }
    if (length(i)) ft <- bold(ft, i = i, j = col, part = "body")
  }
  if (!is.null(groups)) {
    stopifnot(sum(groups) == ncol(x))
    ft <- add_header_row(ft, values = names(groups), colwidths = unname(groups), top = TRUE)
    ft <- align(ft, i = 1, align = "center", part = "header")
    ft <- font(ft, fontname = TAB_FONT, part = "header")
    ft <- fontsize(ft, size = TAB_SIZE, part = "header")
    ft <- bold(ft, i = 1, part = "header")
    ft <- hline(ft, i = 1, j = which(nzchar(trimws(rep(names(groups), groups)))),
                border = officer::fp_border(width = 0.5), part = "header")
    ft <- fix_border_issues(ft)
  }
  if (length(notes)) {
    ft <- add_footer_lines(ft, values = notes)
    ft <- font(ft, fontname = TAB_FONT, part = "footer")
    ft <- fontsize(ft, size = TAB_SIZE - 1, part = "footer")
    ft <- italic(ft, part = "footer")
  }
  ft <- valign(ft, valign = "top", part = "body")
  # Fixed column widths, so Word and LibreOffice lay the table out alike: the
  # natural width of each column, shrunk to the text width if it overflows,
  # with the shrink taken from the widest columns first.
  if (is.null(widths)) {
    # body and the bottom header row only: spanning group labels and footnotes
    # would otherwise widen the first column
    w <- pmax(dim_pretty(ft, part = "body")$widths,
              dim_pretty(delete_rows(ft, i = seq_len(max(0, nrow_part(ft, "header") - 1)), part = "header"),
                         part = "header")$widths)
    if (sum(w) > TAB_WIDTH) {
      cap <- uniroot(function(k) sum(pmin(w, k)) - TAB_WIDTH, c(0, max(w)))$root
      w <- pmin(w, cap)
    }
  } else w <- widths * TAB_WIDTH / sum(widths)
  ft <- width(ft, width = w)
  set_table_properties(ft, layout = "fixed")
}
