# Figure 8 -- Pillar 5: active learning, where to sample next.
if (need("Fig8")) {
data(br_cerrado, envir = environment())
COVS <- c("elev", "slope", "twi", "map_mm")
set.seed(7)
seed_idx <- al_initial_design(br_cerrado, COVS, n = 30L, seed = 7L)
al_lab  <- br_cerrado[seed_idx, ]; al_cand <- br_cerrado[-seed_idx, ]
al_mod  <- al_fit(al_lab, target = "soc", covariates = COVS)
al_next <- al_query(al_mod, candidates = al_cand, n = 8L)
nxt <- if (is.data.frame(al_next)) al_next else al_cand[al_next, ]
pred_all <- predict(al_mod$model, data = br_cerrado[, COVS], type = "quantiles",
                    quantiles = c(0.1, 0.9))$predictions
unc <- pred_all[, 2] - pred_all[, 1]
surf <- data.frame(x = br_cerrado$x, y = br_cerrado$y, unc = unc)
COL <- METHOD_COL[["P5"]]
p5a <- ggplot(surf, aes(x, y)) + geom_raster(aes(fill = unc)) +
  geom_point(data = al_lab, aes(x, y), shape = 21, size = 1.1, stroke = 0.35, fill = PAPER, colour = INK) +
  geom_point(data = nxt, aes(x, y), shape = 23, size = 2.4, stroke = 0.5, fill = COL, colour = INK) +
  scale_fill_gradientn(colours = c("#f5f5f5", "#cfcfcf", "#9a9a9a", "#5e5e5e", "#2b2b2b"),
                       name = "80% interval\nwidth (g/kg)",
                       guide = guide_colourbar(barheight = unit(22, "mm"), barwidth = unit(2.2, "mm"))) +
  coord_equal(expand = FALSE) +
  labs(title = ptitle("A", "The model picks where to sample next"),
       subtitle = "Background: quantile-forest interval width over the\ndemonstration grid. White: 30 sampled sites.\nOrange diamonds: the next batch of 8",
       x = NULL, y = NULL) +
  theme_ed_map() + theme(legend.position = "right")
pool_w <- unc[-seed_idx]
sel_i  <- which(paste(al_cand$x, al_cand$y) %in% paste(nxt$x, nxt$y))
bw <- data.frame(w = pool_w[sel_i])
p5b <- ggplot(data.frame(w = pool_w), aes(w)) +
  geom_histogram(bins = 36, fill = "#cfcfcf", colour = PAPER, linewidth = 0.15) +
  geom_rug(data = bw, aes(w), colour = COL, linewidth = 0.8, length = unit(4, "mm")) +
  geom_vline(xintercept = mean(pool_w), colour = INK3, linetype = 2, linewidth = 0.3) +
  annotate("text", x = mean(bw$w), y = Inf, vjust = 1.3, size = pt(BASE - 1), colour = INK,
           label = sprintf("batch mean %.1f", mean(bw$w))) +
  annotate("text", x = mean(pool_w), y = Inf, vjust = 3, hjust = -0.05, size = pt(BASE - 1),
           colour = INK2, label = sprintf("pool mean %.1f", mean(pool_w))) +
  scale_y_continuous(expand = expansion(mult = c(0, 0.12))) +
  labs(title = ptitle("B", "It chooses from the uncertain tail"),
       subtitle = "Interval width over every candidate site (grey)\nand at the 8 chosen (orange ticks)",
       x = "80% predictive-interval width (g/kg)", y = "Candidate sites") +
  theme_ed()
p5c <- ggplot() +
  geom_point(data = br_cerrado, aes(twi, map_mm), colour = "#d6d6d6", size = 0.3) +
  geom_point(data = al_lab, aes(twi, map_mm), shape = 21, fill = PAPER, colour = INK, size = 1.1, stroke = 0.35) +
  geom_point(data = nxt, aes(twi, map_mm), shape = 23, fill = COL, colour = INK, size = 2.2, stroke = 0.5) +
  labs(title = ptitle("C", "…and spreads it along wetness"),
       subtitle = "Covariate space: the batch covers the wetness\nrange but sits at high precipitation, where\nthe forest is least certain",
       x = "Topographic wetness index", y = "Precipitation (mm/yr)") +
  theme_ed(grid = "both")
save_fig(p5a + p5b + p5c + plot_layout(widths = c(1.15, 1, 1)), "Fig8", W_FULL, 72 * MM)
}
