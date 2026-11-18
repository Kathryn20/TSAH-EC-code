# Aim 1 RCC authority bridge. Uses the saved R4000 amendment; never edits it.
# Input: completed passing validation review + runtime source paths.
# Output: private Aim 1 scope, frozen handoff and inherited scientific functions.

.aim1_rcc_engine_file <- local({
  path <- NULL
  for (frame in rev(sys.frames())) for (name in c("ofile", "file")) {
    candidate <- frame[[name]]
    if (is.character(candidate) && length(candidate) == 1L && !is.na(candidate) &&
        basename(candidate) == "aim1_rcc_engine.R" && file.exists(candidate)) {
      path <- normalizePath(candidate, mustWork = TRUE)
    }
  }
  if (is.null(path)) stop("Source the saved aim1_rcc_engine.R file.", call. = FALSE)
  path
})

.aim1_rcc_file_state <- function(paths) {
  paths <- normalizePath(paths, mustWork = TRUE)
  info <- file.info(paths)
  if (anyNA(info[c("size", "mtime", "ctime")]) || any(info$isdir)) {
    stop("Missing or non-file Aim 1 authority input.", call. = FALSE)
  }
  data.frame(path = paths, size = info$size, mtime = as.numeric(info$mtime),
    ctime = as.numeric(info$ctime), stringsAsFactors = FALSE)
}

# Hash once per process; later metadata drift stops rather than accepting a new hash.
.aim1_rcc_fingerprint_cache <- function(original) {
  cache <- new.env(parent = emptyenv())
  function(paths) {
    if (!is.character(paths) || anyNA(paths) || anyDuplicated(paths)) {
      stop("Supply unique source or registry paths.", call. = FALSE)
    }
    if (!length(paths)) return(original(paths))
    state <- .aim1_rcc_file_state(paths)
    rows <- lapply(seq_len(nrow(state)), function(i) {
      key <- state$path[[i]]
      before <- state[i, , drop = FALSE]; rownames(before) <- NULL
      if (exists(key, cache, inherits = FALSE)) {
        saved <- get(key, cache, inherits = FALSE)
        if (!identical(before, saved$state)) stop("Aim 1 source/registry drift: ", key, call. = FALSE)
        return(saved$fingerprint)
      }
      fingerprint <- original(key)
      after <- .aim1_rcc_file_state(key)
      if (!identical(before, after)) stop("Input changed while being hashed: ", key, call. = FALSE)
      assign(key, list(state = before, fingerprint = fingerprint), cache)
      fingerprint
    })
    result <- do.call(rbind, rows); rownames(result) <- NULL
    result
  }
}

.aim1_rcc_completion_check <- function(workflow) {
  paths <- file.path(workflow, c("classification.json", "validation_status.json"))
  if (!all(file.exists(paths))) {
    stop("Aim 1 waits for completed passing independent validation; completion artifacts are missing.", call. = FALSE)
  }
  required <- c("classification", "mode", "test_only", "execution_complete",
    "requested_trials", "completed_trials", "formal_trial_executions")
  for (path in paths) {
    status <- jsonlite::read_json(path, simplifyVector = TRUE)
    if (!is.list(status) || !all(required %in% names(status)) ||
        !identical(status$classification, "passing") ||
        !identical(status$mode, "formal_validation") ||
        !identical(status$test_only, FALSE) || !identical(status$execution_complete, TRUE) ||
        anyNA(unlist(status[c("requested_trials", "completed_trials", "formal_trial_executions")])) ||
        !all(unlist(status[c("requested_trials", "completed_trials", "formal_trial_executions")]) == 8000L)) {
      stop("Aim 1 requires completed passing R4000/scenario formal validation.", call. = FALSE)
    }
  }
  invisible(TRUE)
}

# The accepted registry normalizes every historical source to this basename.
# Retain its older/failed-prepare reservations as well as current validation.
.aim1_rcc_registry_files <- function(review) {
  directory <- file.path(review, "rng_registry")
  if (!dir.exists(directory)) stop("Missing original validation RNG registry.", call. = FALSE)
  paths <- sort(unique(normalizePath(list.files(directory,
    pattern = "^rng_schedule[.]csv$", recursive = TRUE, full.names = TRUE), mustWork = TRUE)))
  if (!length(paths)) stop("The original validation RNG registry is empty.", call. = FALSE)
  paths
}

.aim1_rcc_cached_handoff <- function(handoff, authority_paths) {
  snapshot <- .aim1_rcc_file_state(sort(unique(authority_paths)))
  function(validation_dir) {
    workflow <- normalizePath(path.expand(validation_dir), mustWork = TRUE)
    if (!identical(workflow, handoff$receipt$workflow_dir)) {
      stop("Aim 1 handoff belongs to another validation workflow.", call. = FALSE)
    }
    if (!identical(snapshot, .aim1_rcc_file_state(snapshot$path))) {
      stop("Verified validation authority changed during this process.", call. = FALSE)
    }
    handoff
  }
}

# Internal composition is separately unit-testable. Public loading below always
# obtains handoff through the unchanged original evidence/checkpoint authority.
.aim1_rcc_compose_engine <- function(ns, authority, handoff, source_files, authority_paths,
    prior_files = character()) {
  scope <- new.env(parent = authority)
  scope$.aim1_rcc_handoff <- handoff
  scope$.aim1_rcc_prior_files <- normalizePath(prior_files, mustWork = TRUE)
  scope$.rcc_original_sources <- get(".aim1_sources", authority, inherits = TRUE)
  scope$.rcc_extra_sources <- normalizePath(source_files, mustWork = TRUE)
  reader <- .aim1_rcc_cached_handoff(handoff, c(authority_paths, prior_files))
  scope$.aim1_read_validated_handoff <- reader
  scope$.aim1_fingerprints <- .aim1_rcc_fingerprint_cache(ns$.aim1_fingerprints)
  bind <- function(name, fun) { environment(fun) <- scope; assign(name, fun, scope) }
  bind(".aim1_sources", function() sort(unique(c(.rcc_original_sources(), .rcc_extra_sources))))
  for (name in c("prepare_aim1_plan", "validate_aim1_plan", "run_aim1_replicate")) {
    bind(name, get(name, authority, inherits = TRUE))
  }
  scope$.aim1_rcc_recheck <- function() reader(handoff$receipt$workflow_dir)
  lockEnvironment(scope, bindings = TRUE)
  scope
}

.aim1_rcc_load_engine <- function(config, source_files) {
  if (!is.list(config) || !all(c("validation_review_dir", "validation_dir", "expected") %in% names(config))) {
    stop("Supply the unified Aim 1 RCC configuration.", call. = FALSE)
  }
  expected <- list(n_S = 70L, x = 42L, n_H = 300L, M = 155L, B = 1000L, B_boot = 1000L)
  if (!identical(config$expected, expected)) stop("This Aim 1 plan expects 70/42/300/155 and B=B_boot=1000.", call. = FALSE)
  if (!is.character(source_files) || !length(source_files) || anyNA(source_files) ||
      anyDuplicated(source_files) || any(!file.exists(source_files)) ||
      !.aim1_rcc_engine_file %in% normalizePath(source_files, mustWork = TRUE)) {
    stop("Freeze all Aim 1 runtime sources, including the authority bridge.", call. = FALSE)
  }
  review <- normalizePath(path.expand(config$validation_review_dir), mustWork = TRUE)
  workflow <- normalizePath(path.expand(config$validation_dir), mustWork = TRUE)
  if (!identical(workflow, file.path(review, "workflow"))) {
    stop("Use the original validation review/workflow paths.", call. = FALSE)
  }
  # This inexpensive check runs before amendment loading or stream allocation.
  .aim1_rcc_completion_check(workflow)
  prior_files <- .aim1_rcc_registry_files(review)
  if (!requireNamespace("tsahec", quietly = TRUE)) stop("Install the accepted b5ae76e package.", call. = FALSE)
  ns <- asNamespace("tsahec")
  if (!identical(ns$.tsahec_package_provenance()$source_commit,
                 "b5ae76e1d867c6e83cc9a2c3cf78a7e43d68ff51")) {
    stop("Aim 1 RCC requires the frozen b5ae76e installation.", call. = FALSE)
  }
  installed <- ns$tsah_source_files("package")
  module <- file.path(review, "budget_amendment.R")
  amendment_file <- file.path(review, "budget_amendment.rds")
  if (!all(file.exists(c(module, amendment_file))) ||
      !identical(unname(tools::md5sum(module)), "e4f6d3962fb816c33b29306f2152f808")) {
    stop("Use the unchanged, authoritative R4000 budget amendment.", call. = FALSE)
  }
  module_scope <- new.env(parent = baseenv())
  sys.source(module, envir = module_scope)
  authority <- module_scope$load_validation_budget_engine(amendment_file)
  # Full recomputation of MC bounds and every production checkpoint happens here.
  # It is performed once for each worker/resume process, never merely asserted.
  handoff <- authority$.aim1_read_validated_handoff(workflow)
  receipt <- handoff$receipt
  ref <- ns$design_reference_parameters()
  if (!identical(ref$n_S, expected$n_S) || !identical(ref$n_H, expected$n_H) ||
      !identical(receipt$x, expected$x) || !identical(receipt$M, expected$M) ||
      !identical(receipt$B, expected$B) || !identical(receipt$B_boot, expected$B_boot) ||
      !identical(receipt$classification, "passing") || !identical(receipt$test_only, FALSE) ||
      !identical(receipt$mode, "formal_validation") || receipt$requested_trials != 8000L ||
      receipt$completed_trials != 8000L || receipt$formal_trial_executions != 8000L) {
    stop("The validated rule does not supply this prespecified Aim 1 profile.", call. = FALSE)
  }
  amendment <- readRDS(amendment_file)
  authority_paths <- c(receipt$artifacts$path, installed, module, amendment_file, prior_files,
    amendment$calibration_evidence_path, amendment$frozen_bundle_path,
    amendment$original_plan_path,
    list.files(file.path(workflow, "trials", "trials"), pattern = "[.]rds$", full.names = TRUE))
  .aim1_rcc_compose_engine(ns, authority, handoff, source_files, authority_paths, prior_files)
}
