# ---------------------------------------------------------------------------
# data-raw/cerrado_domain.R
#
# One definition of "the Cerrado" for every record-level sample.
#
# The 1,095-profile benchmark was always clipped to the IBGE biome polygon
# (data-raw/case_cerrado_prepare.R). The topsoil extract behind the causal
# analysis and the multi-horizon extract behind the depth analysis were not:
# both were WFS requests over a rectangle, and 59% and 74% of their profiles
# fell outside the biome. Every builder now calls in_cerrado() on its
# coordinates, so all three samples share the same domain.
#
# The polygon is IBGE's 1:250,000 biome map (2019 edition) via geobr, in
# WGS 84. It is cached under data-raw/build/geo so later runs need no network.
# ---------------------------------------------------------------------------

cerrado_polygon <- function(cache = "data-raw/build/geo/cerrado_ibge_2019.gpkg") {
  if (file.exists(cache)) return(sf::st_read(cache, quiet = TRUE))
  b <- geobr::read_biomes(year = 2019, showProgress = FALSE)
  cer <- sf::st_make_valid(sf::st_transform(b[b$name_biome == "Cerrado", ],
                                            4326))
  cer <- sf::st_as_sf(sf::st_union(cer))
  dir.create(dirname(cache), showWarnings = FALSE, recursive = TRUE)
  sf::st_write(cer, cache, quiet = TRUE)
  cer
}

# TRUE for each (lon, lat) inside the IBGE Cerrado polygon.
in_cerrado <- function(lon, lat) {
  ok <- is.finite(lon) & is.finite(lat)
  out <- rep(FALSE, length(lon))
  if (!any(ok)) return(out)
  pts <- sf::st_as_sf(data.frame(lon = lon[ok], lat = lat[ok]),
                      coords = c("lon", "lat"), crs = 4326)
  s2 <- sf::sf_use_s2(FALSE); on.exit(sf::sf_use_s2(s2), add = TRUE)
  out[ok] <- lengths(sf::st_intersects(pts, cerrado_polygon())) > 0
  out
}

# ---------------------------------------------------------------------------
# One definition of "topsoil SOC" for every topsoil sample.
#
# The rule is the one data-raw/case_cerrado_prepare.R applies to the
# benchmark sample: per profile, the shallowest horizon that starts at the
# surface (upper depth 0) and ends between 5 and 30 cm, with positive SOC,
# from a profile whose stated positional uncertainty is at most 2 km. The
# causal extract used to accept any horizon with upper depth below 30 cm and
# no positional filter, so its target and its population differed from the
# benchmark's.
# ---------------------------------------------------------------------------

# Upper bound, in metres, of WoSIS's free-text positional_uncertainty
# ("Circa 100 m", "1 to 10 km", "Unknown" -> NA). Same parser as
# data-raw/case_cerrado_prepare.R.
pos_unc_upper_m <- function(s) {
  s <- as.character(s)
  out <- rep(NA_real_, length(s))
  has_km <- grepl("km", s, ignore.case = TRUE)
  nums <- regmatches(s, gregexpr("[0-9]+\\.?[0-9]*", s))
  for (i in seq_along(s)) {
    n <- as.numeric(nums[[i]])
    if (length(n) == 0L || anyNA(n)) next
    u <- max(n)
    if (has_km[i]) u <- u * 1000
    out[i] <- u
  }
  out
}

# `g` is a WoSIS wosis_latest_orgc layer read with sf. Returns one row per
# profile inside the IBGE Cerrado polygon: profile_id, dataset_id, year,
# lon, lat, the horizon limits, and soc (g/kg).
cerrado_topsoil <- function(g, max_pos_unc_m = 2000) {
  nm <- names(g)
  vc <- if ("value_avg" %in% nm) "value_avg" else grep("value", nm,
                                                       value = TRUE, fixed = TRUE)[1]
  co <- sf::st_coordinates(sf::st_centroid(sf::st_geometry(g)))
  num <- function(x) suppressWarnings(as.numeric(as.character(x)))
  d <- data.frame(profile_id = as.character(g$profile_id),
                  dataset_id = as.character(g$dataset_id),
                  year  = suppressWarnings(as.integer(substr(as.character(g$date), 1, 4))),
                  pos_unc_m = pos_unc_upper_m(g$positional_uncertainty),
                  lon = co[, 1], lat = co[, 2],
                  upper = num(g$upper_depth), lower = num(g$lower_depth),
                  soc = num(g[[vc]]), stringsAsFactors = FALSE)
  ok <- with(d, is.finite(upper) & is.finite(lower) & is.finite(soc) &
               upper == 0 & lower >= 5 & lower <= 30 & soc > 0 & soc < 500 &
               is.finite(pos_unc_m) & pos_unc_m <= max_pos_unc_m &
               is.finite(lon) & is.finite(lat))
  d <- d[ok, ]
  d <- d[order(d$profile_id, d$lower), ]
  d <- d[!duplicated(d$profile_id), ]
  d[in_cerrado(d$lon, d$lat), ]
}
