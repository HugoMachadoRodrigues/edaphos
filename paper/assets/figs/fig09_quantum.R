# Figure 9 -- Pillar 6: the simulated quantum kernel against a Gaussian kernel.
if (need("Fig9")) {
data(br_cerrado, envir = environment())
set.seed(4)
idx <- sample(nrow(br_cerrado), 60)
Xq  <- quantum_scale(as.matrix(br_cerrado[idx, c("elev", "twi", "map_mm")]))
Xq  <- Xq[order(br_cerrado$soc[idx]), , drop = FALSE]
Kq  <- quantum_kernel(Xq, reps = 2L)
d2  <- as.matrix(dist(Xq))^2
Kr  <- exp(-d2 / (2 * median(d2[upper.tri(d2)])))
n <- nrow(Kq)
gram <- rbind(data.frame(i = rep(seq_len(n), n), j = rep(seq_len(n), each = n), k = as.vector(Kq), panel = "Quantum fidelity kernel"),
              data.frame(i = rep(seq_len(n), n), j = rep(seq_len(n), each = n), k = as.vector(Kr), panel = "Gaussian kernel"))
gram$panel <- .fct(gram$panel, c("Quantum fidelity kernel", "Gaussian kernel"))
QC <- METHOD_COL[["P6"]]
p6a <- ggplot(gram, aes(i, j, fill = k)) + geom_raster() + facet_wrap(~panel) +
  scale_fill_gradientn(colours = c(PAPER, SEQ_BLUE), limits = c(0, 1), name = "similarity",
                       guide = guide_colourbar(barheight = unit(20, "mm"), barwidth = unit(2.2, "mm"))) +
  coord_equal(expand = FALSE) +
  scale_x_continuous(breaks = c(1, 60)) + scale_y_continuous(breaks = c(1, 60)) +
  labs(title = ptitle("A", "Two similarity matrices over the same 60 profiles"),
       subtitle = "Profiles ordered by organic carbon. The quantum kernel is the overlap of two\nencoded states; most pairs come out almost dissimilar",
       x = "Profile", y = "Profile") +
  theme_ed(grid = "none")
dd <- data.frame(dist = sqrt(d2[upper.tri(d2)]), q = Kq[upper.tri(Kq)], r = Kr[upper.tri(Kr)])
sq <- stats::lowess(dd$dist, dd$q, f = 0.3)
o <- order(dd$dist); sr <- list(x = dd$dist[o], y = dd$r[o])   # exact: a function of distance only
xe <- max(dd$dist)
p6b <- ggplot(dd) +
  geom_point(aes(dist, q), colour = QC, alpha = 0.25, size = 0.35) +
  geom_point(aes(dist, r), colour = INK3, alpha = 0.25, size = 0.35) +
  geom_line(data = data.frame(x = sr$x, y = sr$y), aes(x, y), colour = INK2, linewidth = 0.7) +
  geom_line(data = data.frame(x = sq$x, y = sq$y), aes(x, y), colour = QC, linewidth = 0.7) +
  annotate("text", x = xe, y = tail(sr$y, 1), label = "Gaussian", hjust = -0.1, size = pt(BASE - 1), colour = INK) +
  annotate("text", x = xe, y = tail(sq$y, 1), label = "quantum", hjust = -0.1, size = pt(BASE - 1), colour = INK) +
  scale_x_continuous(expand = expansion(mult = c(0.01, 0.22))) +
  coord_cartesian(clip = "off") +
  labs(title = ptitle("B", "Quantum similarity collapses at short range"),
       subtitle = sprintf("Kernel value against distance in covariate space.\nThe Gaussian kernel decays smoothly; the quantum\nkernel falls to about %.2f within one unit and then\nbarely changes, so near and far profiles look alike",
                          median(dd$q[dd$dist > 1])),
       x = "Distance between standardised covariates", y = "Kernel value") +
  theme_ed()
save_fig(p6a + p6b + plot_layout(widths = c(1.7, 1)), "Fig9", W_FULL, 78 * MM)
}
