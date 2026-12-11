# Per-location physics gate backed by a hierarchical PIML fit

Upgrades the global-envelope
[`al_physics_gate_piml()`](https://hugomachadorodrigues.github.io/edaphos/reference/al_physics_gate_piml.md)
to a **per-candidate** envelope: each candidate's profile is predicted
from its own covariates, giving a tighter physical plausibility window
driven by the local pedogenic context.

## Usage

``` r
al_physics_gate_piml_hierarchical(
  hier_fit,
  candidate_covariate_cols = hier_fit$covariate_cols,
  safety_factor = 1.2,
  envelope_depths = c(0, 5, 15, 30, 60)
)
```

## Arguments

- hier_fit:

  A `edaphos_piml_hierarchical`.

- candidate_covariate_cols:

  Character vector naming the columns of the candidate table that
  correspond to the training covariates, **in the same order as**
  `hier_fit$covariate_cols`. The mapping is positional — the i-th name
  given here is renamed to the i-th training covariate — so this
  argument exists to translate different column *names*, not a different
  order. A permuted order silently feeds each covariate to the wrong
  input.

- safety_factor:

  Numeric `>= 1`, widening factor on each side.

- envelope_depths:

  Numeric, depths (same units as training) at which the profile is
  probed to compute `min` and `max` for each candidate. Defaults span
  surface to a deep horizon.

## Value

A function suitable for `al_query(..., physics_gate = <this>)`.

## Examples

``` r
# \donttest{
if (requireNamespace("torch", quietly = TRUE) &&
    isTRUE(torch::torch_is_installed())) {
  data(br_cerrado)
  # The five noise-free ODE pedons of ?piml_hierarchical_fit.
  sites <- br_cerrado[c(1, 400, 900, 1400, 1900), ]
  hz <- c(5, 15, 30, 60)
  pedons <- do.call(rbind, lapply(1:5, function(i) {
    y0   <- sites$soc[i]
    lam0 <- 0.02 + 0.004 * sites$twi[i]
    data.frame(pedon = paste0("P", i), depth = hz,
               soc = 0.30 * y0 + 0.70 * y0 *
                     exp(-(lam0 / 0.02) * (1 - exp(-0.02 * hz))),
               twi = sites$twi[i], ndvi = sites$ndvi[i],
               map_mm = sites$map_mm[i])
  }))
  fit <- piml_hierarchical_fit(
    pedons, "pedon", "depth", "soc",
    covariate_cols = c("twi", "ndvi", "map_mm"),
    epochs = 20L, lr = 0.05, n_steps = 2L, seed = 1L)

  gate <- al_physics_gate_piml_hierarchical(
    fit, safety_factor = 1.2, envelope_depths = c(0, 30, 60))

  # The predicted means the gate judges come from the QRF, exactly
  # as al_query() computes them internally.
  set.seed(11)
  labeled <- br_cerrado[sample(nrow(br_cerrado), 120), ]
  m <- al_fit(labeled, target = "soc",
              covariates = c("twi", "ndvi", "map_mm", "elev"),
              num.trees = 100L)
  cand <- br_cerrado[seq(2, 2025, length.out = 8), ]
  pm <- predict(m$model, data = cand[, m$covariates])$predictions

  # Each candidate is judged against ITS OWN predicted profile:
  # [min, max] over `envelope_depths`, widened by
  # (safety_factor - 1) * (max - min) on each side, and then widened
  # again to at least the range of SOC in the training pedons
  # (fit$value_range). `lo` / `hi` below are the model envelope
  # before that last step.
  env <- piml_hierarchical_predict(fit, cand, c(0, 30, 60))
  print(data.frame(pred = round(pm, 2),
                   lo   = round(apply(env, 1L, min), 2),
                   hi   = round(apply(env, 1L, max), 2),
                   keep = gate(cand, pm)))

  # Two of the eight are rejected (candidates 1 and 2): their
  # predicted means lie above both their own envelope and the
  # highest SOC in the five training pedons, although they are inside
  # the SOC range of br_cerrado as a whole. The envelope inherits
  # everything wrong with a five-pedon fit, so read the rejection
  # rate -- and sweep safety_factor -- before wiring a gate into
  # al_loop().
  print(round(range(pm), 1))
  print(round(fit$value_range, 1))
  print(round(range(br_cerrado$soc), 1))
  # \donttest{
  print(vapply(c(1, 1.2, 2, 5), function(s)
    sum(al_physics_gate_piml_hierarchical(
          fit, safety_factor = s,
          envelope_depths = c(0, 30, 60))(cand, pm)), 0))
  # }

  # The gate changes the batch: the ungated query picks candidate 2,
  # which the gate rejects, so the gated batch takes candidate 8 in
  # its place. (al_query() also clamps `n` to the number of
  # survivors, so a stricter gate can return fewer rows than asked.)
  print(al_query(m, cand, n = 3L, physics_gate = gate))
  print(al_query(m, cand, n = 3L))

  # \donttest{
  # `candidate_covariate_cols` is a positional rename, not a lookup.
  # Given in training order it reproduces the gate above; permuted,
  # it feeds rainfall into the twi input and silently flips one of
  # the eight decisions here -- no error, no warning.
  cand2 <- cand
  names(cand2)[match(c("twi", "ndvi", "map_mm"), names(cand2))] <-
    c("wetness", "greenness", "rain")
  ok  <- al_physics_gate_piml_hierarchical(
    fit, c("wetness", "greenness", "rain"),
    envelope_depths = c(0, 30, 60))
  bad <- al_physics_gate_piml_hierarchical(
    fit, c("rain", "greenness", "wetness"),
    envelope_depths = c(0, 30, 60))
  print(identical(ok(cand2, pm), gate(cand, pm)))
  print(sum(ok(cand2, pm) != bad(cand2, pm)))
  # }

  # Cost: one ODE integration per candidate per call, times
  # length(envelope_depths).  Eight rows are instant; 400 rows with
  # the default five depths took about 7 s of CPU time when this
  # example was written -- gate a subset, not a whole raster.
}
#>    pred    lo    hi  keep
#> 1 23.65  7.81 18.75 FALSE
#> 2 30.43  8.42 23.04 FALSE
#> 3 21.65  9.29 21.61  TRUE
#> 4 20.26  7.31 15.53  TRUE
#> 5 12.71  3.54  7.55  TRUE
#> 6 15.96  6.60 10.67  TRUE
#> 7 16.90  6.90 13.97  TRUE
#> 8 26.21 12.39 26.77  TRUE
#> [1] 12.7 30.4
#> [1]  5.8 22.8
#> [1]  5.0 38.4
#> [1] 6 6 8 8
#> [1] 5 4 8
#> [1] 5 4 8
#> [1] TRUE
#> [1] 1
# }
```
