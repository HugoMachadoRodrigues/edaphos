# =============================================================================
# paper/assets/style.R -- one visual system for every figure of the paper.
#
# Sourced by paper/assets/figures.R. Nothing here reads data.
#
# Rules the figures follow (see the comments next to each object):
#   * Figures are drawn at their printed size (full width 174 mm, single
#     column 84 mm), so 7 pt text in R is 7 pt on the page.
#   * A method keeps one colour in every figure (METHOD_COL). The six hues
#     pass the colour-vision check for adjacent pairs; no six hues pass it for
#     all pairs, so wherever methods share a plotting space (scatter, lines)
#     each one is also labelled directly and drawn with its own shape.
#   * Magnitude uses one hue, light to dark (SEQ_SOC for carbon, SEQ_BLUE
#     otherwise); polarity uses blue/red around a grey midpoint (DIV).
#   * "Passes / fails" is a status, not a series: STATUS colours, always with
#     a word next to them, never colour alone.
#   * Text is ink, never the series colour.
# =============================================================================

suppressPackageStartupMessages({
  library(ggplot2); library(patchwork); library(scales)
})

# ---- size ---------------------------------------------------------------------
MM <- 1 / 25.4
W_FULL   <- 174 * MM          # Cambridge full text width
W_SINGLE <- 84 * MM
BASE     <- 7                 # pt, body text in figures
FONT     <- "Helvetica"

# ---- ink and chrome -----------------------------------------------------------
INK   <- "#191919"            # primary text
INK2  <- "#5c5c5c"            # secondary text: axes, subtitles, legends
INK3  <- "#8c8c8c"            # tertiary: reference annotations
GRID  <- "#ebebeb"
AXIS  <- "#c2c2c2"
PAPER <- "#ffffff"
WASH  <- "#f4f1ec"            # neutral fill for areas (the biome, boxes)

# ---- methods: one colour per method, in every figure ---------------------------
# Order validated (adjacent pairs, light surface): blue, orange, aqua, yellow,
# magenta, violet -- worst adjacent CVD dE 11.8, normal-vision dE 20.5.
# The order is the benchmark's RMSE order, so neighbouring bars and legend
# entries are always a validated pair.
METHOD_ID <- c("P1", "P5", "P4", "P7", "P6", "P10")
METHOD_COL <- c(P1 = "#257de0", P5 = "#f47230", P4 = "#00b894",
                P7 = "#f2a600", P6 = "#ee7fac", P10 = "#6a4ce2")
METHOD_SHAPE <- c(P1 = 21, P5 = 22, P4 = 23, P7 = 24, P6 = 25, P10 = 21)
METHOD_LAB <- c(P1  = "Least squares on graph parents",
                P5  = "Quantile forest",
                P4  = "Foundation embeddings + forest",
                P7  = "Bayesian spatial",
                P6  = "Quantum kernel",
                P10 = "Graph attention")
METHOD_SHORT <- c(P1 = "Least squares", P5 = "Quantile forest",
                  P4 = "Foundation + forest", P7 = "Bayesian spatial",
                  P6 = "Quantum kernel", P10 = "Graph attention")
method_id <- function(x) sub(" .*", "", x)      # "P4 Foundation ..." -> "P4"

# ---- status (fixed, never a series) --------------------------------------------
GOOD <- "#0a8f20"             # passes / interval excludes zero
BAD  <- "#d23b3c"             # fails / interval covers zero
WARN <- "#e0a100"

# ---- carbon and other magnitudes ------------------------------------------------
# Soil carbon: one warm hue, pale sand to dark humus. Monotone in lightness.
SEQ_SOC  <- c("#f7ead6", "#ecc99a", "#d99a5b", "#b5652e", "#7d3f17", "#3f1f0a")
SEQ_BLUE <- c("#e3eefc", "#b6d5f8", "#6aabf1", "#257de0", "#1757ac", "#0e3d7e")
SOC_INK  <- "#5a3212"         # a single carbon line or point
DIV      <- c("#1757ac", "#6aabf1", "#ededed", "#f08a7a", "#b3261e")

# ---- theme ---------------------------------------------------------------------
theme_ed <- function(base = BASE, grid = "y") {
  t <- theme_minimal(base_size = base, base_family = FONT) +
    theme(
      text              = element_text(colour = INK),
      plot.title        = element_text(face = "bold", size = base + 1,
                                       margin = margin(b = 2)),
      plot.subtitle     = element_text(colour = INK2, size = base - 0.5,
                                       lineheight = 1.1, margin = margin(b = 5)),
      plot.title.position = "plot",
      plot.caption.position = "plot",
      plot.caption      = element_text(colour = INK3, size = base - 1.5, hjust = 0),
      plot.margin       = margin(4, 6, 4, 4),
      axis.title        = element_text(colour = INK2, size = base - 0.5),
      axis.text         = element_text(colour = INK2, size = base - 1),
      axis.line.x       = element_line(colour = AXIS, linewidth = 0.3),
      axis.ticks        = element_line(colour = AXIS, linewidth = 0.3),
      axis.ticks.length = unit(1.5, "pt"),
      panel.grid.minor  = element_blank(),
      panel.grid.major  = element_line(colour = GRID, linewidth = 0.25),
      legend.title      = element_text(colour = INK2, size = base - 0.5),
      legend.text       = element_text(colour = INK2, size = base - 1),
      legend.key.size   = unit(8, "pt"),
      legend.margin     = margin(0, 0, 0, 0),
      legend.box.spacing = unit(3, "pt"),
      strip.text        = element_text(face = "bold", colour = INK, size = base - 0.5,
                                       hjust = 0, margin = margin(b = 2)),
      panel.spacing     = unit(6, "pt")
    )
  if (grid == "y") t <- t + theme(panel.grid.major.x = element_blank())
  if (grid == "x") t <- t + theme(panel.grid.major.y = element_blank())
  if (grid == "none") t <- t + theme(panel.grid.major = element_blank())
  t
}
theme_ed_map <- function(base = BASE) {
  theme_ed(base, grid = "none") +
    theme(axis.text = element_blank(), axis.title = element_blank(),
          axis.ticks = element_blank(), axis.line.x = element_blank())
}

# A panel title carries the finding; the letter is set apart so the caption can
# refer to it.
ptitle <- function(letter, finding) paste0(letter, "   ", finding)

# ---- output --------------------------------------------------------------------
# PNG for the Word build, TIFF (LZW) for the journal, both at 600 dpi, drawn
# by ragg so the system Helvetica is used and text is not resampled.
save_fig <- function(p, name, w = W_FULL, h, out = OUT) {
  ggsave(file.path(out, paste0(name, ".png")), p, width = w, height = h,
         dpi = 600, bg = PAPER, device = ragg::agg_png)
  ggsave(file.path(out, paste0(name, ".tiff")), p, width = w, height = h,
         dpi = 600, bg = PAPER, device = ragg::agg_tiff, compression = "lzw")
  message(sprintf("  %-6s %5.0f x %3.0f mm", name, w / MM, h / MM))
}

# geom_text size is in mm; this converts points.
pt <- function(x) x / .pt
