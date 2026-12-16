# Figure 5 -- Pillar 2: can the fitted depth function be mapped?
if (need("Fig5")) {
V  <- read_records("piml_parameter_variograms")
tb <- V$table
LAB <- c(log_y0 = "log~y[0]~(surface~carbon)", log_y_asym = "log~y(infinity)~(deep~carbon)",
         log_kappa = "log~kappa~(shape)", log_mu = "log~mu~(depth~decay)")
emp <- do.call(rbind, lapply(names(V$raw), function(k) {
  d <- V$raw[[k]]$vg; data.frame(par = k, dist = d$dist, gamma = d$gamma, np = d$np) }))
emp$lab <- factor(LAB[emp$par], levels = LAB)
curv <- do.call(rbind, lapply(names(V$raw), function(k) {
  r <- V$raw[[k]]; if (is.null(r$model)) return(NULL)
  h <- seq(0, V$cutoff, length.out = 200)
  data.frame(par = k, dist = h, gamma = r$nugget + r$psill * (1 - exp(-h / r$range)),
             identified = isTRUE(r$range_in_window)) }))
curv$lab <- factor(LAB[curv$par], levels = LAB)
ann <- do.call(rbind, lapply(seq_len(nrow(tb)), function(i) {
  k <- names(V$raw)[i]
  data.frame(par = k, ok = is.finite(tb$nugget_ratio[i]),
             txt = if (is.finite(tb$nugget_ratio[i]))
               sprintf("fitted scale %.0f km; sill beyond the %.0f km window,\nnugget %.0f%% of the fitted sill",
                       tb$range_km[i], V$cutoff, 100 * tb$nugget_ratio[i])
             else sprintf("not identified: fitted scale %.0f km is below\nthe %.0f km mean distance of the first lag class",
                          tb$range_km[i], tb$first_lag_km[i])) }))
ann$lab <- factor(LAB[ann$par], levels = LAB)
n_ok <- sum(ann$ok)
p <- ggplot(emp, aes(dist, gamma)) +
  geom_line(data = curv, aes(linetype = identified), colour = SEQ_BLUE[4], linewidth = 0.6) +
  geom_point(aes(size = np), colour = SOC_INK) +
  geom_text(data = ann, aes(x = 0, y = Inf, label = txt), hjust = -0.05, vjust = 1.25,
            size = pt(BASE - 1), lineheight = 0.95, colour = INK, inherit.aes = FALSE,
            nudge_x = 0) +
  facet_wrap(~lab, scales = "free_y", nrow = 2, labeller = label_parsed) +
  scale_size_continuous(range = c(0.4, 1.8), name = "point pairs",
                        labels = label_comma()) +
  scale_linetype_manual(values = c(`TRUE` = 1, `FALSE` = 2), guide = "none") +
    scale_y_continuous(expand = expansion(mult = c(0.02, 0.32))) +
  labs(title = sprintf("Only %s of the %s fitted parameters vary over distances the survey samples",
                       c("none", "one", "two", "three", "four")[n_ok + 1], c("one", "two", "three", "four")[nrow(tb)]),
       subtitle = sprintf("Empirical semivariograms of the equation's parameters, fitted at %s distinct profile locations (points, sized by pairs) with an\nexponential model (line; dashed where the fitted scale lies below the mean distance of the first lag class)",
                          format(V$n_profiles, big.mark = ",")),
       x = "Separation distance (km)", y = "Semivariance") +
  theme_ed() + theme(legend.position = "bottom", legend.justification = "right")
save_fig(p, "Fig5", W_FULL, 112 * MM)
}
