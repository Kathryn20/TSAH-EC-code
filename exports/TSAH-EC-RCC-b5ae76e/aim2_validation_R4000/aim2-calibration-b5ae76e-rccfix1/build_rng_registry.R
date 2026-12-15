# Copy RNG schedules and export resource-probe states into a NEW registry.
# Usage: Rscript --vanilla build_rng_registry.R NEW_DIRECTORY SOURCE_ROOT ...
# No simulation or random-stream allocation occurs here.

build_server_rng_registry <- function(destination, roots) {
  if (!length(roots) || file.exists(destination)) stop("Supply source roots and a NEW registry directory.")
  roots <- unique(normalizePath(roots, mustWork = TRUE))
  files <- sort(unique(unlist(lapply(roots, function(root) {
    list.files(root, pattern = "^(rng_schedule\\.csv|rng_streams\\.csv|rng_streams\\.json|probe_context\\.rds|reserved_rng_states\\.rds)$",
               recursive = TRUE, full.names = TRUE)
  }), use.names = FALSE)))
  if (!length(files)) stop("No recorded RNG sources found.")
  files <- files[vapply(files, function(path) {
    if (!endsWith(path, ".csv")) return(TRUE)
    schedule <- utils::read.csv(path, stringsAsFactors = FALSE, nrows = 1L)
    if (!"rng_state" %in% names(schedule)) stop("Malformed RNG source: ", path)
    nrow(schedule) > 0L
  }, logical(1))]
  if (!length(files)) stop("No prior RNG states found.")
  hashes <- tools::md5sum(files)
  if (anyNA(hashes)) stop("Cannot fingerprint RNG sources.")
  if (!dir.create(destination, recursive = TRUE)) stop("Cannot create registry directory.")
  rows <- vector("list", length(files))
  for (i in seq_along(files)) {
    path <- files[[i]]
    if (endsWith(path, ".csv")) {
      schedule <- utils::read.csv(path, stringsAsFactors = FALSE)
    } else if (endsWith(path, ".json")) {
      object <- jsonlite::read_json(path, simplifyVector = TRUE)
      if (!is.list(object) || !length(object) || is.null(names(object)) ||
          anyDuplicated(names(object)) || !all(vapply(object, function(state) {
            is.numeric(state) && length(state) == 7L && all(is.finite(state)) &&
              all(state == floor(state))
          }, logical(1)))) stop("Unrecognized component-state JSON: ", path)
      schedule <- data.frame(component = names(object),
        rng_state = vapply(object, paste, character(1), collapse = ":"), row.names = NULL)
    } else {
      object <- readRDS(path)
      if (is.data.frame(object)) schedule <- object else if (is.list(object) &&
          is.data.frame(object$rng_schedule)) schedule <- object$rng_schedule else if (
          is.list(object) && is.data.frame(object$schedule)) schedule <- object$schedule else if (
          is.character(object)) schedule <- data.frame(rng_state = object) else {
        stop("Unrecognized RNG source format: ", path)
      }
    }
    if (!"rng_state" %in% names(schedule) || !is.character(schedule$rng_state) ||
        anyNA(schedule$rng_state) || any(!nzchar(schedule$rng_state))) {
      stop("Malformed RNG source: ", path)
    }
    folder <- file.path(destination, sprintf("source_%04d", i))
    dir.create(folder)
    target <- file.path(folder, "rng_schedule.csv")
    if (endsWith(path, ".csv")) {
      if (!file.copy(path, target)) stop("Cannot copy source schedule.")
    } else utils::write.csv(schedule, target, row.names = FALSE)
    rows[[i]] <- data.frame(source_path = path, source_md5 = unname(hashes[[i]]),
      registry_path = file.path(sprintf("source_%04d", i), "rng_schedule.csv"),
      registry_md5 = unname(tools::md5sum(target)),
      recorded_states = nrow(schedule))
  }
  if (!identical(hashes, tools::md5sum(files))) stop("A source changed while copying.")
  utils::write.csv(do.call(rbind, rows), file.path(destination, "registry_sources.csv"), row.names = FALSE)
  saveRDS(list(source_roots = roots, sources = do.call(rbind, rows),
    purpose = "historical_rng_registry", trials_executed = 0L),
    file.path(destination, "registry_provenance.rds"), version = 3L)
  cat("Recorded", length(files), "RNG sources in", normalizePath(destination), "\n")
  invisible(do.call(rbind, rows))
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE)
  if (length(args) < 2L) stop("Supply NEW_DIRECTORY followed by SOURCE_ROOT paths.")
  build_server_rng_registry(args[[1L]], args[-1L])
}
