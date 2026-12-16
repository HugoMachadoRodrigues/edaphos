# =============================================================================
# Graphical abstract (Environmental Modelling & Software): the protocol of
# Figure 1 reduced to its test, and the two results it produces -- errors that
# lie close together, and interval coverage that falls with distance from the
# training data. Every number is read from a shipped bundle or the record cache.
# Sized to be read at 13 cm wide, as the journal asks.
# =============================================================================

if (need("GraphicalAbstract")) {
B6    <- ex("benchmark_wosis_6pillar.rds")
EXTRA <- ex("interval_width_vs_extrapolation.rds")
SF    <- readRDS(file.path(ROOT, "data-raw/build/benchmark_wosis_p4_p5_p7.rds"))$spatial_folds
bp    <- readRDS(file.path(ROOT, "tools/case_cerrado/case_cerrado_bundle.rds"))$profiles
stopifnot(nrow(bp) == SF$n, nrow(bp) == B6$n_profiles)

GA_BASE <- 6.5
th <- theme_ed(GA_BASE) +
  theme(plot.title = element_text(face = "bold", size = GA_BASE + 0.5, colour = INK),
        plot.subtitle = element_text(size = GA_BASE - 0.5, colour = INK2),
        plot.margin = margin(4, 6, 4, 4))

# ---- A: the test -------------------------------------------------------------
f_test <- 3L
te <- SF$test[[f_test]]; trn <- SF$train[[f_test]]
buffered <- setdiff(which(SF$fold != f_test), trn)
pts <- data.frame(lon = bp$lon, lat = bp$lat,
                  role = ifelse(seq_len(nrow(bp)) %in% te, "test",
                         ifelse(seq_len(nrow(bp)) %in% buffered, "buffer", "train")))
pa <- ggplot(pts, aes(lon, lat)) +
  geom_point(data = pts[pts$role == "train", ], size = 0.35, colour = "#b9b9b9") +
  geom_point(data = pts[pts$role == "test", ], size = 0.45, colour = INK) +
  geom_point(data = pts[pts$role == "buffer", ], size = 1.1, shape = 4, stroke = 0.5, colour = BAD) +
  coord_quickmap() +
  labs(title = sprintf("%s profiles", format(nrow(bp), big.mark = ",")),
       subtitle = sprintf("Cerrado topsoil;\n%d spatial blocks;\n%d km buffer (\u00d7)",
                          SF$k, SF$buffer_km)) +
  annotate("text", x = min(pts$lon[pts$role == "test"]), y = max(pts$lat[pts$role == "test"]) + 1.2,
           label = "test block", hjust = 0, size = pt(GA_BASE - 1), colour = INK, fontface = "bold") +
  th + theme(axis.text = element_blank(), axis.title = element_blank(),
             axis.ticks = element_blank(), axis.line.x = element_blank(),
             panel.grid.major = element_blank())

# ---- B: error ----------------------------------------------------------------
agg <- B6$cv_aggregate; agg$id <- method_id(agg$method)
fold <- B6$cv_fold_table; fold$id <- method_id(fold$method)
stopifnot(setequal(agg$id, METHOD_ID))
lev <- rev(METHOD_SHORT[agg$id[order(agg$rmse_mean)]])
agg$lab <- factor(METHOD_SHORT[agg$id], levels = lev)
fold$lab <- factor(METHOD_SHORT[fold$id], levels = lev)
pb <- ggplot(fold, aes(rmse, lab)) +
  geom_point(aes(colour = id), size = 0.9, alpha = 0.45) +
  geom_point(data = agg, aes(rmse_mean, lab, fill = id), shape = 21, size = 2.6,
             stroke = 0.4, colour = INK) +
  scale_colour_manual(values = METHOD_COL, guide = "none") +
  scale_fill_manual(values = METHOD_COL, guide = "none") +
  labs(title = "Similar error",
       subtitle = "Log-scale RMSE: mean over\nthe 5 folds (large point)\nand each fold (small)",
       x = "RMSE", y = NULL) +
  th + theme(panel.grid.major.y = element_blank(), plot.title.position = "panel")

# ---- C: coverage by distance ---------------------------------------------------
bd <- EXTRA$by_distance
cv <- rbind(
  data.frame(id = "P7",  q = seq_len(nrow(bd)), picp = bd$picp_P7),
  data.frame(id = "P5",  q = seq_len(nrow(bd)), picp = bd$picp_P5),
  data.frame(id = "P10", q = seq_len(nrow(bd)), picp = bd$picp_P10mix))
cv$picp <- 100 * cv$picp
end <- cv[cv$q == nrow(bd), ]
end$lab <- METHOD_SHORT[end$id]
pc <- ggplot(cv, aes(q, picp, colour = id)) +
  geom_hline(yintercept = 90, linetype = 2, colour = INK3, linewidth = 0.3) +
  annotate("text", x = nrow(bd) + 0.15, y = 89.7, label = "nominal 90%", hjust = 0, vjust = 1,
           size = pt(GA_BASE - 1.5), colour = INK2) +
  geom_line(linewidth = 0.7) +
  geom_point(aes(fill = id), shape = 21, size = 2.2, stroke = 0.5, colour = PAPER) +
  geom_text(data = end, aes(label = lab), hjust = 0, nudge_x = 0.15,
            size = pt(GA_BASE - 1), colour = INK) +
  scale_colour_manual(values = METHOD_COL, guide = "none") +
  scale_fill_manual(values = METHOD_COL, guide = "none") +
  scale_x_continuous(breaks = seq_len(nrow(bd)),
                     labels = sprintf("%.0f", bd$d_km_median),
                     expand = expansion(add = c(0.25, 0.25))) +
  coord_cartesian(clip = "off") +
  labs(title = "Coverage depends on distance",
       subtitle = "Observations inside the 90%\ninterval, by quartile of distance\nto the training data",
       x = "Median distance to training data, km", y = "Coverage, %") +
  th + theme(plot.margin = margin(4, 52, 4, 4))

fig <- (pa | pb | pc) + plot_layout(widths = c(0.75, 1, 1.15))
save_fig(fig, "GraphicalAbstract", 130 * MM, 72 * MM)
}
