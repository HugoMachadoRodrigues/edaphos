# Pillar 9 -- torch/autograd DDPM with a 2-D U-Net denoiser.
#
# Replaces the earlier ELM-style MLP with a real conv-U-Net that
# respects the spatial structure of soil-map patches.
#
# Architecture
# ------------
#   (channel widths as built by .torch_ddpm_fit(), base_ch = 8; the
#   `hidden` argument of dm_fit() sets time_dim, not these widths)
#   Encoder:
#     Conv2d(1 -> 8, 3x3) -> GELU -> Conv2d(8 -> 8, 3x3) -> GELU
#     AvgPool(2)  (skip1)
#     Conv2d(8 -> 16, 3x3) -> GELU -> Conv2d(16 -> 16, 3x3) -> GELU
#     AvgPool(2)  (skip2)
#   Bottleneck:
#     Conv2d(16 -> 32, 3x3) -> GELU + time-embedding bias
#   Decoder:
#     UpsampleNN -> Conv2d(32 -> 16) -> cat(skip2) -> Conv2d(32 -> 16)
#     UpsampleNN -> Conv2d(16 -> 8) -> cat(skip1) -> Conv2d(16 -> 8)
#     Conv2d(8 -> 1, 1x1)
#   Time embedding:
#     sinusoidal(time_dim) -> MLP(time_dim, 4 * time_dim, 32)  broadcast
#     add to the bottleneck feature map.
#   Conditioning:
#     Linear(cond_dim -> 8) -> broadcast add to the first encoder
#     block (classifier-free style; dropout to 0 with prob 0.1 during
#     training to enable unconditional sampling at inference).

# ---------------------------------------------------------------------------
# Time embedding
# ---------------------------------------------------------------------------

.torch_sinusoidal_embed <- function(t_scalar, dim) {
  # t_scalar: a 0-d tensor (one time for the whole batch) or a 1-d tensor
  # of per-sample times. Returns (dim) or (batch, dim) respectively.
  half <- dim %/% 2L
  freqs <- torch::torch_exp(
    -log(10000) * torch::torch_arange(0, half - 1L,
                                      device = t_scalar$device) / half
  )
  if (t_scalar$dim() == 0L) {
    args <- t_scalar * freqs
    return(torch::torch_cat(list(torch::torch_sin(args),
                                 torch::torch_cos(args)), dim = 1L))
  }
  args <- t_scalar$unsqueeze(2L) * freqs$unsqueeze(1L)
  torch::torch_cat(list(torch::torch_sin(args), torch::torch_cos(args)),
                   dim = 2L)
}

# ---------------------------------------------------------------------------
# U-Net module
# ---------------------------------------------------------------------------

.torch_ddpm_unet <- function(H, W, cond_dim = 0L, time_dim = 16L,
                                base_ch = 8L) {
  torch::nn_module(
    "edaphos_ddpm_unet",
    initialize = function() {
      self$time_dim <- time_dim
      self$cond_dim <- cond_dim
      # Time MLP
      self$time_mlp <- torch::nn_sequential(
        torch::nn_linear(time_dim, 4L * time_dim),
        torch::nn_gelu(),
        torch::nn_linear(4L * time_dim, 4L * base_ch)
      )
      # Optional conditioning projection (cond_dim -> base_ch)
      if (cond_dim > 0L) {
        self$cond_proj <- torch::nn_linear(cond_dim, base_ch)
      }
      # Encoder
      self$enc1a <- torch::nn_conv2d(1L,         base_ch,      3L, padding = 1L)
      self$enc1b <- torch::nn_conv2d(base_ch,    base_ch,      3L, padding = 1L)
      self$enc2a <- torch::nn_conv2d(base_ch,    2L * base_ch, 3L, padding = 1L)
      self$enc2b <- torch::nn_conv2d(2L*base_ch, 2L * base_ch, 3L, padding = 1L)
      # Bottleneck
      self$bot_a <- torch::nn_conv2d(2L*base_ch, 4L * base_ch, 3L, padding = 1L)
      # Decoder
      self$up2   <- torch::nn_conv2d(4L*base_ch, 2L * base_ch, 3L, padding = 1L)
      self$up2b  <- torch::nn_conv2d(4L*base_ch, 2L * base_ch, 3L, padding = 1L)
      self$up1   <- torch::nn_conv2d(2L*base_ch, base_ch,      3L, padding = 1L)
      self$up1b  <- torch::nn_conv2d(2L*base_ch, base_ch,      3L, padding = 1L)
      self$out   <- torch::nn_conv2d(base_ch,    1L,           1L)

      self$pool  <- torch::nn_avg_pool2d(2L)
      self$H <- H;  self$W <- W
      self$base_ch <- base_ch
    },
    forward = function(x, t_scalar, cond = NULL, cond_keep = NULL) {
      # x: (batch, 1, H, W); t_scalar: normalised timestep, a 0-d tensor
      # shared by the batch or a 1-d tensor with one value per sample.
      # cond: (batch, cond_dim) or NULL. cond_keep: optional (batch) 0/1
      # tensor; 0 drops that sample's conditioning (classifier-free
      # training), exactly as passing cond = NULL for it would.
      temb <- .torch_sinusoidal_embed(t_scalar, self$time_dim)
      if (temb$dim() == 1L) temb <- temb$unsqueeze(1L)
      temb <- self$time_mlp(temb)                # (1 or batch, 4*base_ch)
      # Inject conditioning by adding cond_proj to the first encoder
      if (!is.null(cond) && self$cond_dim > 0L) {
        c_emb <- self$cond_proj(cond)            # (batch, base_ch)
        if (!is.null(cond_keep)) c_emb <- c_emb * cond_keep$unsqueeze(2L)
      }

      h1 <- torch::nnf_gelu(self$enc1a(x))
      if (!is.null(cond) && self$cond_dim > 0L) {
        h1 <- h1 + c_emb$unsqueeze(3L)$unsqueeze(4L)
      }
      h1 <- torch::nnf_gelu(self$enc1b(h1))     # (batch, base_ch, H, W)
      p1 <- self$pool(h1)                         # (batch, base_ch, H/2, W/2)
      h2 <- torch::nnf_gelu(self$enc2a(p1))
      h2 <- torch::nnf_gelu(self$enc2b(h2))
      p2 <- self$pool(h2)
      b  <- torch::nnf_gelu(self$bot_a(p2))
      # Add time embedding (broadcast across spatial dims)
      temb_b <- temb$unsqueeze(3L)$unsqueeze(4L)  # (1, 4*base_ch, 1, 1)
      b <- b + temb_b
      # Decoder with skip connections
      u2 <- torch::nnf_interpolate(b, size = h2$shape[3:4],
                                      mode = "nearest")
      u2 <- torch::nnf_gelu(self$up2(u2))
      u2 <- torch::torch_cat(list(u2, h2), dim = 2L)
      u2 <- torch::nnf_gelu(self$up2b(u2))
      u1 <- torch::nnf_interpolate(u2, size = h1$shape[3:4],
                                      mode = "nearest")
      u1 <- torch::nnf_gelu(self$up1(u1))
      u1 <- torch::torch_cat(list(u1, h1), dim = 2L)
      u1 <- torch::nnf_gelu(self$up1b(u1))
      self$out(u1)  # (batch, 1, H, W) -- predicted noise
    }
  )()
}

# ---------------------------------------------------------------------------
# Torch DDPM fit
# ---------------------------------------------------------------------------

.torch_ddpm_fit <- function(stack, conditioning, n_steps, epochs, hidden,
                                lr, seed, device_pref, cond_drop = 0.1,
                                batch_size = NULL) {
  if (!is.null(seed)) {
    set.seed(seed); torch::torch_manual_seed(seed)
  }
  device_str <- if (identical(device_pref, "mps") &&
                      torch::backends_mps_is_available()) "mps"
                 else if (identical(device_pref, "cuda") &&
                             torch::cuda_is_available()) "cuda"
                 else "cpu"
  dev <- torch::torch_device(device_str)

  n_patches <- dim(stack)[1L]; H <- dim(stack)[2L]; W <- dim(stack)[3L]
  cond_dim <- if (is.null(conditioning)) 0L else ncol(conditioning)
  if (is.null(conditioning)) conditioning <- matrix(0, n_patches, 0L)

  # Standardise patches
  patches_flat <- matrix(stack, nrow = n_patches, ncol = H * W)
  mu <- mean(patches_flat); sd_ <- stats::sd(patches_flat)
  if (sd_ < 1e-6) sd_ <- 1
  patches_z <- (patches_flat - mu) / sd_
  patches_arr <- array(patches_z, dim = c(n_patches, 1L, H, W))

  x_t_full <- torch::torch_tensor(patches_arr, dtype = torch::torch_float(),
                                      device = dev)
  cond_t <- if (cond_dim > 0L)
    torch::torch_tensor(conditioning, dtype = torch::torch_float(),
                          device = dev)
  else NULL

  sched <- dm_cosine_schedule(n_steps = n_steps)
  sqrt_ab  <- torch::torch_tensor(sched$sqrt_alphabar,
                                     dtype = torch::torch_float(),
                                     device = dev)
  sqrt_1ab <- torch::torch_tensor(sched$sqrt_one_minus_alphabar,
                                      dtype = torch::torch_float(),
                                      device = dev)

  net <- .torch_ddpm_unet(H, W, cond_dim = cond_dim,
                             time_dim = hidden, base_ch = 8L)
  net$to(device = dev)
  opt <- torch::optim_adam(net$parameters, lr = lr)
  history <- numeric(epochs)

  nb <- if (is.null(batch_size)) n_patches else
    min(as.integer(batch_size), n_patches)
  for (ep in seq_len(epochs)) {
    opt$zero_grad()
    # The minibatch: every patch when batch_size is NULL (the original
    # full-batch behaviour, drawing nothing extra from the RNG).
    b_r   <- if (nb == n_patches) seq_len(n_patches) else
      sample.int(n_patches, nb)
    b_idx <- torch::torch_tensor(b_r, dtype = torch::torch_long(),
                                 device = dev)
    # Sample t uniformly
    t_ix <- sample.int(n_steps, nb, replace = TRUE)
    # Sample noise
    eps  <- torch::torch_randn(c(nb, 1L, H, W), device = dev)
    t_idx_t <- torch::torch_tensor(t_ix, dtype = torch::torch_long(),
                                       device = dev)
    sqrt_ab_i  <- sqrt_ab[t_idx_t]$reshape(c(nb, 1L, 1L, 1L))
    sqrt_1ab_i <- sqrt_1ab[t_idx_t]$reshape(c(nb, 1L, 1L, 1L))
    x_t_batch <- sqrt_ab_i * x_t_full[b_idx, , , , drop = FALSE] +
      sqrt_1ab_i * eps

    # Per-sample normalised times, one forward pass for the whole batch.
    t_norm <- t_idx_t$to(dtype = torch::torch_float()) / n_steps
    cond_drop_mask <- if (cond_dim > 0L)
      stats::rbinom(nb, 1L, prob = 1 - cond_drop)
    else rep(1L, nb)
    keep_t <- torch::torch_tensor(cond_drop_mask, dtype = torch::torch_float(),
                                  device = dev)
    pred_eps <- net(x_t_batch, t_scalar = t_norm,
                    cond = if (!is.null(cond_t)) cond_t[b_idx, , drop = FALSE],
                    cond_keep = keep_t)
    loss <- torch::nnf_mse_loss(pred_eps, eps)
    loss$backward()
    opt$step()
    history[ep] <- as.numeric(loss$detach()$to(device = "cpu"))
    if (is.finite(history[ep]) && history[ep] < 1e-6) break
  }

  structure(list(
    backend = "torch",
    net = net, schedule = sched,
    H = H, W = W, n_patches = n_patches, cond_dim = cond_dim,
    mu = mu, sd = sd_, device = device_str,
    history = history[history > 0 | is.na(history)],
    T = n_steps, hidden = hidden, lr = lr, batch_size = nb
  ), class = "edaphos_dm_fit")
}

# ---------------------------------------------------------------------------
# Torch DDPM ancestral sampling
# ---------------------------------------------------------------------------

.torch_ddpm_sample <- function(fit, n_samples, conditioning, seed) {
  if (!is.null(seed)) {
    set.seed(seed); torch::torch_manual_seed(seed)
  }
  dev <- torch::torch_device(fit$device)
  H <- fit$H; W <- fit$W; n_steps <- fit$schedule$T
  if (is.null(conditioning) || fit$cond_dim == 0L) {
    cond_t <- NULL
  } else {
    stopifnot(nrow(conditioning) == n_samples,
               ncol(conditioning) == fit$cond_dim)
    cond_t <- torch::torch_tensor(conditioning,
                                      dtype = torch::torch_float(),
                                      device = dev)
  }

  # Ancestral sampling with x_0 clipping, mirroring the pure-R
  # `dm_sample()`.  The compact reverse step multiplies the iterate by
  # 1 / sqrt(alpha_t) every step, and only an exact eps_hat cancels
  # that growth; anything less diverges in scale.  This backend learns
  # the *shape* of the field well (generated lag-1 autocorrelation
  # tracks the data), which made the failure easy to miss -- the
  # samples were correctly structured and ~250x too large.
  # See Ho et al. (2020) sec. 3.3 and eq. 7.
  clip <- 4
  x <- torch::torch_randn(c(n_samples, 1L, H, W), device = dev)
  for (t in seq(n_steps, 1, by = -1L)) {
    at   <- fit$schedule$alphas[t]
    abt  <- fit$schedule$alphabar[t]
    abtm <- if (t > 1L) fit$schedule$alphabar[t - 1L] else 1
    beta_t <- fit$schedule$betas[t]
    sigma_t <- if (t > 1L) sqrt(beta_t * (1 - abtm) / (1 - abt)) else 0
    t_norm <- torch::torch_tensor(t / n_steps, dtype = torch::torch_float(),
                                      device = dev)
    eps_hat <- torch::with_no_grad(fit$net(x, t_scalar = t_norm,
                                           cond = cond_t))
    x0 <- (x - sqrt(1 - abt) * eps_hat) / sqrt(abt)
    x0 <- x0$clamp(min = -clip, max = clip)

    mu_t <- (sqrt(abtm) * beta_t / (1 - abt)) * x0 +
            (sqrt(at) * (1 - abtm) / (1 - abt)) * x

    x <- if (t > 1L) mu_t + sigma_t * torch::torch_randn_like(x) else mu_t
  }
  out_arr <- as.array(x$detach()$to(device = "cpu"))
  out_arr <- out_arr[, 1L, , , drop = FALSE]       # drop channel axis
  out_arr <- array(out_arr, dim = c(n_samples, H, W))
  # Un-standardise
  out_arr * fit$sd + fit$mu
}
