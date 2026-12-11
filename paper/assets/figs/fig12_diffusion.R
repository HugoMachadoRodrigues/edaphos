# Figure 12 -- Pillar 9: diffusion models of whole map patches.
if (need("Fig12")) {
data(br_cerrado, envir = environment())
g <- 45L
ux <- sort(unique(br_cerrado$x)); uy <- sort(unique(br_cerrado$y))
as_grid <- function(v) { m <- matrix(NA_real_, g, g); m[cbind(match(br_cerrado$x, ux), match(br_cerrado$y, uy))] <- v; m }
fieldz <- { f <- as_grid(br_cerrado$twi); (f - mean(f)) / stats::sd(f) }
P <- 8L; st <- seq(1L, g - P + 1L, by = 3L); gg <- expand.grid(r = st, c = st)
stack <- array(0, dim = c(nrow(gg), P, P))
for (i in seq_len(nrow(gg))) stack[i, , ] <- fieldz[gg$r[i]:(gg$r[i] + P - 1L), gg$c[i]:(gg$c[i] + P - 1L)]
lag1 <- function(p) { h <- stats::cor(as.vector(p[, -ncol(p)]), as.vector(p[, -1]))
  v <- stats::cor(as.vector(p[-nrow(p), ]), as.vector(p[-1, ])); (h + v) / 2 }
fit_r <- dm_fit(stack, backend = "r", T = 100L, epochs = 250L, hidden = 48L, lr = 0.02, seed = 1L)
gen_r <- dm_sample(fit_r, n_samples = 40L, seed = 7L)
has_t <- isTRUE(tryCatch(torch::torch_is_installed(), error = function(e) FALSE))
if (has_t) {
  fit_t <- dm_fit(stack, backend = "torch", device = "cpu", T = 100L, epochs = 700L, hidden = 64L, lr = 1e-3, seed = 1L)
  gen_t <- dm_sample(fit_t, n_samples = 40L, seed = 7L)
}
SETS <- c("Real patches", "Reference sampler (pure R)", "Trained sampler (torch)")
patch_df <- function(a, idx, lab) do.call(rbind, lapply(seq_along(idx), function(k)
  data.frame(x = rep(1:P, P), y = rep(1:P, each = P), z = as.vector(a[idx[k], , ]), rep = k, panel = lab)))
pl <- rbind(patch_df(stack, c(1, 20, 60, 110), SETS[1]), patch_df(gen_r, 1:4, SETS[2]))
if (has_t) pl <- rbind(pl, patch_df(gen_t, 1:4, SETS[3]))
pl$panel <- .fct(pl$panel, intersect(SETS, pl$panel))
p9a <- ggplot(pl, aes(x, y, fill = z)) + geom_raster() +
  facet_grid(panel ~ rep, switch = "y", labeller = labeller(panel = label_wrap_gen(14))) +
  scale_fill_gradientn(colours = DIV, limits = c(-2.5, 2.5), oob = squish, name = "wetness\n(z, clipped\nat ±2.5)",
                       guide = guide_colourbar(barheight = unit(20, "mm"), barwidth = unit(2.2, "mm"))) +
  coord_equal(expand = FALSE) +
  labs(title = ptitle("A", "Whole-patch samples, not per-pixel intervals"),
       subtitle = "8 × 8 wetness patches: four real,\nfour from each sampler",
       x = NULL, y = NULL) +
  theme_ed_map() + theme(strip.text.x = element_blank(), strip.placement = "outside",
                         strip.text.y.left = element_text(angle = 0, hjust = 1, face = "plain", colour = INK),
                         panel.spacing = unit(1.5, "pt"))
stats_df <- rbind(data.frame(set = SETS[1], sd = apply(stack, 1, stats::sd), l1 = apply(stack, 1, lag1)),
                  data.frame(set = SETS[2], sd = apply(gen_r, 1, stats::sd), l1 = apply(gen_r, 1, lag1)))
if (has_t) stats_df <- rbind(stats_df, data.frame(set = SETS[3], sd = apply(gen_t, 1, stats::sd), l1 = apply(gen_t, 1, lag1)))
stats_df$set <- .fct(stats_df$set, intersect(SETS, stats_df$set))
SETCOL <- setNames(c(INK, "#a8a8a8", SEQ_BLUE[4]), SETS)
cent <- aggregate(cbind(l1, sd) ~ set, stats_df, median)
# label each cloud on the side away from its neighbour
cent$vj <- c(`Real patches` = 1.6, `Reference sampler (pure R)` = -1.6, `Trained sampler (torch)` = -1.4)[as.character(cent$set)]
cent$l1 <- ifelse(cent$set == "Real patches", min(stats_df$l1[stats_df$set == "Real patches"]) + 0.12, cent$l1)
cent$sd <- ifelse(cent$set == "Real patches", min(stats_df$sd[stats_df$set == "Real patches"]), cent$sd)
p9b <- ggplot(stats_df, aes(l1, sd, colour = set)) +
  geom_vline(xintercept = mean(apply(stack, 1, lag1)), linetype = 2, colour = INK3, linewidth = 0.3) +
  geom_hline(yintercept = mean(apply(stack, 1, stats::sd)), linetype = 2, colour = INK3, linewidth = 0.3) +
  geom_point(size = 0.8, alpha = 0.7) +
  stat_ellipse(level = 0.8, linewidth = 0.5) +
  geom_label(data = cent, aes(label = set, vjust = vj), size = pt(BASE - 1), colour = INK, fill = alpha(PAPER, 0.8),
             linewidth = 0, label.padding = unit(0.8, "mm"), family = FONT) +
  scale_colour_manual(values = SETCOL, guide = "none") +
  scale_y_continuous(expand = expansion(mult = c(0.14, 0.1))) +
  labs(title = ptitle("B", "The check a generative soil model must pass"),
       subtitle = "Each point is one patch; ellipses hold 80%. Dashed: the real patches'\nmeans. The reference sampler is too variable and spatially incoherent;\nthe trained sampler lands near the real patches",
       x = "Lag-1 spatial autocorrelation", y = "Within-patch standard deviation") +
  theme_ed(grid = "both")
save_fig(p9a + p9b + plot_layout(widths = c(1, 1.15)), "Fig12", W_FULL, 82 * MM)
}
