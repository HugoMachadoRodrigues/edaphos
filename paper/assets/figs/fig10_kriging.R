# Figure 10 -- Pillar 7: Bayesian hierarchical spatial model.
if (need("Fig10")) {
data(br_cerrado, envir = environment())
set.seed(3)
bh_i <- sample(nrow(br_cerrado), 150)
bh_d <- br_cerrado[bh_i, ]; bh_d$lon <- bh_d$x; bh_d$lat <- bh_d$y
bh_fit <- bhs_fit(bh_d, soc ~ twi + map_mm, coords = c("lon", "lat"), nmcmc = 3000L,
                  burn = 1000L, seed = 3L)
newd <- br_cerrado; newd$lon <- newd$x; newd$lat <- newd$y
bh_pr <- predict(bh_fit, newdata = newd, n_draws = 400L)
krig <- data.frame(x = newd$x, y = newd$y, mean = bh_pr$mean, sd = bh_pr$sd)
dd_tr  <- as.matrix(dist(as.matrix(bh_d[, c("lon", "lat")])))
min_sp <- min(dd_tr[dd_tr > 0])
s2_hat <- mean(bh_fit$sigma2_draws); t2_hat <- mean(bh_fit$tau2_draws)
sp_share <- s2_hat / (s2_hat + t2_hat)
cor_min  <- exp(-bh_fit$phi_hat * min_sp)
krig$d_near <- apply(as.matrix(dist(rbind(as.matrix(newd[, c("lon", "lat")]), as.matrix(bh_d[, c("lon", "lat")]))))
                     [seq_len(nrow(newd)), nrow(newd) + seq_len(nrow(bh_d))], 1, min)
at_data <- median(krig$sd[krig$d_near == 0]); away <- median(krig$sd[krig$d_near >= min_sp])
stopifnot(!isTRUE(bh_fit$phi_railed), at_data < away)
obs <- geom_point(data = bh_d, aes(x, y), inherit.aes = FALSE, shape = 21, size = 0.8,
                  stroke = 0.3, fill = PAPER, colour = INK)
cb <- guide_colourbar(barheight = unit(2.2, "mm"), barwidth = unit(28, "mm"), title.position = "top")
kA <- ggplot(krig, aes(x, y, fill = mean)) + geom_raster() + obs +
  scale_fill_gradientn(colours = SEQ_SOC, name = "Posterior mean C (g/kg)", guide = cb) +
  coord_equal(expand = FALSE) +
  labs(title = ptitle("A", "Predicted carbon"), subtitle = "white: the 150 conditioning sites") +
  theme_ed_map() + theme(legend.position = "bottom")
kB <- ggplot(krig, aes(x, y, fill = sd)) + geom_raster() + obs +
  scale_fill_gradientn(colours = SEQ_BLUE, name = "Posterior SD (g/kg)", guide = cb) +
  coord_equal(expand = FALSE) +
  labs(title = ptitle("B", "Its uncertainty"),
       subtitle = sprintf("%.1f at the sites, %.1f everywhere else", at_data, away)) +
  theme_ed_map() + theme(legend.position = "bottom")
dbin <- cut(krig$d_near, breaks = c(-Inf, 0, seq(min_sp, max(krig$d_near) + min_sp, by = min_sp / 2)), labels = FALSE)
dsum <- do.call(rbind, lapply(split(krig, dbin), function(g) data.frame(d = mean(g$d_near), sd = mean(g$sd))))
kC <- ggplot(krig, aes(d_near, sd)) +
  geom_point(colour = "#d0d0d0", size = 0.3) +
  geom_line(data = dsum, aes(d, sd), colour = INK, linewidth = 0.6) +
  geom_point(data = dsum, aes(d, sd), colour = INK, size = 1) +
  geom_vline(xintercept = 3 / bh_fit$phi_hat, linetype = 2, colour = INK3, linewidth = 0.3) +
  annotate("text", x = 3 / bh_fit$phi_hat, y = min(krig$sd), hjust = -0.05, vjust = 0,
           size = pt(BASE - 1.5), colour = INK2, label = "practical\nrange", lineheight = 0.95) +
  labs(title = ptitle("C", "Uncertainty jumps away from the data"),
       subtitle = sprintf("The fitted field is %.0f%% spatial but correlates only %.2f at the\nclosest spacing between sites, so it behaves as a nugget",
                          100 * sp_share, cor_min),
       x = "Distance to the nearest site (grid units)", y = "Posterior SD (g/kg)") +
  theme_ed()
save_fig(kA + kB + kC + plot_layout(widths = c(1, 1, 1.35)), "Fig10", W_FULL, 80 * MM)
}
