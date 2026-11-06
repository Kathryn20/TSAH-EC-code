# Path and provenance adapters for the installed namespace.
.tsahec_provenance_file <- function(name) {
  system.file("provenance", name, package = "tsahec", mustWork = TRUE)
}

tsah_source_files <- function(scope = c("simulation", "design", "calibration",
                                        "validation", "production", "aim1", "package", "all")) {
  build <- readRDS(.tsahec_provenance_file("build.rds"))
  scope <- match.arg(scope)
  files <- build$scopes[[scope]]
  if (!is.character(files) || !length(files) || anyNA(files) || anyDuplicated(files)) {
    stop("The installed build has no valid source inventory for scope: ", scope,
         call. = FALSE)
  }
  paths <- system.file("source", files, package = "tsahec", mustWork = TRUE)
  if (!identical(unname(tools::md5sum(paths)), unname(build$source_md5[files]))) {
    stop("Installed TSAH-EC source files differ from the build manifest.", call. = FALSE)
  }
  paths
}

# The installed Aim 1 engine fingerprints the sealed source copy, not a checkout.
.aim1_sources <- function() tsah_source_files("aim1")

.tsahec_package_provenance <- function() {
  build <- readRDS(.tsahec_provenance_file("build.rds"))
  list(package = "tsahec", version = as.character(utils::packageVersion("tsahec")),
       source_commit = build$source_commit,
       source_manifest_md5 = unname(tools::md5sum(.tsahec_provenance_file("sources.csv"))))
}

.production_prior_rng_paths <- function() {
  root <- getOption("tsahec.rng_registry_root")
  if (!is.character(root) || length(root) != 1L || is.na(root) ||
      !startsWith(root, "/") || !dir.exists(root)) {
    stop("Set tsahec.rng_registry_root to the absolute directory of prior RNG schedules.",
         call. = FALSE)
  }
  paths <- list.files(root, pattern = "^rng_schedule\\.csv$", recursive = TRUE,
                      full.names = TRUE)
  if (!length(paths)) stop("The configured RNG registry contains no schedules.", call. = FALSE)
  sort(unique(normalizePath(paths, winslash = "/", mustWork = TRUE)))
}

.tsahec_check_calibration_registry <- function(paths) {
  registered <- .production_prior_rng_paths()
  if (!is.character(paths) || anyNA(paths) || !all(file.exists(paths)) ||
      !all(registered %in% normalizePath(paths, winslash = "/", mustWork = TRUE))) {
    stop("The calibration RNG registry omits a registered earlier run.", call. = FALSE)
  }
  invisible(TRUE)
}
