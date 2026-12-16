# =============================================================================
# Figure 1 -- the protocol at a glance.
#
# Sourced by paper/assets/figures.R. Every number on it is read
# from a shipped bundle or from the record cache; the panel of folds is drawn
# from the benchmark's own block assignment and buffer.
# =============================================================================

fig_overview <- function() {
  B6  <- ex("benchmark_wosis_6pillar.rds")
  CAU <- ex("causal_cerrado_real_v2.rds")
  PDB <- ex("piml_depth_benchmark.rds")
  SF  <- readRDS(file.path(ROOT, "data-raw/build/benchmark_wosis_p4_p5_p7.rds"))$spatial_folds
  bp  <- readRDS(file.path(ROOT, "tools/case_cerrado/case_cerrado_bundle.rds"))$profiles
  stopifnot(nrow(bp) == SF$n, nrow(bp) == B6$n_profiles)

  # ---- canvas: millimetres on the printed page ---------------------------------
  Wc <- 174; Hc <- 92
  box <- function(x0, y0, x1, y1, fill = WASH, col = NA, lw = 0.3)
    annotate("rect", xmin = x0, ymin = y0, xmax = x1, ymax = y1,
             fill = fill, colour = col, linewidth = lw)
  txt <- function(x, y, label, size = BASE, col = INK, face = "plain",
                  hjust = 0, vjust = 0.5, lh = 1.05)
    annotate("text", x = x, y = y, label = label, size = pt(size), colour = col,
             fontface = face, hjust = hjust, vjust = vjust, family = FONT,
             lineheight = lh)
  head_ <- function(x, y, n, label) list(
    annotate("point", x = x + 2.2, y = y, size = 4.2, colour = INK),
    txt(x + 2.2, y, n, size = BASE - 0.5, col = PAPER, face = "bold", hjust = 0.5),
    txt(x + 5.6, y, label, size = BASE + 0.5, face = "bold"))
  arrow_ <- function(x0, x1, y)
    annotate("segment", x = x0, xend = x1, y = y, yend = y, colour = INK3,
             linewidth = 0.45, arrow = arrow(length = unit(1.6, "mm"), type = "closed"))

  # ---- column 1: data ---------------------------------------------------------
  c1 <- 0; c1w <- 36
  col1 <- list(
    head_(c1, Hc - 4, "1", "One soil archive"),
    txt(c1, 82, "WoSIS profiles, April 2026\nextract, clipped to the IBGE\nCerrado polygon",
        size = BASE - 0.5, col = INK2, vjust = 1),
    box(c1, 64, c1 + c1w, 70), txt(c1 + 2, 67, sprintf("%s topsoil  ·  benchmark",
                                                      format(B6$n_profiles, big.mark = ",")), BASE - 0.5),
    box(c1, 56, c1 + c1w, 62), txt(c1 + 2, 59, sprintf("%s topsoil  ·  causal",
                                                      format(CAU$n_profiles, big.mark = ",")), BASE - 0.5),
    box(c1, 48, c1 + c1w, 54), txt(c1 + 2, 51, sprintf("%s multi-horizon  ·  depth",
                                                      format(PDB$n_profiles, big.mark = ",")), BASE - 0.5),
    txt(c1, 41, "Covariates", BASE - 0.5, face = "bold"),
    txt(c1, 37.5, "WorldClim 2.1 climate\nSoilGrids 2.0 texture, density\nSRTM relief\nESA WorldCover 2020 fractions",
        size = BASE - 1, col = INK2, vjust = 1))

  # ---- column 2: ten families -------------------------------------------------
  c2 <- 41; c2w <- 60
  fam <- data.frame(
    p = 1:10,
    name = c("Causal graph and backdoor adjustment", "Pedogenetic depth equation (ODE)",
             "Space-time forecast and assimilation", "Contrastive foundation encoder",
             "Active learning, quantile forest", "Simulated quantum kernel",
             "Bayesian hierarchical spatial model", "Neural operators over depth",
             "Diffusion model of map patches", "Graph attention network"),
    post = c(TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, FALSE, FALSE, FALSE),
    bench = c("P1", NA, NA, "P4", "P5", "P6", "P7", NA, NA, "P10"))
  y_top <- 79; dy <- 5.5
  fam$y <- y_top - (fam$p - 1) * dy
  xp <- c2 + c2w - 13; xb <- c2 + c2w - 3.5
  col2 <- list(
    head_(c2, Hc - 4, "2", "Ten method families"),
    txt(xp, 82.5, "common\nposterior", BASE - 1.5, INK2, hjust = 0.5, vjust = 0, lh = 0.95),
    txt(xb, 82.5, "bench-\nmark", BASE - 1.5, INK2, hjust = 0.5, vjust = 0, lh = 0.95),
    annotate("rect", xmin = c2, xmax = c2 + c2w, ymin = fam$y - dy / 2 + 0.4,
             ymax = fam$y + dy / 2 - 0.4, fill = ifelse(fam$p %% 2 == 1, WASH, PAPER), colour = NA),
    txt(c2 + 1.5, fam$y, fam$p, BASE - 0.5, INK2, face = "bold"),
    txt(c2 + 5.5, fam$y, fam$name, BASE - 0.5),
    annotate("point", x = xp, y = fam$y, size = 2.1, shape = 21, stroke = 0.45,
             colour = INK, fill = ifelse(fam$post, INK, PAPER)),
    annotate("point", x = xb, y = fam$y[!is.na(fam$bench)],
             size = 2.6, shape = 21, stroke = 0.3, colour = PAPER,
             fill = METHOD_COL[fam$bench[!is.na(fam$bench)]]),
    annotate("segment", x = xb - 1, xend = xb + 1, y = fam$y[is.na(fam$bench)],
             yend = fam$y[is.na(fam$bench)], colour = AXIS, linewidth = 0.4),
    txt(c2, fam$y[10] - 4.2,
        sprintf("%d convert to one predictive-posterior class; %d enter the benchmark,\nthe graph network through an interval built for the comparison.",
                sum(fam$post), sum(!is.na(fam$bench))),
        BASE - 1.5, INK2, vjust = 1))

  # ---- column 3: common currency ----------------------------------------------
  c3 <- 108; c3w <- 28
  set.seed(4)
  dens <- do.call(rbind, lapply(1:4, function(k) {
    m <- c(0.8, 1.6, 1.1, 2.1)[k]; s <- c(0.25, 0.45, 0.3, 0.6)[k]
    x <- seq(0, 3.4, length.out = 80)
    data.frame(k = k, x = x, y = dnorm(x, m, s) / dnorm(m, m, s))
  }))
  dens$X <- c3 + 2 + dens$x / 3.4 * (c3w - 4)
  dens$Y <- 48 + (dens$k - 1) * 5.2 + dens$y * 4.2
  col3 <- list(
    head_(c3, Hc - 4, "3", "One currency"),
    txt(c3, 82, "Every method returns\ndraws from a predictive\ndistribution at each site",
        BASE - 0.5, INK2, vjust = 1),
    box(c3, 45.5, c3 + c3w, 70, fill = PAPER, col = AXIS),
    geom_polygon(data = dens, aes(X, Y, group = k), fill = alpha(SEQ_BLUE[3], 0.35),
                 colour = SEQ_BLUE[5], linewidth = 0.3, inherit.aes = FALSE),
    txt(c3 + c3w / 2, 42.5, "S draws × n sites", BASE - 1, INK2, hjust = 0.5),
    txt(c3, 36, "edaphos_posterior", BASE - 0.5, face = "bold"),
    txt(c3, 32.5, "as_edaphos_posterior()\nmean, quantiles, intervals\nand scores from one object",
        BASE - 1, INK2, vjust = 1))

  # ---- column 4: evaluation, drawn from the benchmark's own folds -------------
  c4 <- 142; c4w <- Wc - c4
  f_test <- 3L
  te <- SF$test[[f_test]]; trn <- SF$train[[f_test]]
  buffered <- setdiff(which(SF$fold != f_test), trn)
  pts <- data.frame(lon = bp$lon, lat = bp$lat,
                    role = ifelse(seq_len(nrow(bp)) %in% te, "test",
                           ifelse(seq_len(nrow(bp)) %in% buffered, "buffer", "train")))
  # map the lon/lat box into a square on the canvas
  bx <- range(pts$lon); by <- range(pts$lat)
  sc <- min((c4w - 2) / diff(bx), 24 / diff(by))
  pts$X <- c4 + 1 + (pts$lon - bx[1]) * sc
  pts$Y <- 46 + (pts$lat - by[1]) * sc
  col4 <- list(
    head_(c4, Hc - 4, "4", "One test"),
    txt(c4, 82, sprintf("%d spatial blocks; training\nrows within %d km of a\ntest row are dropped", SF$k, SF$buffer_km),
        BASE - 0.5, INK2, vjust = 1),
    geom_point(data = pts[pts$role == "train", ], aes(X, Y), size = 0.25,
               colour = "#b9b9b9", inherit.aes = FALSE),
    geom_point(data = pts[pts$role == "test", ], aes(X, Y), size = 0.35,
               colour = INK, inherit.aes = FALSE),
    geom_point(data = pts[pts$role == "buffer", ], aes(X, Y), size = 0.9, shape = 4,
               stroke = 0.45, colour = BAD, inherit.aes = FALSE),
    txt(c4, 42.5, "test block", BASE - 1.5, INK, face = "bold"),
    txt(c4 + 13, 42.5, sprintf("dropped (%d)", length(buffered)), BASE - 1.5, BAD, face = "bold"),
    txt(c4, 36, "Scored on", BASE - 0.5, face = "bold"),
    txt(c4, 32.5, paste("accuracy", "skill", "coverage", "sharpness", "proper score",
                      "cost", sep = "\n"), BASE - 1, INK2, vjust = 1, lh = 1.15),
    txt(c4 + 15, 32.5, paste("RMSE", "NSE, two nulls", "90% interval", "interval width",
                           "CRPS", "seconds", sep = "\n"), BASE - 1, INK, vjust = 1, lh = 1.15))

  # ---- bottom band: provenance ------------------------------------------------
  band <- list(
    box(0, 1, Wc, 10, fill = WASH),
    txt(3, 5.5, "The tables and reported results are computed from result bundles shipped with the package. Each bundle records the script and\npackage version that built it, and a test fails if that script has changed since.",
        BASE - 0.5, INK, vjust = 0.5))

  ggplot() +
    col1 + col2 + col3 + col4 + band +
    arrow_(c1 + c1w + 1, c2 - 1.5, 59) +
    arrow_(c2 + c2w + 1, c3 - 1.5, 58) +
    arrow_(c3 + c3w + 1, c4 - 1.5, 58) +
    coord_fixed(xlim = c(0, Wc), ylim = c(0, Hc), expand = FALSE, clip = "off") +
    theme_void(base_family = FONT) +
    theme(plot.margin = margin(2, 2, 2, 2), plot.background = element_rect(fill = PAPER, colour = NA))
}

if (need("Fig1")) save_fig(fig_overview(), "Fig1", W_FULL, 92 * MM)
