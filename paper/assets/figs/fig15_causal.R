# Figure 15 -- what backdoor adjustment does to four associations, and how robust they are.
if (need("Fig15")) {
prof <- PROF
e <- CAU$effects
lab <- c(wc_bio_12 = "Precipitation", wc_bio_01 = "Temperature",
         wc_landcover_trees = "Tree cover", soilgrids_clay = "Clay")
e$lab <- lab[e$exposure]
sdv <- c(wc_bio_12 = sd(prof$map), wc_bio_01 = sd(prof$mat),
         wc_landcover_trees = sd(prof$trees), soilgrids_clay = sd(prof$clay))
e$s <- sdv[e$exposure]
e$b_n <- e$beta_naive * e$s; e$b_a <- e$beta_adj * e$s; e$lo <- e$ci_lo * e$s; e$hi <- e$ci_hi * e$s
e$verdict <- ifelse(e$signif, "interval excludes zero", "interval covers zero")
e <- e[order(e$b_a), ]; e$lab <- factor(e$lab, levels = e$lab)
e$adj <- sprintf("adjusted for %s", vapply(strsplit(e$adjustment, ",\\s*"), function(v)
  paste(tolower(c(lab, slope = "Slope")[v]), collapse = " and "), ""))
pf <- ggplot(e, aes(y = lab)) +
  geom_vline(xintercept = 0, colour = INK3, linewidth = 0.3) +
  geom_errorbar(aes(xmin = lo, xmax = hi, colour = verdict), width = 0, orientation = "y", linewidth = 0.6) +
  geom_segment(aes(x = b_n, xend = b_a, yend = lab), colour = INK2, linewidth = 0.35,
               position = position_nudge(y = 0.22),
               arrow = arrow(length = unit(1.3, "mm"), type = "closed")) +
  geom_point(aes(x = b_n), shape = 21, size = 1.6, stroke = 0.4, fill = PAPER, colour = INK2,
             position = position_nudge(y = 0.22)) +
  geom_point(aes(x = b_a, colour = verdict), size = 2.2) +
  geom_text(aes(x = -Inf, label = adj), hjust = -0.02, vjust = 2.1, size = pt(BASE - 1.5), colour = INK2) +
  scale_colour_manual(values = c("interval excludes zero" = GOOD, "interval covers zero" = BAD), name = NULL) +
  labs(title = ptitle("A", "Precipitation and clay keep a positive association after adjustment"),
       subtitle = "Open point → filled point: unadjusted → adjusted for the set the graph implies; line: 95% spatial block-bootstrap interval.\nEffects per one standard deviation of each exposure, so the rows are comparable",
       x = "Change in topsoil carbon (g/kg) per standard deviation of the exposure", y = NULL) +
  theme_ed(grid = "x") + theme(legend.position = "top", legend.justification = "left",
                               axis.text.y = element_text(colour = INK, size = BASE - 0.5))
rv <- e; rv$lab <- factor(as.character(rv$lab), levels = levels(e$lab))
pr <- ggplot(rv, aes(RV, lab)) +
  geom_col(fill = SEQ_BLUE[4], width = 0.55) +
  geom_text(aes(label = percent(RV, accuracy = 0.1)), hjust = -0.2, size = pt(BASE - 1), colour = INK) +
  scale_x_continuous(labels = percent_format(accuracy = 1), expand = expansion(mult = c(0, 0.2))) +
  labs(title = ptitle("B", "How strong would a hidden confounder have to be?"),
       subtitle = "Robustness value: the share of residual variance an unmeasured confounder would have to explain in both the exposure\nand carbon to remove the adjusted estimate. Clay's survives the most; tree cover's almost none",
       x = "Robustness value", y = NULL) +
  theme_ed(grid = "x") + theme(axis.text.y = element_text(colour = INK, size = BASE - 0.5))
save_fig(pf / pr + plot_layout(heights = c(1.35, 1)), "Fig15", W_FULL, 120 * MM)
}
