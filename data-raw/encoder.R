# Load a Pillar 4 encoder by registry name, or from a local directory that
# holds encoder_q.pt and the metadata.json the training script writes
# (an encoder not yet published, e.g. tools/pretrain/edaphos-cerrado-moco-v2).
load_encoder <- function(source) {
  if (dir.exists(source)) {
    m <- jsonlite::fromJSON(file.path(source, "metadata.json"))
    foundation_weights_load(file.path(source, "encoder_q.pt"),
                            n_channels = m$n_channels,
                            feature_dim = m$feature_dim,
                            proj_dim = m$proj_dim)
  } else {
    foundation_weights_load(source, verbose = TRUE)
  }
}
