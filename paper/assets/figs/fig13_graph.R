# Figure 13 -- Pillar 10: profiles as nodes of a co-location graph.
if (need("Fig13")) {
set.seed(11)
gd <- PROF[sample(nrow(PROF), 320), ]
G <- gnn_build_graph(gd, k = 8L, feature_cols = c("mat", "map", "clay", "elev"))
ei <- G$edge_index
# The edge index carries one self-loop per node (attention attends to itself)
# plus k directed neighbour links; plot and count the neighbour links only.
keep <- ei[, 1] != ei[, 2]
ei <- ei[keep, , drop = FALSE]
stopifnot(all(table(ei[, 1]) == 8L))
recip <- mean(paste(ei[, 2], ei[, 1]) %in% paste(ei[, 1], ei[, 2]))
edges <- data.frame(x = gd$lon[ei[, 1]], y = gd$lat[ei[, 1]], xend = gd$lon[ei[, 2]],
                    yend = gd$lat[ei[, 2]], w = G$edge_weight[keep])
COL <- METHOD_COL[["P10"]]
p10a <- ggplot() +
  geom_sf(data = GEO$cerrado, fill = WASH, colour = "#b9a58c", linewidth = 0.3) +
  geom_segment(data = edges, aes(x, y, xend = xend, yend = yend, alpha = w), colour = COL, linewidth = 0.2) +
  geom_point(data = gd, aes(lon, lat, fill = soc), shape = 21, size = 1.1, stroke = 0.15, colour = PAPER) +
  scale_alpha_continuous(range = c(0.12, 0.75), guide = "none") +
  scale_fill_gradientn(colours = SEQ_SOC[-1], trans = "log10", breaks = c(5, 10, 20, 50, 100),
                       name = "Topsoil C\n(g/kg)",
                       guide = guide_colourbar(barheight = unit(22, "mm"), barwidth = unit(2.2, "mm"))) +
  coord_sf(xlim = c(-60, -41), ylim = c(-24, -2), expand = FALSE) +
  labs(title = ptitle("A", "Each profile is linked to its eight nearest, as in the benchmark"),
       subtitle = sprintf("%d profiles, %s directed links (%.0f%% reciprocal);\nopacity is the inverse-distance edge weight",
                          nrow(gd), format(nrow(ei), big.mark = ","), 100 * recip)) +
  theme_ed_map() + theme(legend.position = "right")
deg <- as.vector(table(factor(ei[, 2], levels = seq_len(nrow(gd)))))
elen <- vapply(seq_len(nrow(edges)), function(i)
  edaphos:::.gc_km(cbind(edges$x[i], edges$y[i]), cbind(edges$xend[i], edges$yend[i]))[1, 1], numeric(1))
hb <- function(v, title, sub, xl) ggplot(data.frame(v = v), aes(v)) +
  geom_histogram(bins = 30, fill = COL, colour = PAPER, linewidth = 0.15) +
  scale_y_continuous(expand = expansion(mult = c(0, 0.06))) +
  labs(title = title, subtitle = sub, x = xl, y = "Count") + theme_ed()
p10b <- hb(deg, ptitle("B", sprintf("Each profile sends eight links but receives %d to %d", min(deg), max(deg))),
           "Isolated profiles are few others' nearest neighbour;\nclustered ones are listed by many",
           "Profiles that list this one among their eight nearest")
p10c <- hb(elen, ptitle("C", "Most links are short; a few are long"),
           sprintf("median %.0f km; the longest %.0f km cross\nsparsely surveyed ground", median(elen), max(elen)),
           "Edge length (km, great circle)")
save_fig(p10a | (p10b / p10c), "Fig13", W_FULL, 100 * MM)
}
