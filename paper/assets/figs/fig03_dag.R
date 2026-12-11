# Figure 3 -- the causal graph, the adjustment set it implies, and its test.
if (need("Fig3")) {
dag_r <- causal_cerrado_real_dag()
nice <- c(elev = "Elevation", slope = "Slope", wc_bio_01 = "Temperature",
          wc_bio_12 = "Precipitation", wc_landcover_trees = "Tree cover",
          wc_landcover_cropland = "Cropland", wc_landcover_grassland = "Grassland",
          soilgrids_clay = "Clay", soilgrids_sand = "Sand",
          soilgrids_bdod = "Bulk density", soc_topsoil_gkg = "Topsoil carbon")
# The shipped graph carries no coordinates; lay it out in pedogenetic tiers,
# relief at the top and carbon at the bottom, so every arrow points down.
lay <- rbind(
  c("elev", 3.0, 4), c("slope", 0.9, 3), c("wc_bio_01", 3.6, 3), c("wc_bio_12", 5.3, 3),
  c("soilgrids_sand", 0, 2), c("soilgrids_clay", 1.5, 2), c("wc_landcover_trees", 3.1, 2),
  c("wc_landcover_cropland", 4.5, 2), c("wc_landcover_grassland", 5.9, 2),
  c("soilgrids_bdod", 0.75, 1), c("soc_topsoil_gkg", 3.0, 0))
nd <- data.frame(name = lay[, 1], x = as.numeric(lay[, 2]), y = as.numeric(lay[, 3]))
stopifnot(setequal(nd$name, names(dagitty::coordinates(dag_r)$x)))
nd$lab <- nice[nd$name]
E <- dagitty::edges(dag_r)
ed <- data.frame(from = as.character(E$v), to = as.character(E$w))
ed <- cbind(ed, nd[match(ed$from, nd$name), c("x", "y")],
            setNames(nd[match(ed$to, nd$name), c("x", "y")], c("xend", "yend")))
# stop arrows at the node boxes: trim each end by the box half-height along y
trim <- function(x0, y0, x1, y1, r0, r1) {
  dx <- x1 - x0; dy <- y1 - y0; L <- sqrt(dx^2 + (dy * 1.6)^2)
  cbind(x0 + dx * r0 / L, y0 + dy * r0 / L, x1 - dx * r1 / L, y1 - dy * r1 / L)
}
tt <- trim(ed$x, ed$y, ed$xend, ed$yend, 0.42, 0.50)
ed$x <- tt[, 1]; ed$y <- tt[, 2]; ed$xend <- tt[, 3]; ed$yend <- tt[, 4]

expo <- "wc_landcover_trees"; outc <- "soc_topsoil_gkg"
aset <- causal_adjustment_set(dag_r, expo, outc, effect = "total")
nd$role <- "other"
nd$role[nd$name %in% aset] <- "adjust"
nd$role[nd$name == expo] <- "exposure"; nd$role[nd$name == outc] <- "outcome"
ed$kind <- ifelse(ed$from == expo & ed$to == outc, "effect",
           ifelse(ed$from %in% aset & ed$to %in% c(expo, outc), "backdoor", "other"))
FILL <- c(exposure = SEQ_BLUE[5], outcome = SOC_INK, adjust = SEQ_BLUE[2], other = WASH)
TXT  <- c(exposure = PAPER, outcome = PAPER, adjust = INK, other = INK)

pd1 <- ggplot() +
  geom_segment(data = ed[ed$kind == "other", ], aes(x, y, xend = xend, yend = yend),
               colour = "#cfcfcf", linewidth = 0.35,
               arrow = arrow(length = unit(1.3, "mm"), type = "closed")) +
  geom_segment(data = ed[ed$kind == "backdoor", ], aes(x, y, xend = xend, yend = yend),
               colour = SEQ_BLUE[4], linewidth = 0.55,
               arrow = arrow(length = unit(1.5, "mm"), type = "closed")) +
  geom_segment(data = ed[ed$kind == "effect", ], aes(x, y, xend = xend, yend = yend),
               colour = SEQ_BLUE[5], linewidth = 1.1,
               arrow = arrow(length = unit(2, "mm"), type = "closed")) +
  geom_label(data = nd, aes(x, y, label = lab, fill = role, colour = role),
             size = pt(BASE - 0.5), family = FONT, linewidth = 0,
             label.r = unit(1.2, "mm"), label.padding = unit(1.3, "mm")) +
  scale_fill_manual(values = FILL, guide = "none") +
  scale_colour_manual(values = TXT, guide = "none") +
  annotate("text", x = 6.6, y = 4.05, hjust = 1, vjust = 1, size = pt(BASE - 1),
           colour = INK2, lineheight = 1.1, family = FONT,
           label = sprintf("exposure: tree cover\noutcome: topsoil carbon\nadjust for: %s\n(the backdoor criterion)",
                           paste(tolower(nice[aset]), collapse = ", "))) +
  coord_cartesian(xlim = c(-0.45, 6.6), ylim = c(-0.3, 4.3), clip = "off") +
  labs(title = ptitle("A", "The graph is an explicit claim, and it fixes what to adjust for"),
       subtitle = "Pedogenetic graph shipped with the package. Dark arrow: the effect asked about; blue arrows: the backdoor paths the adjustment set closes") +
  theme_ed_map()

DT <- ex("paper_record_aggregates.rds")$dag_test
tests <- data.frame(id = seq_len(DT$n_tests),
                    raw = DT$pooled$estimate, sp = DT$spatial$estimate,
                    lo = DT$spatial[["2.5%"]], hi = DT$spatial[["97.5%"]],
                    rej = DT$spatial$p.value < 0.05, comp = DT$compositional)
stopifnot(sum(tests$rej) == DT$n_rejected_spatial)
tests <- tests[order(tests$sp), ]; tests$rank <- seq_len(nrow(tests))
tests$verdict <- ifelse(tests$rej, "rejected", "compatible")
pd2 <- ggplot(tests, aes(y = rank)) +
  geom_vline(xintercept = 0, colour = INK3, linewidth = 0.3) +
  geom_segment(aes(x = raw, xend = sp, yend = rank), colour = "#d4d4d4", linewidth = 0.3) +
  geom_point(aes(x = raw), shape = 21, size = 1.1, stroke = 0.3, fill = PAPER, colour = INK3) +
  geom_errorbar(aes(xmin = lo, xmax = hi, colour = verdict), width = 0, orientation = "y", linewidth = 0.35) +
  geom_point(aes(x = sp, colour = verdict), size = 1.3) +
  geom_text(data = tests[tests$comp, ], aes(x = sp, label = "clay ⟂ sand | slope: two fractions of one composition,\ndependent by construction"),
            hjust = -0.06, vjust = -0.5, size = pt(BASE - 1.5), colour = INK2, lineheight = 0.95) +
  scale_colour_manual(values = c(rejected = BAD, compatible = GOOD), name = NULL,
                      labels = c(rejected = sprintf("rejected at 5%% (%d)", DT$n_rejected_spatial),
                                 compatible = sprintf("compatible (%d)", DT$n_tests - DT$n_rejected_spatial))) +
  scale_y_continuous(breaks = NULL, expand = expansion(add = c(0.8, 0.8))) +
  scale_x_continuous(breaks = seq(-0.75, 0.5, 0.25)) +
  labs(title = ptitle("B", sprintf("The data reject %d of the %d independences the graph implies",
                                    DT$n_rejected_spatial, DT$n_tests)),
       subtitle = sprintf("Each row is one implied independence. Filled: partial correlation after every variable is residualised on a\nspatial smooth, with 95%% interval; open: the same test ignoring space (%d rejected). Zero is what the graph requires.",
                          DT$n_rejected),
       x = "Partial correlation the graph implies should be zero", y = NULL) +
  theme_ed(grid = "x") + theme(legend.position = "top", legend.justification = "left",
                               axis.line.x = element_blank())

fig <- pd1 / pd2 + plot_layout(heights = c(1.15, 1))
save_fig(fig, "Fig3", W_FULL, 190 * MM)
}
