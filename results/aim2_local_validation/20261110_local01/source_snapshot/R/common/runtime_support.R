# Shared validation, dependency, RNG, audit and error support.
if (dir.exists(".prototype-lib")) {
  .libPaths(unique(c(normalizePath(".prototype-lib"), .libPaths())))
}

prototype_count <- function(x, name, lower = 0L) {
  if (!is.numeric(x) || length(x) != 1L || !is.finite(x) ||
      x != floor(x) || x < lower || x > .Machine$integer.max) {
    stop(name, " must be a finite integer >= ", lower, call. = FALSE)
  }
  invisible(TRUE)
}

require_prototype_dependencies <- function() {
  packages <- c("brglm2", "detectseparation", "jsonlite")
  missing <- packages[!vapply(packages, requireNamespace, logical(1), quietly = TRUE)]
  if (length(missing)) {
    stop("Missing R dependencies: ", paste(missing, collapse = ", "),
         ". Run scripts/install_prototype_dependencies.R first.", call. = FALSE)
  }
  invisible(TRUE)
}

make_prototype_streams <- function(seed) {
  prototype_count(seed, "seed", 1L)
  prototype_check_rng_caller()
  old_kind <- RNGkind()
  had_seed <- exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)
  if (had_seed) old_seed <- get(".Random.seed", envir = .GlobalEnv)
  on.exit({
    do.call(RNGkind, as.list(old_kind))
    if (had_seed) assign(".Random.seed", old_seed, envir = .GlobalEnv)
    else if (exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)) {
      rm(".Random.seed", envir = .GlobalEnv)
    }
  }, add = TRUE)
  RNGkind("L'Ecuyer-CMRG", "Inversion", "Rejection")
  set.seed(seed)
  names <- c("stage1_baselines", "historical_baselines", "trial_baselines",
             "planning_prediction", "allocation_initial", "allocation_remaining",
             "trial_outcomes", "historical_outcomes", "bootstrap_hybrid", "bootstrap_cc")
  state <- get(".Random.seed", envir = .GlobalEnv)
  out <- vector("list", length(names))
  for (i in seq_along(names)) {
    out[[i]] <- state
    state <- parallel::nextRNGStream(state)
  }
  setNames(out, names)
}

with_prototype_rng <- function(stream, expr) {
  prototype_check_rng_caller()
  if (!is.numeric(stream) || length(stream) != 7L || any(!is.finite(stream)) ||
      any(stream != floor(stream)) || any(abs(stream) > .Machine$integer.max) ||
      stream[1L] != 10407L || all(stream[2:4] == 0) || all(stream[5:7] == 0)) {
    stop("Supply a complete L'Ecuyer-CMRG stream state.", call. = FALSE)
  }
  old_kind <- RNGkind()
  had_seed <- exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)
  if (had_seed) old_seed <- get(".Random.seed", envir = .GlobalEnv)
  on.exit({
    do.call(RNGkind, as.list(old_kind))
    if (had_seed) assign(".Random.seed", old_seed, envir = .GlobalEnv)
    else if (exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)) {
      rm(".Random.seed", envir = .GlobalEnv)
    }
  }, add = TRUE)
  RNGkind("L'Ecuyer-CMRG", "Inversion", "Rejection")
  assign(".Random.seed", as.integer(stream), envir = .GlobalEnv)
  eval(substitute(expr), envir = parent.frame())
}

prototype_check_rng_caller <- function() {
  kind <- RNGkind()
  # Box-Muller has a hidden cached normal variate not present in .Random.seed.
  # Reject before mutation rather than falsely claiming exact RNG restoration.
  if (kind[2L] == "Box-Muller" || any(kind == "user-supplied")) {
    stop("Prototype RNG isolation does not support Box-Muller or user-supplied RNGs; use Inversion.",
         call. = FALSE)
  }
  invisible(TRUE)
}

new_prototype_audit <- function(config) {
  out <- new.env(parent = emptyenv())
  out$config <- config
  out$events <- list()
  out
}

audit_event <- function(audit, stage, event, details = list()) {
  if (is.null(audit)) return(invisible(NULL))
  if (!is.environment(audit) || !is.list(details)) {
    stop("Invalid audit logger or event details.", call. = FALSE)
  }
  n <- length(audit$events) + 1L
  audit$events[[n]] <- list(event_id = n, stage = stage, event = event, details = details)
  invisible(NULL)
}

stop_prototype_numerical <- function(stage, reason) {
  stop(structure(list(message = paste0(stage, ": ", reason), call = NULL,
                      stage = stage, reason = reason),
                 class = c("tsah_numerical_failure", "error", "condition")))
}

prototype_fault <- function(faults, key) {
  if (is.null(faults)) return(FALSE)
  if (!is.list(faults)) stop("Fault controls must be a list.", call. = FALSE)
  x <- faults[[key]]
  if (is.null(x)) return(FALSE)
  if (!is.logical(x) || length(x) != 1L || is.na(x)) {
    stop("A fault flag must be one nonmissing logical value: ", key, call. = FALSE)
  }
  isTRUE(x)
}
