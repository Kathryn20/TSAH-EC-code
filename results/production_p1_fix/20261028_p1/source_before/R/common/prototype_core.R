# Fixed-input debugging infrastructure. No calibration or replicate loop.
if (dir.exists(".prototype-lib")) {
  .libPaths(unique(c(normalizePath(".prototype-lib"), .libPaths())))
}

prototype_config <- function(scenario = "H1", n_S = 49L, x = 30L,
                             M = 52L, n_H = 230L, lambda = .50,
                             kappa = .50, rho_min = .10, xi = .50,
                             B = 50L, B_boot = 100L, seed = 20261026L) {
  config <- list(
    scenario = scenario, n_S = n_S, x = x, M = M, n_H = n_H,
    lambda = lambda, kappa = kappa, rho_min = rho_min, xi = xi,
    n_cc_cap = M, B = B, B_boot = B_boot, seed = seed,
    alpha_star = .05, r_L = 20L, r_U = 33L, p0 = .45, p1 = .60,
    covariates = paste0("X", 1:6),
    beta_X = c(.02, .12, -.15, -.02, .28, -.08),
    quantile_type = 7L,
    glm_control = list(epsilon = 1e-8, maxit = 100L),
    firth_control = list(epsilon = 1e-8, maxit = 200L),
    run_type = "fixed_input_debug", target_status = "not_calibrated",
    manuscript_project = "6a31e0df97c5bf29b22afaf8",
    manuscript_commit = "254281e680fd6ee9fa08ff159a92abbe6124d289",
    input_interpretation = paste(
      "Stage 1 baselines are unconditional; x is supplied separately.",
      "This is not conditional q_j estimation or complete-design calibration."
    ),
    budget_interpretation = "Debug controls only; production budgets require a pilot."
  )
  validate_prototype_config(config)
  config
}

prototype_count <- function(x, name, lower = 0L) {
  if (!is.numeric(x) || length(x) != 1L || !is.finite(x) ||
      x != floor(x) || x < lower || x > .Machine$integer.max) {
    stop(name, " must be a finite integer >= ", lower, call. = FALSE)
  }
  invisible(TRUE)
}

validate_prototype_config <- function(config) {
  required <- c("scenario", "n_S", "x", "M", "n_H", "lambda", "kappa",
                "rho_min", "xi", "n_cc_cap", "B", "B_boot", "seed",
                "alpha_star", "covariates", "beta_X", "quantile_type",
                "glm_control", "firth_control", "p0", "p1", "r_L", "r_U")
  if (!is.list(config) || !all(required %in% names(config))) {
    stop("Incomplete prototype configuration.", call. = FALSE)
  }
  for (name in c("n_S", "M", "B", "seed")) {
    prototype_count(config[[name]], name, 1L)
  }
  prototype_count(config$B_boot, "B_boot", 2L)
  prototype_count(config$n_H, "n_H")
  prototype_count(config$x, "x")
  if (config$n_S < 2L || config$x > config$n_S) {
    stop("Require n_S >= 2 and x <= n_S.", call. = FALSE)
  }
  prototype_count(config$r_L, "r_L")
  prototype_count(config$r_U, "r_U", 1L)
  if (config$r_L >= config$r_U || config$r_U > config$n_S) {
    stop("Require 0 <= r_L < r_U <= n_S.", call. = FALSE)
  }
  if (!is.character(config$scenario) || length(config$scenario) != 1L ||
      !config$scenario %in% c("H0", "H1")) {
    stop("scenario must be H0 or H1.", call. = FALSE)
  }
  for (name in c("lambda", "kappa", "rho_min", "xi", "alpha_star", "p0", "p1")) {
    z <- config[[name]]
    if (!is.numeric(z) || length(z) != 1L || !is.finite(z) || z < 0 || z > 1) {
      stop(name, " must be a finite scalar probability.", call. = FALSE)
    }
  }
  if (config$p0 <= 0 || config$p0 >= 1 || config$p1 <= 0 || config$p1 >= 1) {
    stop("Generating risks must lie strictly between zero and one.", call. = FALSE)
  }
  if (config$kappa <= 0 || config$kappa >= 1 || config$rho_min <= 0 ||
      config$alpha_star <= 0 || config$alpha_star >= .5) {
    stop("Invalid checkpoint, minimum CC fraction, or nominal level.", call. = FALSE)
  }
  if (!identical(config$covariates, paste0("X", 1:6)) ||
      !is.numeric(config$beta_X) || length(config$beta_X) != 6L ||
      any(!is.finite(config$beta_X))) {
    stop("This prototype retains all six manuscript covariates.", call. = FALSE)
  }
  prototype_count(config$n_cc_cap, "n_cc_cap", 1L)
  prototype_count(config$quantile_type, "quantile_type", 1L)
  if (config$n_cc_cap != config$M || config$quantile_type != 7L) {
    stop("This prototype uses cap=M and quantile type 7.", call. = FALSE)
  }
  for (name in c("glm_control", "firth_control")) {
    z <- config[[name]]
    if (!is.list(z) || !setequal(names(z), c("epsilon", "maxit")) ||
        anyDuplicated(names(z)) ||
        !is.numeric(z$epsilon) || length(z$epsilon) != 1L ||
        !is.finite(z$epsilon) || z$epsilon <= 0) {
      stop("Invalid fixed fitting controls: ", name, call. = FALSE)
    }
    prototype_count(z$maxit, paste0(name, "$maxit"), 1L)
  }
  invisible(TRUE)
}

validate_prototype_baselines <- function(data, config, allow_duplicates = FALSE) {
  wanted <- c("id", config$covariates)
  if (!is.data.frame(data) || !all(wanted %in% names(data))) {
    stop("Baseline data must contain id and all six covariates.", call. = FALSE)
  }
  if (!is.character(data$id) || anyNA(data$id) || any(!nzchar(data$id)) ||
      (!allow_duplicates && anyDuplicated(data$id))) {
    stop("Invalid or duplicate patient IDs.", call. = FALSE)
  }
  if (!all(vapply(data[config$covariates], is.numeric, logical(1))) ||
      any(!is.finite(as.matrix(data[config$covariates])))) {
    stop("Covariates must be finite numeric values.", call. = FALSE)
  }
  if (any(!as.matrix(data[c("X1", "X2", "X3")]) %in% c(0, 1))) {
    stop("X1, X2 and X3 must be binary.", call. = FALSE)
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
