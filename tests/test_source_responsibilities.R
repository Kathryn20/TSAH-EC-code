# Source-responsibility contracts only. No patient, trial, bootstrap or search run.
# Usage: Rscript --vanilla tests/test_source_responsibilities.R [NEW_AUDIT_DIR]

.source_responsibility_definitions <- function(root, paths) {
  out <- list()
  for (path in paths) {
    for (expr in parse(file.path(root, path), keep.source = FALSE)) {
      if (is.call(expr) && identical(expr[[1L]], as.name("<-")) &&
          is.symbol(expr[[2L]]) && is.call(expr[[3L]]) &&
          identical(expr[[3L]][[1L]], as.name("function"))) {
        name <- as.character(expr[[2L]])
        if (!is.null(out[[name]])) stop("Duplicate function definition: ", name)
        out[[name]] <- list(path = path, expression = expr[[3L]])
      }
    }
  }
  out
}

.source_responsibility_worker <- function(root, profile, output) {
  # Every loader is evaluated in a new R process. Random allocation/draws are
  # forbidden during import; source wrappers record all actually imported files.
  root <- normalizePath(root, winslash = "/", mustWork = TRUE)
  if (profile %in% c("user_aim1", "user_aim2", "user_calibration", "user_validation")) setwd(tempdir()) else setwd(root)
  previous <- getwd()
  existed <- exists(".Random.seed", .GlobalEnv, inherits = FALSE)
  seed <- if (existed) get(".Random.seed", .GlobalEnv, inherits = FALSE) else NULL
  kind <- RNGkind()
  namespaces <- loadedNamespaces()
  loaded <- character()
  forbid <- quote(stop("Source import attempted random generation/allocation.", call. = FALSE))
  for (name in c("rnorm", "runif", "rbinom", "rchisq", "rgamma", "rbeta",
                 "rpois", "rexp", "rt", "rlnorm", "rmultinom")) {
    suppressMessages(trace(name, tracer = forbid, print = FALSE,
                           where = asNamespace("stats")))
  }
  for (name in c("sample", "sample.int", "set.seed")) {
    suppressMessages(trace(name, tracer = forbid, print = FALSE, where = baseenv()))
  }
  guard_functions <- c("generate_prototype_data", ".prototype_draw_baselines",
    "generate_stage1_cohort", "generate_stage2_baselines", "draw_prototype_outcomes",
    "aim1_make_outcome_bank", "simulate_complete_trial", "simulate_production_trial",
    "run_aim1_replicate", "run_fixed_input_replicate", "bootstrap_prototype_ate",
    "prepare_calibration_candidates", "run_hybrid_calibration", "run_independent_validation")
  arm_guards <- function() {
    for (name in guard_functions) {
      if (exists(name, .GlobalEnv, inherits = FALSE)) {
        fn <- get(name, .GlobalEnv, inherits = FALSE)
        if (is.function(fn) && !inherits(fn, "functionWithTrace")) {
          suppressMessages(trace(name, tracer = quote(stop(
            "Source import invoked a data/trial/bootstrap/search function.", call. = FALSE)),
            print = FALSE, where = .GlobalEnv))
        }
      }
    }
  }
  remember <- function(file) {
    if (is.character(file) && length(file) == 1L) {
      file <- normalizePath(file, winslash = "/", mustWork = TRUE)
      prefix <- paste0(root, "/")
      loaded <<- c(loaded, if (startsWith(file, prefix)) substring(file, nchar(prefix) + 1L) else file)
    }
  }
  assign("source", function(file, ...) {
    remember(file)
    value <- base::source(file, ...)
    arm_guards()
    value
  }, envir = .GlobalEnv)
  assign("sys.source", function(file, envir = baseenv(), ...) {
    remember(file)
    value <- base::sys.source(file, envir = envir, ...)
    arm_guards()
    value
  }, envir = .GlobalEnv)
  entry <- switch(profile,
    design = "R/load_design.R", simulation = "R/load_trial_runtime.R",
    aim1 = "R/load_aim1.R", calibration = "R/load_calibration.R",
    validation = "R/load_validation.R", user_aim1 = "user/simulation_aim1.R",
    user_aim2 = "user/simulation_aim2.R",
    user_calibration = "user/aim2_calibration.R", user_validation = "user/aim2_validation.R",
    stop("Unknown worker profile."))
  error <- tryCatch({
    get("source", .GlobalEnv)(file.path(root, entry), local = FALSE)
    NULL
  }, error = identity)
  legacy_batch <- NULL
  legacy_path <- file.path(root,
    "results/small_trial_verification/20261028_run01/random_trials/batch_spec.rds")
  if (profile == "simulation" && is.null(error) && file.exists(legacy_path)) {
    legacy_md5 <- unname(tools::md5sum(legacy_path))
    old_batch <- readRDS(legacy_path)
    original_fingerprints <- old_batch$source_fingerprints
    rejection <- tryCatch({ .batch4_validate(old_batch); NULL }, error = identity)
    legacy_batch <- list(path = legacy_path, rejected = inherits(rejection, "error"),
      message = if (inherits(rejection, "error")) conditionMessage(rejection) else NULL,
      source_drift_rejection = inherits(rejection, "error") && grepl(
        "Batch source files changed|Supply existing unique source files", conditionMessage(rejection)),
      bytes_unchanged = identical(legacy_md5, unname(tools::md5sum(legacy_path))),
      fingerprints_unchanged = identical(original_fingerprints, readRDS(legacy_path)$source_fingerprints))
  }
  report <- list(profile = profile, success = is.null(error),
    message = if (is.null(error)) NULL else conditionMessage(error),
    loaded = unique(loaded), functions = ls(.GlobalEnv, all.names = TRUE), legacy_batch = legacy_batch,
    cwd_unchanged = identical(getwd(), previous),
    rng_unchanged = identical(existed, exists(".Random.seed", .GlobalEnv, inherits = FALSE)) &&
      identical(seed, if (exists(".Random.seed", .GlobalEnv, inherits = FALSE))
        get(".Random.seed", .GlobalEnv, inherits = FALSE) else NULL) && identical(kind, RNGkind()),
    tsahec_not_loaded = !"tsahec" %in% loadedNamespaces(),
    imported_namespaces = setdiff(loadedNamespaces(), namespaces))
  saveRDS(report, output, version = 3L)
  if (!report$success || !report$cwd_unchanged || !report$rng_unchanged) {
    if (!is.null(report$message)) message(report$message)
    quit(save = "no", status = 1L)
  }
}

run_source_responsibility_tests <- function(audit_dir = tempfile("source_responsibilities_")) {
  root <- normalizePath(getwd(), winslash = "/", mustWork = TRUE)
  stopifnot(!file.exists(audit_dir))
  if (!dir.create(audit_dir, recursive = TRUE)) stop("Cannot create a new source-check audit.")
  audit_dir <- normalizePath(audit_dir, winslash = "/", mustWork = TRUE)
  checks <- 0L
  check <- function(value, label) {
    checks <<- checks + 1L
    if (!isTRUE(value)) stop("Source responsibility check failed: ", label,
                             "\nEvidence: ", audit_dir, call. = FALSE)
  }
  # Current ownership/import contracts are independent of the 20261106 AST
  # snapshot. That one-time refactor evidence stays immutable in results/.
  new_paths <- paste0("R/", sort(list.files(file.path(root, "R"), "\\.R$",
                                          full.names = FALSE, recursive = TRUE)))
  after <- .source_responsibility_definitions(root, new_paths)
  check(length(after) > 0L && !anyDuplicated(names(after)), "current function definitions have unique names")
  locations <- do.call(rbind, lapply(sort(names(after)), function(name) {
    data.frame(function_name = name, source_path = after[[name]]$path)
  }))
  utils::write.csv(locations, file.path(audit_dir, "current_function_locations.csv"), row.names = FALSE)
  # Inventory checks evaluate manifest definitions only, never an engine loader.
  manifest <- new.env(parent = baseenv())
  base::sys.source(file.path(root, "R/source_manifest.R"), envir = manifest)
  for (scope in c("design", "simulation", "aim1", "calibration", "validation", "production", "package")) {
    files <- manifest$tsah_source_files(scope)
    check(is.character(files) && length(files) > 0L && !anyNA(files) &&
          !anyDuplicated(files) && all(file.exists(file.path(root, files))),
          paste(scope, "scope has complete unique files"))
    check(!any(grepl("^(development|tests|user)/", files)),
          paste(scope, "scope excludes developer/user entries"))
    check(!any(grepl("user_runtime\\.R$", files)),
          paste(scope, "scope excludes user controllers"))
  }
  design_files <- manifest$tsah_source_files("design")
  check(!any(startsWith(design_files, "R/simulation/")), "design provenance excludes simulation")
  package_files <- manifest$tsah_source_files("package")
  check(all(c("R/simulation/aim1_plan.R", "R/simulation/aim1_replicate.R",
              "R/simulation/aim1_records.R", "R/reporting/table8_export.R") %in% package_files),
        "future package inventory includes Aim 1 and Table 8")
  for (name in c("prototype_source.R", "prototype_analysis.R", "prototype_data.R", "prototype_ec.R", "prototype_core.R")) {
    paths <- manifest$tsah_source_path(name)
    check(length(paths) > 0L && all(file.exists(file.path(root, paths))),
          paste("explicit old basename alias", name))
  }
  # New workers do not inherit .GlobalEnv or loaded project modules from a
  # preceding check. The executable is the currently selected R installation.
  worker <- file.path(audit_dir, "source_worker.R")
  dump(".source_responsibility_worker", file = worker, envir = environment())
  cat("\nargs <- commandArgs(TRUE)\n.source_responsibility_worker(args[1L], args[2L], args[3L])\n",
      file = worker, append = TRUE)
  reports <- list()
  core_functions <- c("stage1_gate", "predictive_probability", "select_target_size",
    "query_target_size", "plan_ec_information", "reassess_lock_topup",
    "design_initial_allocation", "design_checkpoint_index", "analyze_locked_stage2")
  simulation_functions <- c("generate_prototype_data", "draw_prototype_outcomes",
    "generate_stage1_cohort", "simulate_complete_trial", "implement_stage2")
  for (profile in c("design", "simulation", "aim1", "calibration", "validation", "user_aim1", "user_aim2", "user_calibration", "user_validation")) {
    output <- file.path(audit_dir, paste0(profile, ".rds"))
    log <- file.path(audit_dir, paste0(profile, ".log"))
    status <- suppressWarnings(system2(file.path(R.home("bin"), "Rscript"),
      c("--vanilla", shQuote(worker), shQuote(root), shQuote(profile), shQuote(output)),
      stdout = log, stderr = log))
    check(identical(status, 0L) && file.exists(output), paste(profile, "fresh import succeeds"))
    report <- readRDS(output); reports[[profile]] <- report
    check(report$success && report$cwd_unchanged && report$rng_unchanged,
          paste(profile, "definitions only and caller cwd/RNG preserved"))
    check(report$tsahec_not_loaded, paste(profile, "does not load installed package on import"))
    check(!any(grepl("^(development|tests)/", report$loaded)),
          paste(profile, "does not import debug/pilots/tests"))
    if (profile %in% c("design", "simulation", "aim1", "calibration", "validation")) {
      check(all(core_functions %in% report$functions), paste(profile, "complete design interface"))
      check(all(report$loaded %in% manifest$tsah_source_files(profile)),
            paste(profile, "imports match declared engine scope"))
      check(!any(c("prepare_aim1_user", "run_aim1_user", "prepare_aim2_user", "run_aim2_user") %in%
                 report$functions), paste(profile, "excludes user controllers"))
      if (profile %in% c("design", "simulation", "aim1")) {
        check(!any(c("prepare_calibration_candidates", "run_hybrid_calibration",
                     "run_independent_validation") %in% report$functions),
              paste(profile, "excludes search/validation controllers"))
      }
    }
    if (profile == "design") {
      check(!any(startsWith(report$loaded, "R/simulation/")), "design imports no simulation sources")
      check(!any(c(simulation_functions, "prototype_ec_review", "aim1_implement_matching",
                   "aim1_implement_planning_only") %in% report$functions),
            "design imports no patient/DGP/synthetic conduct adapters")
    }
    if (profile == "simulation") {
      check(all(simulation_functions %in% report$functions), "trial runtime includes required DGP/Stage 2 adapter")
      check(!any(c("aim1_implement_matching", "aim1_implement_planning_only") %in% report$functions),
            "complete-trial runtime excludes Aim 1 comparator adapters")
      if (!is.null(report$legacy_batch)) {
        check(report$legacy_batch$rejected && report$legacy_batch$source_drift_rejection,
              "historical batch refuses changed/missing source files before execution")
        check(report$legacy_batch$bytes_unchanged && report$legacy_batch$fingerprints_unchanged,
              "historical batch bytes/fingerprints are not translated or restamped")
      }
    }
    if (profile == "aim1") {
      check(all(c("generate_prototype_data", "draw_prototype_outcomes", "implement_stage2",
        "aim1_matching_plan", "aim1_implement_matching", "aim1_implement_planning_only",
        "prepare_aim1_plan", "run_aim1_replicate", "aim1_method_record") %in% report$functions),
        "Aim 1 includes full shared-data/four-method dependencies")
    }
    if (profile == "calibration") {
      check(all(c("prepare_calibration_candidates", "prepare_hybrid_calibration",
        "run_hybrid_calibration", "make_calibration_evidence", "adapt_calibration_evidence",
        "freeze_calibration_winner", "simulate_production_trial") %in% report$functions),
        "calibration loader includes full producer/evidence/production guard definitions")
    }
    if (profile == "validation") {
      check(all(c("run_independent_validation", "make_independent_validation_plan",
        "read_independent_validation", ".assess_independent_validation",
        "simulate_production_trial") %in% report$functions),
        "validation loader includes plan/readiness/classification/production guard definitions")
      check(!any(c("prepare_calibration_candidates", "prepare_hybrid_calibration",
        "run_hybrid_calibration") %in% report$functions),
        "validation loader excludes candidate-generation/search controllers")
    }
    if (profile == "user_aim1") {
      check(all(c("aim1_config", "prepare_aim1_user", "run_aim1_user") %in% report$functions),
            "Aim 1 user API defined")
      check(!any(simulation_functions %in% report$functions), "Aim 1 entry does not eagerly import engine")
    }
    if (profile == "user_aim2") {
      check(all(c("aim2_config", "prepare_aim2_user", "run_aim2_user") %in% report$functions),
            "Aim 2 user API defined")
      check(!any(simulation_functions %in% report$functions), "Aim 2 entry does not eagerly import engine")
    }
    if (profile == "user_calibration") {
      check(all(c("aim2_calibration_config", "prepare_aim2_calibration",
                  "run_aim2_calibration", "read_aim2_calibration") %in% report$functions),
            "current Calibration user API defined")
      check(!any(simulation_functions %in% report$functions), "Calibration entry does not eagerly import engine")
    }
    if (profile == "user_validation") {
      check(all(c("aim2_validation_config", "prepare_aim2_validation",
                  "run_aim2_validation", "read_aim2_validation") %in% report$functions),
            "current Validation user API defined")
      check(!any(simulation_functions %in% report$functions), "Validation entry does not eagerly import engine")
    }
  }
  saveRDS(list(checks_passed = checks, indexed_function_count = nrow(locations), profiles = reports,
    patient_generations = 0L, trial_executions = 0L, bootstrap_executions = 0L,
    candidate_searches = 0L, formal_calibration = 0L, formal_validation = 0L),
    file.path(audit_dir, "source_responsibility_results.rds"), version = 3L)
  cat("PASS:", checks, "source-responsibility checks;", nrow(locations),
      "current function locations indexed; zero patient/trial/bootstrap/search executions.\n")
  cat("Audit directory:", audit_dir, "\n")
  invisible(list(checks = checks, indexed_function_count = nrow(locations), profiles = reports))
}

if (sys.nframe() == 0L) {
  args <- commandArgs(TRUE)
  run_source_responsibility_tests(if (length(args)) args[[1L]] else tempfile("source_responsibilities_"))
}
