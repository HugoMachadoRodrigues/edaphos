# Figure 4 -- Pillar 2: the pedogenetic depth equation on one real pedon.
if (need("Fig4")) {
CAP <- ex("capstone_campaign_results.rds")
ped <- read_records("capstone_campaign_results")$piml_profile_obs
fitb <- piml_profile_fit_bayesian(ped$depth_mid, ped$soc_g_kg, method = "laplace", seed = 7L)
dz <- seq(0, max(ped$bottom) * 1.15, by = 2)
pp <- predict(fitb, newdepths = dz, interval = 0.95)
# Two ribbons because they mean different things: lower/upper cover each depth
# separately; lower_sim/upper_sim (sup-t) cover the whole curve at once.
pdf_ <- data.frame(depth = dz, mean = pp$mean, lo = pp$lower, hi = pp$upper,
                   lo_s = pp$lower_sim, hi_s = pp$upper_sim)
# Posterior means, which is what the drawn curve and Table 2 report.
.ps  <- CAP$piml_params_table
y_as <- .ps$mean[.ps$param == "y_asym"]
y_in <- .ps$mean[.ps$param == "y_inf"]
dmax <- max(ped$bottom)
ATT <- SEQ_BLUE[5]

pprof <- ggplot() +
  geom_vline(xintercept = 0, colour = AXIS, linewidth = 0.3) +
  geom_ribbon(data = pdf_, aes(y = depth, xmin = lo_s, xmax = hi_s), fill = SEQ_SOC[2],
              orientation = "y") +
  geom_ribbon(data = pdf_, aes(y = depth, xmin = lo, xmax = hi), fill = SEQ_SOC[3],
              alpha = 0.7, orientation = "y") +
  geom_path(data = pdf_, aes(x = mean, y = depth), colour = SOC_INK, linewidth = 0.7) +
  geom_vline(xintercept = y_as, colour = ATT, linetype = 2, linewidth = 0.45) +
  geom_vline(xintercept = y_in, colour = BAD, linetype = 3, linewidth = 0.55) +
  annotate("segment", x = 9.5, xend = y_as + 0.2, y = 0.62 * dmax, yend = 0.62 * dmax,
           colour = INK3, linewidth = 0.25) +
  annotate("text", x = 10, y = 0.62 * dmax, hjust = 0, size = pt(BASE - 1), colour = INK, lineheight = 1,
           label = sprintf("y(∞) = %.2f g/kg: the deep value\nthe profile settles on", y_as)) +
  annotate("label", x = y_in + 0.4, y = 0.02 * dmax, hjust = 0, vjust = 1, size = pt(BASE - 1),
           colour = INK, lineheight = 1, fill = PAPER, linewidth = 0, label.padding = unit(0.6, "mm"),
           label = sprintf("y∞ = %.1f:\nthe equation's\ncoordinate,\nnever reached", y_in)) +
  geom_point(data = ped, aes(x = soc_g_kg, y = depth_mid), shape = 21, fill = PAPER,
             colour = SOC_INK, stroke = 0.6, size = 1.8) +
  scale_y_reverse(expand = expansion(mult = c(0.01, 0.02))) +
  labs(title = ptitle("A", "The fitted profile settles above zero"),
       subtitle = "Posterior mean (line), 95% for each depth (dark band) and for the\nwhole curve at once (light band); circles: the horizons of one real pedon",
       x = expression(paste("Organic carbon (g kg"^-1, ")")), y = "Depth (cm)") +
  theme_ed(grid = "x")

ptab <- .ps[.ps$param %in% c("lambda0", "mu", "kappa", "y0", "sigma", "y_asym", "y_inf"), ]
.lab <- c(lambda0 = "lambda[0]", mu = "mu", kappa = "kappa", y0 = "y[0]",
          sigma = "sigma~(noise)", y_asym = "y(infinity)~attained",
          y_inf = "y[infinity]~coordinate")
ptab$lab <- factor(.lab[ptab$param], levels = .lab)
ptab$ident <- ifelse(ptab$param == "y_inf", "not identified", "identified")
w <- function(k) { r <- .ps[.ps$param == k, ]; r$ci_hi - r$ci_lo }
ppar <- ggplot(ptab, aes(y = 1, colour = ident)) +
  geom_vline(data = ptab[ptab$param %in% c("y_asym", "y_inf"), ], aes(xintercept = 0),
             linetype = 2, colour = INK3, linewidth = 0.3) +
  geom_errorbar(aes(xmin = ci_lo, xmax = ci_hi), width = 0, orientation = "y", linewidth = 0.6) +
  geom_point(aes(x = mean), size = 1.8) +
  facet_wrap(~lab, scales = "free_x", ncol = 1, strip.position = "left",
             labeller = label_parsed) +
  scale_colour_manual(values = c(identified = ATT, `not identified` = BAD), name = NULL) +
  labs(title = ptitle("B", sprintf("What %d horizons can identify", nrow(ped))),
       subtitle = sprintf("Posterior mean and 95%% interval. y∞ is %.0f× as\nuncertain as y(∞) and reaches %.1f g/kg: impossible carbon",
                          w("y_inf") / w("y_asym"), .ps$ci_lo[.ps$param == "y_inf"]),
       x = NULL, y = NULL) +
  theme_ed(grid = "x") +
  theme(axis.text.y = element_blank(), axis.ticks.y = element_blank(),
        legend.position = "top", legend.justification = "left",
        strip.placement = "outside", panel.spacing = unit(2, "pt"),
        strip.text.y.left = element_text(angle = 0, hjust = 1, face = "plain", colour = INK))

save_fig((pprof | ppar) + plot_layout(widths = c(1.15, 1)), "Fig4", W_FULL, 92 * MM)
}
