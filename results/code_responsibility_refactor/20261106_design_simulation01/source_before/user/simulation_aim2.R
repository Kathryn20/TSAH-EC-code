# Aim 2 user entry: configure -> prepare -> run.
# Source this file from a maintained source tree. Sourcing only defines functions;
# it does not load tsahec, create a plan, allocate random streams, or run trials.
# The existing installed-package runner owns all planning and qualification rules.

.aim2_user <- local({
  entry <- NULL
  for (frame in rev(sys.frames())) {
    for (name in c("ofile", "file")) {
      candidate <- frame[[name]]
      if (is.character(candidate) && length(candidate) == 1L &&
          !is.na(candidate) && basename(candidate) == "simulation_aim2.R" &&
          file.exists(candidate)) {
        entry <- normalizePath(candidate, winslash = "/", mustWork = TRUE)
        break
      }
    }
    if (!is.null(entry)) break
  }
  if (is.null(entry)) {
    stop("Source user/simulation_aim2.R from its file in the maintained source tree.",
         call. = FALSE)
  }
  root <- dirname(dirname(entry))
  runner_file <- file.path(root, "scripts", "package", "run_simulation_aim2.R")
  if (!file.exists(runner_file)) {
    stop("The Aim 2 entry requires the maintained source tree; missing ", runner_file,
         call. = FALSE)
  }
  runner <- new.env(parent = globalenv())
  sys.source(runner_file, envir = runner)
  if (!all(vapply(c("prepare_aim2", "run_aim2"), exists, logical(1),
                  envir = runner, inherits = FALSE))) {
    stop("The existing Aim 2 runner does not provide prepare_aim2() and run_aim2().",
         call. = FALSE)
  }
  list(root = root, runner_file = runner_file, runner = runner)
})

# Purpose: collect user inputs without doing planning or allocating RNG streams.
# Input: Stage 1/reference parameters, search grid, numerical budgets, paths/seeds.
# Output: the unchanged nested configuration expected by prepare_aim2().
# Defaults describe a small test-only preview, not a formally calibrated design.
aim2_config <- function(
    output_dir, calibration_seed,
    n_S = 68L, r_L = 28L, r_U = 45L, p0 = .45, p1 = .60,
    M_range = 140:200, eta_grid = .93, theta_U_grid = .45,
    R_calibration = 5L, R_validation = 0L, B = 100L, B_boot = 100L,
    x_for_aim1 = 41L, rng_registry_dir = NULL, validation_seed = NULL) {
  list(
    stage1 = list(n_S = n_S, r_L = r_L, r_U = r_U),
    reference = list(p0 = p0, p1 = p1),
    search = list(M_range = M_range, eta_grid = eta_grid,
                  theta_U_grid = theta_U_grid),
    budget = list(R_calibration = R_calibration, R_validation = R_validation,
                  B = B, B_boot = B_boot),
    run = list(output_dir = output_dir, rng_registry_dir = rng_registry_dir,
               calibration_seed = calibration_seed, validation_seed = validation_seed),
    report = list(x_for_aim1 = x_for_aim1)
  )
}

.aim2_user_path <- function(path, label, must_work = FALSE) {
  if (!is.character(path) || length(path) != 1L || is.na(path) || !nzchar(path)) {
    stop("Supply one ", label, " path.", call. = FALSE)
  }
  path <- path.expand(path)
  if (!grepl("^(/|[A-Za-z]:[/\\\\])", path)) path <- file.path(getwd(), path)
  if (must_work) normalizePath(path, winslash = "/", mustWork = TRUE) else path
}

.aim2_user_in_root <- function(action) {
  previous <- getwd()
  on.exit(setwd(previous), add = TRUE)
  setwd(.aim2_user$root)
  action()
}

# Purpose: build/deduplicate/reference-screen candidate mappings and save a plan.
# Input: aim2_config() output; explicit mode; optional frozen formal preparation.
# Output: the plan directory returned by the existing runner (no patients/trials).
# Formal mode retains the existing frozen grid, budget, provenance and RNG checks.
prepare_aim2_user <- function(config, mode = c("local_preview", "formal"),
                              preparation_file = NULL) {
  mode <- match.arg(mode)
  if (!is.list(config) || !is.list(config$run)) {
    stop("Supply a configuration created with aim2_config().", call. = FALSE)
  }
  config$run$output_dir <- .aim2_user_path(config$run$output_dir, "output directory")
  if (!is.null(config$run$rng_registry_dir)) {
    config$run$rng_registry_dir <- .aim2_user_path(config$run$rng_registry_dir,
                                                "prior RNG registry", TRUE)
  }
  if (!is.null(preparation_file)) {
    preparation_file <- .aim2_user_path(preparation_file, "preparation file", TRUE)
  }
  .aim2_user_in_root(function() {
    .aim2_user$runner$prepare_aim2(config, preparation_file = preparation_file, mode = mode)
  })
}

# Purpose: execute/resume the already prepared Aim 2 task using the existing runner.
# Input: saved plan directory and explicit resume flag. Output: runner result/audit.
# Preview produces test-only summaries. A formal plan uses the original qualified
# calibration -> winner -> independent-validation path; this wrapper adds no bypass.
run_aim2_user <- function(plan_dir, resume = FALSE) {
  if (!is.logical(resume) || length(resume) != 1L || is.na(resume)) {
    stop("resume must be TRUE or FALSE.", call. = FALSE)
  }
  plan_dir <- .aim2_user_path(plan_dir, "plan directory", TRUE)
  .aim2_user_in_root(function() .aim2_user$runner$run_aim2(plan_dir, resume = resume))
}
