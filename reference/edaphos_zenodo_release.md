# Build a Zenodo-ready release bundle for the edaphos package

Assembles, in one directory, what a Zenodo deposit of a package release
needs: every `.rds` / `.jsonl` artefact shipped in the package's
`extdata` directory (under `bundles/`), copies of `CITATION.cff`,
`NEWS.md` and `README.md` when they can be found, optionally the package
tarball, a DataCite-style `metadata.json` to paste into the Zenodo form,
a `ZENODO-README.md` listing the contents, and `manifest.csv` with the
size and SHA-256 checksum of every other file in the bundle. Nothing is
uploaded: the deposit itself is made by hand at
<https://zenodo.org/deposit/new>, and no Zenodo token is stored.

## Usage

``` r
edaphos_zenodo_release(
  output_dir,
  include_tarball = TRUE,
  title = NULL,
  description = NULL,
  authors = NULL,
  keywords = c("digital soil mapping", "causal inference", "foundation models",
    "quantum machine learning", "Cerrado", "pedometrics"),
  zip = TRUE,
  overwrite = FALSE
)
```

## Arguments

- output_dir:

  Directory to create. If it already exists and is not empty, the call
  stops unless `overwrite = TRUE` and the directory holds a previous
  release bundle (it contains `manifest.csv` or `ZENODO-README.md`), in
  which case it is deleted and rebuilt.

- include_tarball:

  Logical. If `TRUE` (default), also run
  [`devtools::build()`](https://devtools.r-lib.org/reference/build.html)
  and drop the resulting `.tar.gz` into the bundle. Requires the
  `devtools` package.

- title:

  Deposit title; defaults to a sensible package-level string with the
  current version.

- description:

  Free-text description (HTML allowed). Defaults to the package
  DESCRIPTION's Description field.

- authors:

  Data frame with `family_name`, `given_name`, optional `orcid`,
  optional `affiliation`. Defaults to a single- author entry for the
  package maintainer.

- keywords:

  Character vector of Zenodo keywords.

- zip:

  Logical; also produce a zip archive. Default `TRUE`.

- overwrite:

  Logical; allow replacing a previous release bundle in `output_dir`.
  Default `FALSE`.

## Value

Invisibly, the path of the created directory.

## Examples

``` r
# Everything here stays inside tempdir(); suppressMessages() only hides
# the two [zenodo] progress lines the function prints.
out <- file.path(tempdir(), "edaphos-zenodo-demo")
unlink(out, recursive = TRUE)

# include_tarball = FALSE skips devtools::build(), which compiles the
# package found in getwd() rather than anything in `output_dir`; zip =
# FALSE skips utils::zip(), which needs a zip binary on the PATH.
suppressMessages(
  edaphos_zenodo_release(out, include_tarball = FALSE, zip = FALSE))

# A directory that holds anything else is never deleted: building into
# one stops, with or without `overwrite`.
other <- file.path(tempdir(), "edaphos-zenodo-other")
dir.create(other, showWarnings = FALSE)
writeLines("not a release artefact", file.path(other, "keep_me.txt"))
try(edaphos_zenodo_release(other, include_tarball = FALSE, zip = FALSE,
                           overwrite = TRUE))
#> Error : `output_dir` (/tmp/Rtmpof6K0O/edaphos-zenodo-other) exists and is not empty. It does not hold a previous release bundle, so it is never deleted; choose a new or empty directory.
file.exists(file.path(other, "keep_me.txt"))   # TRUE
#> [1] TRUE

# Rebuilding over a previous bundle needs `overwrite = TRUE`.
suppressMessages(
  edaphos_zenodo_release(out, include_tarball = FALSE, zip = FALSE,
                         overwrite = TRUE))

# Every shipped inst/extdata artefact is copied under bundles/.
shipped <- list.files(system.file("extdata", package = "edaphos"),
                      pattern = "[.](rds|jsonl)$")
c(shipped = length(shipped),
  copied  = length(list.files(file.path(out, "bundles"))))
#> shipped  copied 
#>      45      45 

# manifest.csv carries a size and a SHA-256 for every other file in the
# bundle; a file cannot carry its own checksum, so it is the one file
# not listed.
man <- read.csv(file.path(out, "manifest.csv"))
c(rows = nrow(man), files = length(list.files(out, recursive = TRUE)))
#>  rows files 
#>    49    50 
setdiff(list.files(out, recursive = TRUE), man$path)
#> [1] "manifest.csv"

# The checksums are real, though: recompute one and compare.
if (requireNamespace("digest", quietly = TRUE)) {
  i <- match("bundles/pillar10_gat_tuning.rds", man$path)
  print(identical(man$sha256[i],
                  digest::digest(file = file.path(out, man$path[i]),
                                 algo = "sha256")))
} else {
  print(all(is.na(man$sha256)))   # without digest the column is NA
}
#> [1] TRUE

# metadata.json is the DataCite block to paste into the Zenodo form.
# Its `version` is packageVersion("edaphos") -- the INSTALLED package --
# while a tarball built with include_tarball = TRUE comes from the
# DESCRIPTION in getwd().  Install the checkout before you release from
# it, or the deposit metadata can name a different version than the
# tarball beside it.
meta <- jsonlite::read_json(file.path(out, "metadata.json"))
unlist(meta$metadata[c("upload_type", "access_right", "license")])
#>  upload_type access_right      license 
#>   "software"       "open"        "mit" 
identical(meta$metadata$version, as.character(packageVersion("edaphos")))
#> [1] TRUE

# CITATION.cff, NEWS.md and README.md are snapshotted only if they can
# be found -- first in getwd(), then in the installed package -- so a
# bundle built outside a source checkout can be missing them.  Check
# before uploading.
intersect(c("CITATION.cff", "NEWS.md", "README.md"), list.files(out))
#> [1] "NEWS.md"   "README.md"
if (FALSE) { # interactive() && requireNamespace("devtools", quietly = TRUE) && file.exists("DESCRIPTION")
# The full deposit: tarball + zip archive.  devtools::build() runs on
# the package in the CURRENT working directory, so call this from a
# source checkout.  Upload is manual at https://zenodo.org/deposit/new
# -- the package never stores a Zenodo token.
edaphos_zenodo_release(file.path(tempdir(), "edaphos-zenodo"),
                       include_tarball = TRUE, zip = TRUE,
                       overwrite = TRUE)
}
```
