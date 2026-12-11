# Figure 7 -- Pillar 4: self-supervised foundation encoder.
if (need("Fig7")) {
data(br_cerrado, envir = environment())
gg2 <- 45L
uxx <- sort(unique(br_cerrado$x)); uyy <- sort(unique(br_cerrado$y))
lay <- lapply(c("elev", "slope", "twi", "map_mm", "ndvi"), function(v) {
  m <- matrix(NA_real_, gg2, gg2)
  m[cbind(match(br_cerrado$x, uxx), match(br_cerrado$y, uyy))] <- br_cerrado[[v]]
  (m - mean(m, na.rm = TRUE)) / stats::sd(m, na.rm = TRUE) })
stk <- terra::rast(lapply(lay, function(m) terra::rast(m)))
names(stk) <- c("elev", "slope", "twi", "map_mm", "ndvi")
ds4 <- foundation_tile_dataset(stk, patch_size = 8L, n_patches = 700L, seed = 2L)
moc <- foundation_moco_pretrain_tiles(ds4, feature_dim = 48L, proj_dim = 24L, queue_size = 256L,
                                      batch_size = 32L, epochs = 700L, lr = 1e-3, device = "cpu",
                                      seed = 2L, verbose = FALSE)
lh <- moc$loss_history
COL <- METHOD_COL[["P4"]]
ref <- log(1 + moc$queue_size)
sm <- stats::lowess(seq_along(lh), lh, f = 0.15)
p4a <- ggplot(data.frame(step = seq_along(lh), loss = lh), aes(step, loss)) +
  geom_hline(yintercept = ref, linetype = 2, colour = INK3, linewidth = 0.3) +
  annotate("text", x = length(lh), y = ref, label = "chance: log(1 + queue size)", hjust = 1,
           vjust = -0.6, size = pt(BASE - 1), colour = INK2) +
  geom_line(colour = COL, alpha = 0.35, linewidth = 0.25) +
  geom_line(data = data.frame(step = sm$x, loss = sm$y), colour = COL, linewidth = 0.8) +
  labs(title = ptitle("A", "The encoder learns without labels"),
       subtitle = sprintf("Contrastive (InfoNCE) loss on %d unlabelled 8 × 8 patches\nof five covariate layers: %.2f at the start, %.2f at best",
                          ds4$n_patches, lh[1], min(lh)),
       x = "Optimiser step", y = "Contrastive loss") +
  theme_ed()
set.seed(21)
patch4 <- ds4$sample(600L)
emb4 <- foundation_moco_embed(moc, patch4)
pc4  <- stats::prcomp(emb4, center = TRUE, scale. = TRUE)
vex  <- 100 * pc4$sdev^2 / sum(pc4$sdev^2)
pdf4 <- data.frame(PC1 = pc4$x[, 1], PC2 = pc4$x[, 2],
                   twi = apply(patch4[, which(names(stk) == "twi"), , ], 1, mean))
rho <- max(abs(stats::cor(pdf4$twi, pdf4[, c("PC1", "PC2")])))
p4b <- ggplot(pdf4, aes(PC1, PC2, colour = twi)) +
  geom_point(size = 0.8) +
  scale_colour_gradientn(colours = SEQ_BLUE, name = "Mean wetness\nindex in patch\n(z-score)",
                         guide = guide_colourbar(barheight = unit(20, "mm"), barwidth = unit(2.2, "mm"))) +
  labs(title = ptitle("B", "Its embedding sorts patches by landscape position"),
       subtitle = sprintf("First two principal components of the %d-dimensional embedding, coloured by\npatch wetness. No label was used; the strongest correlation with a component is %.2f", ncol(emb4), rho),
       x = sprintf("PC1 (%.0f%% of variance)", vex[1]), y = sprintf("PC2 (%.0f%%)", vex[2])) +
  theme_ed(grid = "both")
save_fig((p4a | p4b) + plot_layout(widths = c(1, 1.1)), "Fig7", W_FULL, 72 * MM)
}
