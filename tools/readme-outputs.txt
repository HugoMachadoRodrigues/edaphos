===== pillar1_adjset =====
map_mm, slope, twi

===== pillar1_fit =====
<edaphos_causal_effect>
  ndvi -> soc   (estimator: lm)
  adjustment set : {map_mm, slope, twi}
  direct effect  : 18.43   (95% CI: 14.61, 22.25)
  naive effect   : 49.36   (un-adjusted lm; adjusted - naive = -30.93)

===== pillar2_param =====
<edaphos_piml_profile>
  dy/dz = -lambda0 * exp(-mu*z) * (y - y_inf)
  lambda0 = 0.004409  mu = 0.003333
  y0      = 19.9      y(Inf) = 180.5      (kappa = 1.32)
  y_inf   = 238.8     (ODE coordinate, not the attained value)
  n obs   = 4 (point)        rmse = 3.548
  converged = TRUE 
  NOTE: the deepest horizon (36 cm) has travelled only 19% of the
        way to y(Inf), so the deep value is an extrapolation, not an
        estimate. Do not read it as a parent-material value.

===== pillar2_neural =====
<edaphos_piml_neural_ode>
  dy/dz = f_theta(z, y), MLP hidden = 16 -> 16 
  n obs = 4  rmse = 1.38  final loss = 0.008627

===== pillar3_fit =====
<edaphos_temporal_convlstm>
  input_dim = 2   hidden = [12, 6]   kernel = 3
  return_sequence = TRUE   epochs = 120   final loss = 0.007865

===== pillar4_fit =====
<edaphos_foundation_simclr> (experimental; Pillar 4 scaffold)
  in_channels = 5  feature_dim = 16  proj_dim = 8
  batch = 32  temperature = 0.2
  epochs = 40  final loss = 2.84

===== pillar5_model =====
<edaphos_al_model>
  target     : soc 
  covariates : elev, slope, twi, map_mm, ndvi 
  coords     : x, y 
  n labeled  : 70 
  iterations : 9 
  last RMSE  : 5.507 

===== pillar5_history_tail =====
   iter n_labeled rmse_oob mean_uncertainty
6     5        50 4.952449           19.160
7     6        55 5.149447           17.736
8     7        60 5.237052           20.690
9     8        65 5.358029           20.042
10    9        70 5.507107           20.526

===== pillar6_fit =====
<edaphos_quantum_krr>
  n_qubits = 3   reps = 2   lambda = 0.1
  n_train  = 140   training RMSE = 0.6431

===== pillar6_acc =====
test accuracy: 0.72  (60 test samples)

