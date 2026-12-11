# Figure 2 -- the causal sample: where the profiles are, what they hold.
if (need("Fig2")) {
prof <- PROF
pts  <- sf::st_as_sf(prof, coords = c("lon", "lat"), crs = 4326)
SOC_BREAKS <- c(5, 10, 20, 50, 100, 200)
soc_scale <- function(aes = "colour")
  scale_colour_gradientn(colours = SEQ_SOC[-1], trans = "log10", breaks = SOC_BREAKS,
                         limits = range(prof$soc), aesthetics = aes,
                         name = expression(paste("Topsoil C (g kg"^-1, ")")),
                         guide = guide_colourbar(barheight = unit(36, "mm"),
                                                 barwidth = unit(2.4, "mm")))

map <- ggplot() +
  geom_sf(data = GEO$brazil, fill = "#fafafa", colour = AXIS, linewidth = 0.2) +
  geom_sf(data = GEO$cerrado, fill = WASH, colour = "#b9a58c", linewidth = 0.35) +
  geom_sf(data = pts[order(pts$soc), ], aes(colour = soc), size = 0.35) +
  soc_scale() +
  coord_sf(xlim = c(-61.5, -40), ylim = c(-25, -2), expand = FALSE) +
  labs(title = ptitle("A", "Where the profiles are"),
       subtitle = sprintf("%s WoSIS topsoil profiles inside the Cerrado (shaded)",
                          format(nrow(prof), big.mark = ","))) +
  theme_ed_map() + theme(legend.position = "right")

q <- quantile(prof$soc, c(0.1, 0.5, 0.9))
dens <- ggplot(prof, aes(soc)) +
  geom_histogram(bins = 40, fill = SEQ_SOC[4], colour = PAPER, linewidth = 0.15) +
  geom_vline(xintercept = q[2], colour = INK, linewidth = 0.35) +
  annotate("text", x = q[2], y = Inf, vjust = 1.4, hjust = -0.08, size = pt(BASE - 1),
           colour = INK, label = sprintf("median %.1f", q[2])) +
  scale_x_log10(breaks = SOC_BREAKS, expand = expansion(mult = 0.02)) +
  scale_y_continuous(expand = expansion(mult = c(0, 0.06))) +
  labs(title = ptitle("B", "Skewed over two orders of magnitude"),
       subtitle = sprintf("80%% of profiles fall between %.1f and %.0f g/kg;\nthe benchmark therefore models log(1 + C)",
                          q[1], q[3]),
       x = expression(paste("Topsoil organic carbon (g kg"^-1, ", log scale)")),
       y = "Profiles") +
  theme_ed()

cv <- data.frame(
  value = c(prof$map, prof$mat, prof$clay, prof$trees * 100),
  var = rep(c("Precipitation (mm/yr)", "Temperature (°C)", "Clay (%)", "Tree cover (%)"),
            each = nrow(prof)))
cv$var <- .fct(cv$var, c("Precipitation (mm/yr)", "Temperature (°C)", "Clay (%)", "Tree cover (%)"))
cov_p <- ggplot(cv, aes(value)) +
  geom_histogram(bins = 30, fill = INK2, colour = PAPER, linewidth = 0.15) +
  facet_wrap(~var, scales = "free", nrow = 1) +
  scale_y_continuous(expand = expansion(mult = c(0, 0.06))) +
  labs(title = ptitle("C", "The four exposures of the causal analysis, at the profiles"),
       subtitle = "WorldClim 2.1 annual precipitation and temperature, SoilGrids 2.0 clay, ESA WorldCover 2020 tree fraction",
       x = NULL, y = "Profiles") +
  theme_ed() + theme(axis.text.y = element_blank(), axis.ticks.y = element_blank(),
                     panel.grid.major.y = element_blank())

fig <- (map | (dens / plot_spacer() + plot_layout(heights = c(1, 0.02)))) / cov_p +
  plot_layout(heights = c(1.9, 1), widths = c(1.1, 1))
save_fig(fig, "Fig2", W_FULL, 150 * MM)
}
