# Figure 6 -- Pillar 3: space-time forecasting and sequential assimilation.
if (need("Fig6")) {
TT   <- read_records("temporal_cerrado_results")
meta <- TT$meta
grid_df <- function(m, lab) data.frame(lon = rep(meta$lons, times = meta$W),
                                       lat = rep(meta$lats, each = meta$H),
                                       z = as.vector(m), panel = lab)
leads <- c(1L, 18L, 36L)
fc_mean <- apply(TT$ensemble_forecast, c(2, 3, 4), mean)
maps <- do.call(rbind, c(
  lapply(leads, function(k) { d <- grid_df(TT$truth_future[k, , ], "Observed"); d$month <- sprintf("month %d", k); d }),
  lapply(leads, function(k) { d <- grid_df(fc_mean[k, , ], "Forecast"); d$month <- sprintf("month %d", k); d })))
maps$panel <- .fct(maps$panel, c("Observed", "Forecast"))
maps$month <- .fct(maps$month, sprintf("month %d", leads))
lim <- max(abs(c(maps$z, TT$prior$mean, TT$analysis$mean)))
zscale <- scale_fill_gradientn(colours = DIV, limits = c(-lim, lim), name = "NDVI\n(z-score)",
                               guide = guide_colourbar(barheight = unit(18, "mm"), barwidth = unit(2.2, "mm")))
mae_k <- sapply(leads, function(k) mean(abs(fc_mean[k, , ] - TT$truth_future[k, , ])))
p3a <- ggplot(maps, aes(lon, lat, fill = z)) + geom_raster() +
  facet_grid(panel ~ month, switch = "y") + zscale + coord_equal(expand = FALSE) +
  labs(title = ptitle("A", "The forecast carries the field's pattern forward, smoothed"),
       subtitle = sprintf("Convolutional LSTM on a 10 × 10 vegetation-index grid over the Cerrado; ensemble-mean forecast below the\nobserved field. Mean absolute error: %s at months %s",
                          paste(sprintf("%.2f", mae_k), collapse = ", "), paste(leads, collapse = ", ")),
       x = NULL, y = NULL) +
  theme_ed_map() + theme(strip.placement = "outside",
                         strip.text.y.left = element_text(angle = 90, hjust = 0.5))

gr <- which(abs(TT$analysis$mean - TT$prior$mean) == max(abs(TT$analysis$mean - TT$prior$mean)), arr.ind = TRUE)[1, ]
nm <- dim(TT$ensemble_forecast)[1]; nt <- dim(TT$ensemble_forecast)[2]
traj <- data.frame(month = rep(seq_len(nt), nm), value = as.vector(t(TT$ensemble_forecast[, , gr[1], gr[2]])),
                   member = rep(seq_len(nm), each = nt))
truth_line <- data.frame(month = seq_len(dim(TT$truth_future)[1]), value = TT$truth_future[, gr[1], gr[2]])
p3b <- ggplot() +
  geom_line(data = traj, aes(month, value, group = member), colour = SEQ_BLUE[3], linewidth = 0.3) +
  geom_line(data = truth_line, aes(month, value), colour = INK, linewidth = 0.7) +
  scale_x_continuous(expand = expansion(mult = c(0.01, 0.02))) +
  labs(title = ptitle("B", "Where the forecast runs high"),
       subtitle = sprintf("Blue: the %d ensemble members; black: observed,\nat the cell the assimilation corrects most", nm),
       x = "Months ahead", y = "NDVI (z-score)") +
  theme_ed()

enkf <- rbind(grid_df(TT$prior$mean, "Forecast (prior)"),
              grid_df(TT$analysis$mean, "After assimilation"))
enkf$panel <- .fct(enkf$panel, c("Forecast (prior)", "After assimilation"))
inc <- grid_df(TT$analysis$mean - TT$prior$mean, "Correction")
obs_pts <- data.frame(lon = meta$lons[TT$obs$col], lat = meta$lats[TT$obs$row])
dots <- geom_point(data = obs_pts, aes(lon, lat), inherit.aes = FALSE, shape = 21, size = 1.2,
                   stroke = 0.5, colour = PAPER, fill = INK)
p3c <- ggplot(enkf, aes(lon, lat, fill = z)) + geom_raster() + dots +
  facet_wrap(~panel, nrow = 1) + zscale + coord_equal(expand = FALSE) +
  labs(title = ptitle("C", sprintf("%s observations correct the forecast locally",
                                   tools::toTitleCase(c("one","two","three","four","five","six","seven","eight","nine","ten")[nrow(obs_pts)]))),
       subtitle = sprintf("Ensemble Kalman update at the observed cells (dots). The observations are synthetic (truth plus\nnoise): no repeated soil series exists here. Ensemble spread at those cells falls by %.0f%%",
                          100 * TT$sd_reduction), x = NULL, y = NULL) +
  theme_ed_map() + theme(legend.position = "none")
li <- max(abs(inc$z))
p3d <- ggplot(inc, aes(lon, lat, fill = z)) + geom_raster() + dots +
  facet_wrap(~panel) +
  scale_fill_gradientn(colours = DIV, limits = c(-li, li), name = "change (z)", breaks = c(-1, 0, 1) * signif(li * 0.9, 1),
                       guide = guide_colourbar(barwidth = unit(22, "mm"), barheight = unit(2, "mm"),
                                               title.position = "top")) +
  coord_equal(expand = FALSE) + labs(title = " ", subtitle = " ", x = NULL, y = NULL) +
  theme_ed_map() + theme(legend.position = "bottom")

save_fig(p3a / (p3b + p3c + p3d + plot_layout(widths = c(1, 2, 1))) + plot_layout(heights = c(1.25, 1)),
         "Fig6", W_FULL, 150 * MM)
}
