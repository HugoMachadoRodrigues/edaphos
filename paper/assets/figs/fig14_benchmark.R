# Figure 14 -- the six-method benchmark under buffered spatial cross-validation.
if (need("Fig14")) {
B6  <- ex("benchmark_wosis_6pillar.rds")
P4V <- ex("p4_encoder_variants.rds")
agg <- B6$cv_aggregate; agg$id <- method_id(agg$method)
fold <- B6$cv_fold_table; fold$id <- method_id(fold$method)
stopifnot(setequal(agg$id, METHOD_ID), setequal(fold$id, METHOD_ID))
agg <- agg[order(agg$rmse_mean), ]
ORD <- agg$id
lev <- rev(METHOD_LAB[ORD])
agg$lab <- factor(METHOD_LAB[agg$id], levels = lev)
fold$lab <- factor(METHOD_LAB[fold$id], levels = lev)
NS <- P4V$table[P4V$table$encoder == "nosoc", ]
ns_lab <- "Foundation + forest, no carbon channel †"
lev2 <- c(lev[seq_len(which(lev == METHOD_LAB[["P4"]]) - 1)], ns_lab, lev[which(lev == METHOD_LAB[["P4"]]):length(lev)])
agg$lab2 <- factor(as.character(agg$lab), levels = lev2); fold$lab2 <- factor(as.character(fold$lab), levels = lev2)
ns <- data.frame(lab2 = factor(ns_lab, levels = lev2), rmse = NS$rmse_mean, nse = NS$nse_mean,
                 r2 = NS$r2_mean, picp = NS$picp90_mean, mpiw = NS$mpiw90_mean,
                 time = NS$elapsed_sum)
mcol <- scale_colour_manual(values = METHOD_COL, guide = "none")
mfill <- scale_fill_manual(values = METHOD_COL, guide = "none")
units <- B6$response_units

pa <- ggplot(fold, aes(rmse, lab2)) +
  geom_point(aes(colour = id), size = 0.9, alpha = 0.45) +
  geom_point(data = agg, aes(rmse_mean, lab2, fill = id), shape = 21, size = 2.6, stroke = 0.4, colour = INK) +
  geom_text(data = agg, aes(rmse_mean, lab2, label = sprintf("%.3f", rmse_mean)), vjust = -1.05,
            size = pt(BASE - 1.5), colour = INK) +
  geom_point(data = ns, aes(rmse, lab2), shape = 23, size = 2.2, stroke = 0.5, fill = PAPER,
             colour = METHOD_COL[["P4"]]) +
  geom_text(data = ns, aes(rmse, lab2, label = sprintf("%.3f", rmse)), vjust = -1.05,
            size = pt(BASE - 1.5), colour = INK) +
  mcol + mfill +
  labs(title = ptitle("A", sprintf("Four methods lie within %.3f of each other; two trail",
                                   agg$rmse_mean[4] - agg$rmse_mean[1])),
       subtitle = "Large point: mean over the 5 spatial folds;\nsmall points: each fold. Lower is better",
       x = sprintf("RMSE, %s", units), y = NULL) +
  theme_ed(grid = "x")

pb <- ggplot(fold, aes(nse, lab2)) +
  geom_vline(xintercept = 0, colour = INK3, linewidth = 0.3) +
  geom_point(aes(colour = id), size = 0.9, alpha = 0.45) +
  geom_point(data = agg, aes(nse_mean, lab2, fill = id), shape = 21, size = 2.6, stroke = 0.4, colour = INK) +
  geom_point(data = agg, aes(r2_mean, lab2), shape = 124, size = 3, colour = INK) +
  geom_point(data = ns, aes(nse, lab2), shape = 23, size = 2.2, stroke = 0.5, fill = PAPER,
             colour = METHOD_COL[["P4"]]) +
  geom_point(data = ns, aes(r2, lab2), shape = 124, size = 3, colour = INK) +
  annotate("text", x = 0, y = Inf, label = "no better than\nthe training mean", hjust = 1.05, vjust = 1.1,
           size = pt(BASE - 1.5), colour = INK2, lineheight = 0.95) +
  mcol + mfill +
  labs(title = ptitle("B", "Skill is modest, and two methods have none"),
       subtitle = "Point: skill against each fold's training mean, the null a\nmap could use. Bar: against the test fold's own mean",
       x = "Skill (Nash-Sutcliffe efficiency)", y = NULL) +
  theme_ed(grid = "x") + theme(axis.text.y = element_blank())

pc <- ggplot(agg, aes(mpiw90_mean, picp90_mean)) +
  annotate("rect", xmin = -Inf, xmax = Inf, ymin = 0.86, ymax = 0.94, fill = "#eef6ee") +
  geom_hline(yintercept = 0.90, linetype = 2, colour = INK3, linewidth = 0.3) +
  annotate("text", x = -Inf, y = 0.94, label = "within 4 points\nof nominal 90%", hjust = -0.05, vjust = 1.2, lineheight = 0.95,
           size = pt(BASE - 1.5), colour = INK2) +
  geom_point(aes(fill = id, shape = id), size = 2.6, stroke = 0.4, colour = INK) +
  geom_point(data = ns, aes(mpiw, picp), inherit.aes = FALSE, shape = 23, size = 2.2,
             stroke = 0.5, fill = PAPER, colour = METHOD_COL[["P4"]]) +
  # P10's interval is read from eight values, one draw per member; the label
  # says so, because the exact mixture covers differently (Table 15B).
  ggrepel::geom_text_repel(aes(label = ifelse(id == "P10", paste0(METHOD_SHORT[id], "\n(8 draws)"),
                                              METHOD_SHORT[id])), lineheight = 0.95, size = pt(BASE - 1), colour = INK, seed = 3,
                           box.padding = 0.7, point.padding = 0.4, min.segment.length = 0, force = 3,
                           nudge_y = ifelse(agg$id %in% c("P1", "P7"), 0.03, ifelse(agg$id %in% c("P5", "P4"), -0.035, 0)),
                           segment.colour = AXIS, segment.size = 0.25, family = FONT) +
  mfill + scale_shape_manual(values = METHOD_SHAPE, guide = "none") +
  scale_y_continuous(labels = percent_format(accuracy = 1), limits = c(0.62, 0.96)) +
  labs(title = ptitle("C", "Narrow intervals only help if coverage holds"),
       subtitle = "90% interval: how often it contains the truth, against\nits mean width. The quantum kernel is sharp and wrong",
       x = sprintf("Mean width of the 90%% interval, %s", units), y = "Coverage") +
  theme_ed(grid = "both")

pd <- ggplot(agg, aes(elapsed_sum, lab2)) +
  geom_segment(aes(x = 1, xend = elapsed_sum, yend = lab2), colour = "#dadada", linewidth = 0.5) +
  geom_point(aes(fill = id), shape = 21, size = 2.6, stroke = 0.4, colour = INK) +
  geom_text(aes(label = ifelse(elapsed_sum >= 10, sprintf("%.0f s", elapsed_sum), sprintf("%.1f s", elapsed_sum))),
            hjust = -0.35, size = pt(BASE - 1), colour = INK) +
  geom_segment(data = ns, aes(x = 1, xend = time, y = lab2, yend = lab2), colour = "#dadada",
               linewidth = 0.5, inherit.aes = FALSE) +
  geom_point(data = ns, aes(time, lab2), inherit.aes = FALSE, shape = 23, size = 2.2, stroke = 0.5,
             fill = PAPER, colour = METHOD_COL[["P4"]]) +
  geom_text(data = ns, aes(time, lab2, label = sprintf("%.0f s", time)), inherit.aes = FALSE,
            hjust = -0.35, size = pt(BASE - 1), colour = INK) +
  mfill +
  scale_x_log10(labels = label_number(accuracy = 1), expand = expansion(mult = c(0.02, 0.4))) +
  labs(title = ptitle("D", "Cost spans more than two orders of magnitude"),
       subtitle = sprintf("Total over 5 folds, one CPU. The two least accurate\nmethods cost %.0f and %.0f times the most accurate",
                          agg$elapsed_sum[agg$id == "P6"] / agg$elapsed_sum[1],
                          agg$elapsed_sum[agg$id == "P10"] / agg$elapsed_sum[1]),
       x = "Seconds (log scale)", y = NULL) +
  theme_ed(grid = "x")

fig <- (pa | pb) / (pc | pd) + plot_layout(heights = c(1, 1.05))
save_fig(fig, "Fig14", W_FULL, 150 * MM)
}
