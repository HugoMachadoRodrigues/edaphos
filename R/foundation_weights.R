# Pillar 4 -- Pretrained weights distribution.
#
# Self-supervised pretraining on planetary tile stacks is heavy
# (hours of GPU time per run, gigabytes of raw input). Asking every
# `edaphos` user to reproduce that training from scratch before they
# can try the downstream fine-tuning API is the single biggest
# usability gap in Pillar 4. The three functions in this file close
# that gap:
#
#   * foundation_weights_list()      -- registry of published weights
#   * foundation_weights_download()  -- fetch + SHA-256 verify + cache
#   * foundation_weights_load()      -- restore into a MoCo v2 wrapper
#
# All artefacts are hosted publicly on **Zenodo**, so each release has
# a DOI, is discoverable via the Zenodo search API, and is archived
# indefinitely by CERN under the ESR Reproducibility Initiative. The
# GitHub release URL is also recorded as a fallback mirror for users
# on restricted networks.
#
# Storage layout
# ==============
# The default on-disk cache follows the R `rappdirs` standard:
#
#   <user_cache_dir>/edaphos/weights/<name>/
#     encoder_q.pt       (raw torch state_dict, gzip-compressed)
#     metadata.json      (channels, feature_dim, AoI, training config)
#
# Verification
# ============
# Every entry carries a SHA-256 digest that is re-computed on
# download. A mismatch raises an error rather than a warning, because
# silently loading tampered weights would compromise the
# reproducibility claim.

# ---- registry --------------------------------------------------------------

.foundation_weights_registry <- function() {
  # Hand-curated registry of published pretrained encoders. Each row
  # must carry a stable `name`, a Zenodo DOI / URL, a SHA-256 digest
  # of the encoder state_dict, and the metadata needed to rebuild
  # the in-memory `edaphos_foundation_moco` wrapper.
  #
  # When a new encoder is published, add a row here and bump the
  # package's minor version. The `url`, `doi` and `published_at`
  # fields remain NA until the Zenodo deposit is created; the
  # package consumer sees a clear "no published URL yet" error until
  # the next maintenance release wires them up.
  data.frame(
    name = c(
      "edaphos-cerrado-moco-v1",
      "edaphos-cerrado-moco-v2"
    ),
    description = c(
      paste0("MoCo v2 encoder pretrained on 50k 16x16 Cerrado tiles",
             " (SoilGrids 250m soc/clay/sand/phh2o/bdod + WorldClim 2.1",
             " monthly prec/tavg + SRTM elev/slope), aligned to a 0.01-deg",
             " grid. 31 channels in, 64-dim feature embedding out. 20000",
             " InfoNCE steps on an Apple M1 Max MPS; final InfoNCE loss ~1.64."),
      paste0("NOT PUBLISHED. Planned MoCo v2 encoder: same dataset and",
             " hyperparameters as v1 but 200000 InfoNCE steps, ten times v1's",
             " budget, to benchmark the contrastive representation against an",
             " undertrained baseline. 31 channels in, 64-dim out. This row",
             " exists so the plan is visible; its url, sha256, doi and",
             " published_at are NA and every accessor refuses with an",
             " explicit message. It previously quoted a final InfoNCE loss of",
             " ~0.4 beside v1's measured ~1.64, which reads as two numbers of",
             " equal standing when one is a measurement and the other is a",
             " hope; no loss is stated here until one is measured.")
    ),
    n_channels  = c(31L, 31L),
    feature_dim = c(64L, 64L),
    proj_dim    = c(32L, 32L),
    patch_size  = c(16L, 16L),
    aoi         = c(
      "Cerrado core (lon -53 to -43, lat -23 to -10)",
      "Cerrado core (lon -53 to -43, lat -23 to -10)"
    ),
    url         = c(
      "https://zenodo.org/records/19701276/files/encoder_q.pt",
      NA_character_           # filled after the user's Zenodo upload
    ),
    sha256      = c(
      "44ace7f78c658b6028f1cf5ccfa624023295e5576f681d0135db64726c6738e8",
      NA_character_           # filled by tools/pretrain/package_v2_for_zenodo.R
    ),
    doi         = c(
      "10.5281/zenodo.19701276",
      NA_character_           # filled after the user's Zenodo upload
    ),
    license     = c("CC-BY-4.0", "CC-BY-4.0"),
    published_at = c(
      "2026-04-22T21:59:12Z",
      NA_character_
    ),
    # v1 was published at 1.2.0, a real version from the original release run.
    # v2's entry said "4.0.0" -- a version withdrawn as unreproducible, whose
    # tag has since been deleted -- for an encoder that is not published at
    # all. NA, like every other field of that row that describes a publication
    # which has not happened.
    edaphos_version = c("1.2.0", NA_character_),
    # Where the per-channel training mean / sd vectors the encoder was
    # standardised with are published.  WITHOUT THESE THE ENCODER CANNOT BE
    # USED CORRECTLY: feeding it raw geophysical magnitudes kills roughly
    # half of its 64 backbone channels (measured), and any downstream result
    # is then produced by half a network.  foundation_weights_norm_stats()
    # reads them.
    #
    # v1's statistics are in the metadata.json deposited next to its
    # weights on 2026-04-22. Until November 2026 this registry called them
    # "unrecoverable" -- nobody had looked in the deposit -- and every
    # analysis that used v1 standardised over its own area instead.
    norm_stats_url = c(
      "https://zenodo.org/records/19701276/files/metadata.json",
      NA_character_           # v2: written next to the weights at packaging
    ),
    norm_stats_status = c(
      "published",
      "pending"
    ),
    # Whether the encoder exists. "planned" rows describe a deposit that has
    # not happened: their url, sha256, doi and published_at are NA, and
    # foundation_weights_list() leaves them out unless asked. Without this
    # column the only signal was "NOT PUBLISHED" inside a free-text field.
    status = c("published", "planned"),
    stringsAsFactors = FALSE
  )
}

#' Catalogue of pretrained Pillar 4 encoders
#'
#' Returns a data frame describing every pretrained encoder published
#' by the `edaphos` project: its name, the Zenodo DOI, the raster
#' AoI it was trained on, the number of input channels it expects,
#' the feature dimension of its embeddings, and the SHA-256 digest
#' of the hosted artefact.
#'
#' New encoders are added by the `edaphos` maintainers on each minor
#' release and propagated through the package. Users with bespoke
#' pretrained encoders can bypass the registry entirely by passing a
#' local `.pt` path to [foundation_weights_load()] — but a bare state
#' dict carries no shape metadata, so that route additionally requires
#' `n_channels`, `feature_dim` and `proj_dim`. For registered
#' encoders those three come from the columns below.
#'
#' @param include_planned Logical. `FALSE` (default) lists only encoders that
#'   have been published and can be downloaded. `TRUE` also lists planned
#'   ones, whose `url`, `sha256`, `doi` and `published_at` are `NA` and whose
#'   accessors refuse with an explicit message.
#' @return A data frame; one row per registered encoder, with a `status`
#'   column (`"published"` or `"planned"`).
#' @examples
#' reg <- foundation_weights_list()
#' print(reg[, c("name", "n_channels", "feature_dim", "proj_dim",
#'               "norm_stats_status")])
#'
#' # Planned encoders are listed only on request; they cannot be fetched.
#' all_reg <- foundation_weights_list(include_planned = TRUE)
#' print(all_reg[, c("name", "status")])
#'
#' # `norm_stats_status` is not cosmetic: an encoder is only used
#' # correctly on inputs standardised with its own training statistics,
#' # which foundation_weights_norm_stats() returns.
#' @export
foundation_weights_list <- function(include_planned = FALSE) {
  stopifnot(is.logical(include_planned), length(include_planned) == 1L,
            !is.na(include_planned))
  reg <- .foundation_weights_registry()
  if (!include_planned) reg <- reg[reg$status == "published", , drop = FALSE]
  rownames(reg) <- NULL
  reg
}

# ---- cache directory -------------------------------------------------------

.foundation_weights_cache_dir <- function(cache_dir = NULL, name = NULL) {
  root <- cache_dir %||% tools::R_user_dir("edaphos", which = "cache")
  root <- file.path(root, "weights")
  if (!is.null(name)) root <- file.path(root, name)
  dir.create(root, recursive = TRUE, showWarnings = FALSE)
  root
}

.foundation_weights_entry <- function(name) {
  reg <- .foundation_weights_registry()
  m   <- reg[reg$name == name, , drop = FALSE]
  if (nrow(m) != 1L) {
    stop("Unknown pretrained encoder '", name,
         "'. Run foundation_weights_list() to see available names.",
         call. = FALSE)
  }
  m
}

.sha256_file <- function(path) {
  if (!requireNamespace("digest", quietly = TRUE)) {
    # Fallback: base tools::md5sum is the only base-R hash; we use
    # digest::digest(..., algo = "sha256") when available, otherwise
    # emit a warning and skip verification.
    warning("Install `digest` to verify downloaded weights ",
             "(install.packages('digest')). Skipping SHA-256 check.",
             call. = FALSE)
    return(NA_character_)
  }
  digest::digest(file = path, algo = "sha256")
}

# ---- download --------------------------------------------------------------

#' Download a pretrained Pillar 4 encoder from Zenodo
#'
#' Fetches a named pretrained encoder from its registered URL (a
#' public Zenodo deposit), verifies its SHA-256 digest against the
#' registry, and caches the result under the user's standard cache
#' directory so subsequent calls are instantaneous.
#'
#' The cache directory defaults to
#' `tools::R_user_dir("edaphos", which = "cache") / weights / <name>`.
#' Override via `cache_dir` if you need to share the download across
#' users on a shared HPC filesystem, or to redirect the cache away
#' from a quota-limited home directory.
#'
#' @param name Character — a name from [foundation_weights_list()].
#' @param cache_dir Optional directory override.
#' @param overwrite Logical — if `TRUE`, re-download even when a
#'   cached copy exists.
#' @param timeout_sec Network timeout for the download request. The
#'   encoder artefacts are typically 1–5 MB, so 300 s is a comfortable
#'   ceiling.
#' @param verbose Logical — print progress messages.
#' @return A named list with:
#' \describe{
#'   \item{path}{Local path to the cached `.pt` state dict.}
#'   \item{metadata}{Local path to the `metadata.json` sidecar.}
#'   \item{entry}{The registry row (a one-row data frame).}
#' }
#' @seealso [foundation_weights_load()], [foundation_weights_list()].
#' @examplesIf interactive() && requireNamespace("torch", quietly = TRUE) && torch::torch_is_installed()
#' # Needs network access to Zenodo. `cache_dir` is the session's temporary
#' # directory here; leave it out to keep the file between sessions.
#' cache <- file.path(tempdir(), "edaphos-cache")
#' loc <- foundation_weights_download("edaphos-cerrado-moco-v1",
#'                                    cache_dir = cache, verbose = TRUE)
#'
#' # This function only fetches and SHA-256-verifies the file; it
#' # builds no encoder. `loc$path` is a bare state dict, and loading
#' # from a *path* cannot infer the encoder geometry, so the three
#' # shapes are mandatory. They live in the registry row that came
#' # back alongside the file:
#' moco <- foundation_weights_load(loc$path,
#'                                 n_channels  = loc$entry$n_channels,
#'                                 feature_dim = loc$entry$feature_dim,
#'                                 proj_dim    = loc$entry$proj_dim)
#'
#' # Equivalent, and the idiomatic route: pass the registry *name*
#' # and the download (or cache hit) and the shape lookup both happen
#' # for you. Call foundation_weights_download() directly only when
#' # you want the file itself — to stage it on an offline machine, or
#' # to pre-warm a shared cache_dir.
#' moco <- foundation_weights_load("edaphos-cerrado-moco-v1",
#'                                 cache_dir = file.path(tempdir(),
#'                                                       "edaphos-cache"))
#'
#' # Check what you got before you trust it, and standardise your inputs
#' # with the encoder's own training statistics.
#' print(loc$entry$norm_stats_status)   # "published"
#' ns <- foundation_weights_norm_stats("edaphos-cerrado-moco-v1",
#'                                     cache_dir = cache)
#' @export
foundation_weights_download <- function(name,
                                          cache_dir = NULL,
                                          overwrite = FALSE,
                                          timeout_sec = 300L,
                                          verbose = FALSE) {
  entry <- .foundation_weights_entry(name)
  if (is.na(entry$url) || !nzchar(entry$url)) {
    stop("Registered entry '", name, "' has no published URL yet ",
         "(this encoder is scheduled for a future release). ",
         "Check foundation_weights_list() for alternatives.",
         call. = FALSE)
  }
  dest_dir <- .foundation_weights_cache_dir(cache_dir, name)
  pt_path    <- file.path(dest_dir, "encoder_q.pt")
  meta_path  <- file.path(dest_dir, "metadata.json")

  need_download <- isTRUE(overwrite) || !file.exists(pt_path)
  if (need_download) {
    if (verbose) {
      message(sprintf("[foundation-weights] downloading %s  (%s)",
                       name, entry$url))
    }
    req <- httr2::request(entry$url)
    req <- httr2::req_timeout(req, timeout_sec)
    req <- httr2::req_retry(req, max_tries = 3L,
                              backoff = function(i) 2 ^ i)
    # Handle the status here rather than let httr2 throw: its default turns
    # every 4xx/5xx into an error before this code sees it, which left the
    # check below unreachable and could leave the error body cached under
    # the weights' file name.
    req <- httr2::req_error(req, is_error = function(resp) FALSE)
    resp <- httr2::req_perform(req, path = pt_path)
    if (httr2::resp_status(resp) >= 400L) {
      unlink(pt_path)
      stop("Download of '", name, "' failed with HTTP status ",
           httr2::resp_status(resp), ".", call. = FALSE)
    }
  } else if (verbose) {
    message("[foundation-weights] cache hit: ", pt_path)
  }

  # SHA-256 verification (best-effort; warns if `digest` missing).
  if (!is.na(entry$sha256) && nzchar(entry$sha256)) {
    got <- .sha256_file(pt_path)
    if (!is.na(got) && !identical(got, entry$sha256)) {
      unlink(pt_path)
      stop("SHA-256 mismatch for '", name, "': expected ",
           entry$sha256, ", got ", got, ". Cached copy deleted; ",
           "re-run with overwrite = TRUE once the registry is updated.",
           call. = FALSE)
    }
  }

  # Best-effort download of the metadata sidecar. Every published
  # Zenodo entry ships a `metadata.json` next to the weights (its URL is
  # the registry's `norm_stats_url`); missing sidecars are tolerated
  # (we fall back to the registry row itself).
  if (!file.exists(meta_path)) {
    meta_url <- .foundation_weights_meta_url(entry)
    if (!is.na(meta_url)) {
      meta_resp <- tryCatch(
        httr2::req_perform(
          httr2::req_timeout(httr2::request(meta_url), timeout_sec),
          path = meta_path
        ),
        error = function(e) NULL
      )
      if (!is.null(meta_resp) &&
          httr2::resp_status(meta_resp) < 400L) {
        if (verbose) {
          message("[foundation-weights] metadata sidecar cached")
        }
      } else if (file.exists(meta_path)) {
        unlink(meta_path)
      }
    }
  }

  list(path = pt_path, metadata = meta_path, entry = entry)
}

# URL of the `metadata.json` sidecar of a registry row: the row's
# `norm_stats_url` when it has one, otherwise the file of that name in
# the same deposit directory as the weights. (Deriving it by swapping
# the weights' extension gave `encoder_q.json`, a file that does not
# exist in the deposit.)
.foundation_weights_meta_url <- function(entry) {
  nsu <- entry$norm_stats_url
  if (length(nsu) == 1L && !is.na(nsu) && nzchar(nsu)) return(nsu)
  url <- entry$url
  if (length(url) != 1L || is.na(url) ||
      !grepl("/[^/]+\\.pt(\\.gz)?$", url)) return(NA_character_)
  sub("/[^/]+\\.pt(\\.gz)?$", "/metadata.json", url)
}

# ---- load ------------------------------------------------------------------

#' Load a pretrained encoder into an `edaphos_foundation_moco` wrapper
#'
#' Restores a pretrained MoCo v2 encoder from a `.pt` state-dict file
#' (or by name from the published registry) into an in-memory
#' `edaphos_foundation_moco` object that is **shape-compatible** with
#' the output of [foundation_moco_pretrain_tiles()]. The restored
#' object is ready to feed into [foundation_moco_embed()],
#' [foundation_fit_classifier()] or [foundation_fit_regressor()]
#' without any additional plumbing.
#'
#' @param source Either a character name registered in
#'   [foundation_weights_list()] — in which case the encoder is
#'   downloaded (cached) via [foundation_weights_download()] — or a
#'   path to a local `.pt` file. The local-path branch is taken
#'   whenever `file.exists(source)`, and there is then no registry row
#'   to consult, so `n_channels`, `feature_dim` and `proj_dim` must
#'   all be supplied; omitting any of them is an error.
#' @param n_channels,feature_dim,proj_dim Integers. **Required** when
#'   `source` is a local path, where they must describe the shape the
#'   `.pt` file was saved from — a mismatch surfaces as a tensor-size
#'   error from `load_state_dict()`, not as a silent reshape. Optional
#'   when `source` is a registry name, in which case each unsupplied
#'   value defaults to the registry row.
#' @param cache_dir,overwrite,verbose Forwarded to
#'   [foundation_weights_download()] when `source` is a registry
#'   name.
#' @return An `edaphos_foundation_moco` object with a populated
#'   `$encoder_q` (the query encoder; the momentum encoder is not
#'   restored because it is only needed during training).
#' @examples
#' # The registry route needs a network download from Zenodo, so it only
#' # runs in an interactive session. It fills the three shapes from the registry
#' # row, so they are the one thing you do not have to pass.
#' @examplesIf interactive() && requireNamespace("torch", quietly = TRUE) && torch::torch_is_installed()
#' moco <- foundation_weights_load("edaphos-cerrado-moco-v1",
#'                                 cache_dir = file.path(tempdir(),
#'                                                       "edaphos-cache"))
#' # v1 expects 31 channels in the registry's band order; `patches`
#' # must be a numeric (N, 31, 16, 16) array, standardised with the
#' # encoder's training mean / sd (foundation_weights_norm_stats()).
#' # Noise stands in for patches here.
#' patches <- array(rnorm(4 * 31 * 16 * 16), dim = c(4, 31, 16, 16))
#' emb <- foundation_moco_embed(moco, patches)
#' @examples
#' \donttest{
#' # The local-path route is offline, and is also how you reload your
#' # own encoders. It is shown here end to end on a throwaway model.
#' if (requireNamespace("torch", quietly = TRUE) &&
#'     isTRUE(torch::torch_is_installed())) {
#'
#' # A 3-step fit on random noise. This is plumbing, not a model: it
#' # has learned nothing and its embeddings are meaningless. A usable
#' # encoder needs a real tile corpus and thousands of steps — see
#' # foundation_moco_pretrain_tiles().
#' set.seed(42)
#' patches <- array(stats::rnorm(24L * 5L * 8L * 8L), dim = c(24L, 5L, 8L, 8L))
#' set.seed(1)
#' fit <- foundation_moco_pretrain(patches, feature_dim = 16L, proj_dim = 8L,
#'                                 batch_size = 8L, epochs = 3L, seed = 1L)
#' pt <- tempfile(fileext = ".pt")
#' torch::torch_save(fit$encoder_q$state_dict(), pt)
#'
#' # A `.pt` is a bare state dict: it fixes the tensor sizes but records
#' # nothing about what they mean, so all three shapes are mandatory here
#' # and must match what was saved.
#' moco <- foundation_weights_load(pt, n_channels = 5L,
#'                                 feature_dim = 16L, proj_dim = 8L)
#' print(c(n_channels = moco$n_channels, feature_dim = moco$feature_dim,
#'         proj_dim = moco$proj_dim))
#'
#' # Only encoder_q is restored, and it comes back in eval() mode, so the
#' # reloaded copy reproduces the source object's embeddings exactly.
#' print(all.equal(foundation_moco_embed(moco, patches),
#'                 foundation_moco_embed(fit, patches)))
#'
#' # Omitting the shapes is a refusal, not a default. Note that this is
#' # what `foundation_weights_load(loc$path)` would hit after a
#' # foundation_weights_download() — pass loc$entry's shapes, or skip
#' # the download and load by name.
#' print(tryCatch(foundation_weights_load(pt), error = conditionMessage))
#' unlink(pt)
#' }
#' }
#' @export
foundation_weights_load <- function(source,
                                      n_channels  = NULL,
                                      feature_dim = NULL,
                                      proj_dim    = NULL,
                                      cache_dir   = NULL,
                                      overwrite   = FALSE,
                                      verbose     = FALSE) {
  # `torch` is required only to instantiate the encoder.  Resolving the
  # registry, downloading and verifying the artefact, and validating the
  # caller's arguments are all pure R, so they run first: a user without
  # torch gets the error that actually describes what they did wrong.
  if (is.character(source) && length(source) == 1L &&
      !file.exists(source)) {
    loc <- foundation_weights_download(source, cache_dir = cache_dir,
                                          overwrite = overwrite,
                                          verbose = verbose)
    pt_path <- loc$path
    entry   <- loc$entry
    n_channels  <- n_channels  %||% entry$n_channels
    feature_dim <- feature_dim %||% entry$feature_dim
    proj_dim    <- proj_dim    %||% entry$proj_dim
  } else {
    stopifnot(is.character(source), length(source) == 1L,
              file.exists(source))
    pt_path <- source
    if (is.null(n_channels) || is.null(feature_dim) ||
        is.null(proj_dim)) {
      stop("Loading from a local path requires `n_channels`, ",
           "`feature_dim` and `proj_dim` to be supplied explicitly.",
           call. = FALSE)
    }
    entry <- NULL
  }

  stopifnot(is.numeric(n_channels), is.numeric(feature_dim),
            is.numeric(proj_dim))
  n_channels  <- as.integer(n_channels)
  feature_dim <- as.integer(feature_dim)
  proj_dim    <- as.integer(proj_dim)

  .moco_require_torch()

  EncCtor <- .moco_build_encoder()
  enc_q <- EncCtor(in_channels = n_channels,
                    feature_dim = feature_dim,
                    proj_dim    = proj_dim)
  state <- torch::torch_load(pt_path)
  enc_q$load_state_dict(state)
  enc_q$eval()

  structure(
    list(
      encoder_q   = enc_q,
      feature_dim = feature_dim,
      proj_dim    = proj_dim,
      n_channels  = n_channels,
      source      = if (is.null(entry)) pt_path else entry$name,
      registry    = entry
    ),
    class = "edaphos_foundation_moco"
  )
}


#' Training normalisation statistics of a pretrained encoder
#'
#' An encoder sees its inputs standardised, channel by channel, with the
#' mean and standard deviation of the stack it was trained on. Using it on
#' inputs standardised any other way changes what it computes. This
#' function returns those statistics so they can be passed to
#' [foundation_embed_at_coords()] (as `dataset`) or applied by hand.
#'
#' @param source A registry name from [foundation_weights_list()] (the
#'   statistics are read from the published `metadata.json` and cached), or
#'   the path to a local encoder directory holding a `metadata.json`
#'   written by the training script.
#' @param cache_dir The same cache root as [foundation_weights_download()]:
#'   the file is kept in `<cache_dir>/weights/<name>/`, next to the weights,
#'   and is not downloaded again if the weights were. Defaults to the
#'   package's user cache.
#' @return A list with `means`, `sds` and `layer_names` (one entry per
#'   input channel), `patch_size`, `n_channels`, the training `aoi` and
#'   `target_res`, `normalisation_source = "training"`, and `source`.
#' @export
#' @examplesIf interactive()
#' # Needs network access to Zenodo; cached in the session's temporary
#' # directory here.
#' ns <- foundation_weights_norm_stats("edaphos-cerrado-moco-v1",
#'                                     cache_dir = file.path(tempdir(),
#'                                                           "edaphos-cache"))
#' head(data.frame(layer = ns$layer_names, mean = ns$means, sd = ns$sds))
foundation_weights_norm_stats <- function(source,
                                          cache_dir = NULL) {
  stopifnot(is.character(source), length(source) == 1L, !is.na(source))
  if (dir.exists(source)) {
    path <- file.path(source, "metadata.json")
    if (!file.exists(path))
      stop("no metadata.json in '", source, "'.", call. = FALSE)
  } else {
    reg <- .foundation_weights_registry()
    row <- reg[reg$name == source, , drop = FALSE]
    if (!nrow(row))
      stop("'", source, "' is neither a directory nor a registered encoder; ",
           "see foundation_weights_list().", call. = FALSE)
    if (!identical(row$norm_stats_status, "published") ||
        is.na(row$norm_stats_url))
      stop("the training statistics of '", source, "' are not published (",
           "norm_stats_status = '", row$norm_stats_status, "').",
           call. = FALSE)
    path <- file.path(.foundation_weights_cache_dir(cache_dir, source),
                      "metadata.json")
    if (!file.exists(path)) {
      ok <- tryCatch(utils::download.file(row$norm_stats_url, path,
                                          mode = "wb", quiet = TRUE),
                     error = function(e) 1L)
      if (!identical(ok, 0L)) {
        unlink(path)
        stop("could not download ", row$norm_stats_url, call. = FALSE)
      }
    }
  }
  m <- jsonlite::fromJSON(path, simplifyVector = TRUE)
  if (is.null(m$means) || is.null(m$sds) ||
      length(m$means) != length(m$sds))
    stop("'", path, "' carries no usable means / sds.", call. = FALSE)
  list(means = as.numeric(m$means),
       sds = pmax(as.numeric(m$sds), .Machine$double.eps),
       layer_names = m$layer_names, patch_size = as.integer(m$patch_size),
       n_channels = as.integer(m$n_channels), aoi = m$aoi,
       target_res = m$target_res, normalisation_source = "training",
       source = path)
}
