# Independent Validation user controller. Statistical rules remain in the engine.
# Formal evidence and an explicit fixture-debug entry have separate dispatch paths.

.aim2_validation_at_root <- function(code) {
  previous <- getwd()
  on.exit(setwd(previous), add = TRUE)
  setwd(.aim2_validation_root)
  force(code)
}

.aim2_validation_load <- function(debug = FALSE) {
  source("R/load_validation.R", local = FALSE)
  source("R/reporting/table8_export.R", local = FALSE)
  if (debug) {
    source("development/debug/validation_controller.R", local = FALSE)
    source("R/validation/validation_user_fixture.R", local = FALSE)
  }
}

.aim2_validation_path <- function(path, existing = FALSE) {
  if (!is.character(path) || length(path) != 1L || is.na(path) || !nzchar(path)) {
    stop("Supply one nonempty local path.", call. = FALSE)
  }
  path <- path.expand(path)
  if (!grepl("^(/|[A-Za-z]:[/\\\\])", path)) path <- file.path(getwd(), path)
  normalizePath(path, winslash = "/", mustWork = existing)
}

# Frozen inputs are R objects or RDS paths. B and B_boot come from the frozen rule.
aim2_validation_config <- function(output_dir, seed, frozen_design = NULL,
    calibration_evidence = NULL, R_validation = 5000L, rng_registry_dir = NULL) {
  list(frozen_design = frozen_design, calibration_evidence = calibration_evidence,
    R_validation = R_validation, seed = seed, output_dir = output_dir,
    rng_registry_dir = rng_registry_dir)
}

.aim2_validation_inputs <- function(input) {
  expected <- names(formals(aim2_validation_config))
  if (!is.list(input) || is.null(names(input)) || anyDuplicated(names(input)) ||
      any(!names(input) %in% expected)) stop("Unknown or duplicate Validation inputs.")
  input <- do.call(aim2_validation_config, input)
  input$output_dir <- .aim2_validation_path(input$output_dir)
  for (name in c("frozen_design", "calibration_evidence")) {
    if (is.character(input[[name]])) {
      input[[name]] <- .aim2_validation_path(input[[name]], TRUE)
    }
  }
  if (!is.null(input$rng_registry_dir)) {
    input$rng_registry_dir <- .aim2_validation_path(input$rng_registry_dir, TRUE)
    if (!dir.exists(input$rng_registry_dir)) stop("RNG registry must be a directory.")
  }
  .aim2_validation_at_root({
    .aim2_validation_load()
    input$R_validation <- .simulation_count(input$R_validation, "R_validation", 1L)
    input$seed <- .simulation_count(input$seed, "independent seed", 1L)
    input
  })
}

.aim2_validation_object <- function(value) {
  if (is.character(value)) readRDS(.aim2_validation_path(value, TRUE)) else value
}

.aim2_validation_selection <- function(evidence, bundle) {
  if (is.list(evidence) && !is.null(evidence$selection)) return(evidence$selection)
  if (is.list(evidence) && "selected_candidate_id" %in% names(evidence)) return(evidence)
  if (is.list(bundle) && !is.null(bundle$selection)) return(bundle$selection)
  NULL
}

.aim2_validation_sources <- function(debug = FALSE) {
  extra <- c("user/aim2_validation.R", "R/simulation/aim2_validation_user.R")
  if (debug) extra <- c(extra, "R/validation/validation_user_fixture.R",
                       "development/debug/validation_controller.R")
  sort(unique(c(tsah_source_files(if (debug) "validation" else "production"), extra)))
}

.aim2_validation_prior_files <- function(input) {
  paths <- list.files("results", pattern = "^(rng_schedule|rng_streams)[.]csv$",
                     recursive = TRUE, full.names = TRUE)
  if (!is.null(input$rng_registry_dir)) paths <- c(paths, list.files(input$rng_registry_dir,
    pattern = "^(rng_schedule|rng_streams)[.]csv$", recursive = TRUE, full.names = TRUE))
  paths <- sort(unique(normalizePath(paths, mustWork = TRUE)))
  paths <- paths[!startsWith(paths, paste0(normalizePath(input$output_dir, mustWork = FALSE), "/"))]
  paths[vapply(paths, function(path) nrow(utils::read.csv(path)) > 0L, logical(1))]
}

.aim2_validation_input_files <- function(input) {
  # Lists are already sealed into the user plan. Only explicit file paths are fingerprinted here.
  paths <- vapply(Filter(is.character, input[c("frozen_design", "calibration_evidence")]),
    .aim2_validation_path, character(1), existing = TRUE)
  if (length(paths)) trial_batch_source_fingerprints(sort(unique(paths))) else {
    data.frame(path = character(), md5 = character())
  }
}

.aim2_validation_empty_summary <- function() {
  data.frame(scenario_id = character(), R_requested = integer(), R_completed = integer(),
    early_positive = integer(), ate_positive = integer(), early_contribution = numeric(),
    ate_contribution = numeric(), pi_plus = numeric(), mcse = numeric(),
    mc_lower = numeric(), mc_upper = numeric(), mean_new_enrollment = numeric(),
    unresolved = integer())
}

.aim2_validation_json <- function(value, path) {
  .batch4_atomic(path, function(tmp) jsonlite::write_json(value, tmp,
    auto_unbox = TRUE, pretty = TRUE, null = "null", na = "null", digits = 16))
}

.aim2_validation_write <- function(result, readiness = NULL) {
  path <- result$output_dir
  .batch4_rds(result, file.path(path, "validation_output.rds"))
  .batch4_csv(result$validation_summary, file.path(path, "validation_summary.csv"))
  .aim2_validation_json(result[c("status", "mode", "test_only", "formal_ready",
    "selected_candidate_id", "frozen_design_id", "classification", "debug_classification",
    "formal_validation_status", "formal_validation_trials", "debug_trials",
    "streams_allocated", "patient_data_generated")], file.path(path, "validation_status.json"))
  if (!is.null(readiness)) .aim2_validation_json(readiness, file.path(path, "readiness.json"))
  invisible(result)
}

.aim2_validation_stopped <- function(input, readiness) {
  path <- input$output_dir
  if (file.exists(path) || !dir.create(path, recursive = TRUE)) stop("Use a new Validation output directory.")
  input$output_dir <- normalizePath(path, mustWork = TRUE)
  result <- list(input = input, output_dir = input$output_dir, status = readiness$status,
    mode = "readiness", test_only = FALSE, formal_ready = FALSE, readiness = readiness,
    selected_candidate_id = NULL, frozen_design = NULL, frozen_design_id = NULL,
    validation_summary = .aim2_validation_empty_summary(), classification = "not_performed",
    debug_classification = NULL, formal_validation_status = "not_performed",
    formal_validation_trials = 0L, debug_trials = 0L,
    streams_allocated = FALSE, patient_data_generated = FALSE)
  .aim2_validation_write(result, readiness)
  stop(structure(list(message = paste("Validation stopped before RNG and patient generation:", readiness$status),
    call = NULL, output_dir = result$output_dir, readiness = readiness),
    class = c("tsah_validation_not_ready", "error", "condition")))
}

# Pure handoff checks precede a saved plan. No stream or reservoir is allocated.
prepare_aim2_validation <- function(config) {
  input <- .aim2_validation_inputs(config)
  .aim2_validation_at_root({
    evidence <- .aim2_validation_object(input$calibration_evidence)
    bundle <- .aim2_validation_object(input$frozen_design)
    selection <- .aim2_validation_selection(evidence, bundle)
    readiness <- check_validation_readiness(selection, bundle, evidence)
    if (!isTRUE(readiness$ready)) .aim2_validation_stopped(input, readiness)
    .production_budget(list(R = input$R_validation, B = bundle$implementation_spec$B,
      B_boot = bundle$implementation_spec$B_boot), formal = TRUE, purpose = "validation")
    if (input$seed == evidence$search_spec$master_seed) stop("Use a separate independent validation seed.")
    .aim2_validation_save_plan(input, bundle, evidence, readiness, fixture = FALSE)
  })
}

.aim2_validation_save_plan <- function(input, bundle, evidence, readiness, fixture) {
  sources <- trial_batch_source_fingerprints(.aim2_validation_sources(fixture))
  prior <- .aim2_validation_prior_files(input)
  .production_prior_states(prior)
  files <- .aim2_validation_input_files(input)
  path <- input$output_dir
  if (file.exists(path) || !dir.create(path, recursive = TRUE)) stop("Use a new Validation output directory.")
  path <- normalizePath(path, mustWork = TRUE)
  input$output_dir <- path
  payload <- list(schema = "tsah_local_validation_user_plan_v1", input = input,
    frozen_design = bundle, calibration_evidence = evidence, readiness = readiness,
    fixture = fixture, source_fingerprints = sources, runtime = .batch4_environment(),
    input_files = files, prior_rng_sources = if (length(prior)) {
      trial_batch_source_fingerprints(prior)
    } else data.frame(path = character(), md5 = character()))
  payload$plan_signature <- .simulation_signature(payload)
  .batch4_rds(payload, file.path(path, "validation_user_plan.rds"))
  .aim2_validation_json(readiness, file.path(path, "readiness.json"))
  .aim2_validation_json(list(R_validation = input$R_validation, seed = input$seed,
    B = bundle$implementation_spec$B, B_boot = bundle$implementation_spec$B_boot,
    frozen_design_id = bundle$frozen_design_id, output_dir = path, fixture = fixture),
    file.path(path, "validation_configuration.json"))
  path
}

.aim2_validation_user_plan <- function(path, fixture) {
  saved <- file.path(path, "validation_user_plan.rds")
  if (!file.exists(saved)) stop("No executable user plan exists. Read readiness.json.")
  plan <- readRDS(saved)
  if (!identical(plan$schema, "tsah_local_validation_user_plan_v1") ||
      !identical(plan$fixture, fixture) || !identical(plan$input$output_dir, path) ||
      !identical(plan$plan_signature, .simulation_signature(plan[setdiff(names(plan), "plan_signature")])) ||
      !identical(plan$runtime, .batch4_environment()) ||
      !identical(plan$source_fingerprints, trial_batch_source_fingerprints(plan$source_fingerprints$path))) {
    stop("Validation plan, execution path, sources or runtime changed.")
  }
  for (name in c("input_files", "prior_rng_sources")) {
    if (nrow(plan[[name]]) && !identical(plan[[name]], trial_batch_source_fingerprints(plan[[name]]$path))) {
      stop("Frozen input or prior RNG files changed.")
    }
  }
  if (!identical(plan$prior_rng_sources$path, .aim2_validation_prior_files(plan$input))) {
    stop("Registered RNG schedules changed after preparation.")
  }
  plan
}

.aim2_validation_summary <- function(records, classification) {
  groups <- summarize_trial_records(records)$groups
  bounds <- classification$CP_bounds
  index <- match(groups$scenario_id, bounds$scenario_id)
  data.frame(scenario_id = groups$scenario_id, R_requested = groups$R_requested,
    R_completed = groups$R_completed, early_positive = groups$stage1_positive_count,
    ate_positive = groups$stage2_positive_count, early_contribution = groups$stage1_positive_probability,
    ate_contribution = groups$stage2_positive_probability, pi_plus = groups$positive_probability,
    mcse = groups$positive_mcse, mc_lower = bounds$L[index], mc_upper = bounds$U[index],
    mean_new_enrollment = groups$expected_total_enrollment, unresolved = groups$decisions_unknown)
}

.aim2_validation_output <- function(plan, raw) {
  fixture <- plan$fixture
  complete <- isTRUE(raw$status$execution_complete)
  result <- list(input = plan$input, output_dir = plan$input$output_dir,
    status = if (complete) "completed" else "incomplete_execution",
    mode = if (fixture) "fixture_debug" else "formal_validation", test_only = fixture,
    formal_ready = !fixture, readiness = plan$readiness,
    selected_candidate_id = if (fixture) NULL else plan$frozen_design$selection$selected_candidate_id,
    frozen_design = plan$frozen_design, frozen_design_id = plan$frozen_design$frozen_design_id,
    validation_summary = .aim2_validation_summary(raw$records, raw$classification),
    classification = if (fixture) "not_performed" else raw$classification$classification,
    debug_classification = if (fixture) raw$classification$debug_classification else NULL,
    formal_validation_status = if (fixture) "not_performed" else raw$classification$classification,
    formal_validation_trials = if (fixture) 0L else sum(raw$records$status %in% c("completed", "failed")),
    debug_trials = if (fixture) sum(raw$records$status == "completed") else 0L,
    streams_allocated = TRUE, patient_data_generated = TRUE)
  .aim2_validation_write(result)
  result
}

# Execute one qualified formal rule. This entry has no fixture or override mode.
run_aim2_validation <- function(plan_dir, resume = FALSE, progress = NULL) {
  path <- .aim2_validation_path(plan_dir, TRUE)
  .aim2_validation_at_root({
    .aim2_validation_load()
    plan <- .aim2_validation_user_plan(path, fixture = FALSE)
    ready <- check_validation_readiness(plan$frozen_design$selection,
      plan$frozen_design, plan$calibration_evidence)
    if (!isTRUE(ready$ready)) stop("Validation handoff is no longer ready.")
    .aim2_validation_run(plan, resume, progress, fixture = FALSE)
  })
}

# Explicit fixture freeze. A candidate ID is supplied for workflow debugging only.
make_aim2_validation_fixture <- function(calibration_plan, candidate_id) {
  calibration_plan <- .aim2_validation_path(calibration_plan, TRUE)
  .aim2_validation_at_root({
    .aim2_validation_load(debug = TRUE)
    .make_local_validation_fixture(calibration_plan, candidate_id,
                                   .aim2_validation_sources(debug = TRUE))
  })
}

# Separate test-only preparation preserves the main qualified-rule gate.
prepare_aim2_validation_debug <- function(config) {
  input <- .aim2_validation_inputs(config)
  .aim2_validation_at_root({
    .aim2_validation_load(debug = TRUE)
    if (!is.null(input$calibration_evidence)) stop("Fixture debugging takes its own frozen fixture only.")
    bundle <- .aim2_validation_object(input$frozen_design)
    validate_local_validation_fixture(bundle)
    if (input$R_validation > 20L) stop("Fixture debug requires R_validation<=20.")
    if (input$seed == bundle$origin$source_calibration_seed) stop("Use a separate independent validation seed.")
    readiness <- list(ready = FALSE, status = "fixture_debug_only", formal_ready = FALSE,
      stage = "pre_rng_pre_data", formal_validation_status = "not_performed")
    .aim2_validation_save_plan(input, bundle, NULL, readiness, fixture = TRUE)
  })
}

# Scoped schema adapter reuses the existing validation controller and assessment.
# The archived fixture validator and formal public gate retain their own contracts.
.aim2_validation_fixture_engine <- function() {
  scope <- new.env(parent = globalenv())
  scope$validate_frozen_validation_bundle <- validate_local_validation_fixture
  for (name in c("prepare_validation_debug", ".validate_validation_debug_plan",
                 "run_validation_debug", "read_validation_debug")) {
    scope[[name]] <- get(name, mode = "function")
    environment(scope[[name]]) <- scope
  }
  scope
}

run_aim2_validation_debug <- function(plan_dir, resume = FALSE, progress = NULL) {
  path <- .aim2_validation_path(plan_dir, TRUE)
  .aim2_validation_at_root({
    .aim2_validation_load(debug = TRUE)
    plan <- .aim2_validation_user_plan(path, fixture = TRUE)
    validate_local_validation_fixture(plan$frozen_design)
    .aim2_validation_run(plan, resume, progress, fixture = TRUE)
  })
}

.aim2_validation_run <- function(plan, resume, progress, fixture) {
  if (!is.logical(resume) || length(resume) != 1L || is.na(resume) ||
      (!is.null(progress) && !is.function(progress))) stop("Invalid resume/progress controls.")
  cfg <- plan$input
  path <- cfg$output_dir
  workflow <- file.path(path, "workflow")
  saved <- file.path(workflow, "validation_plan.rds")
  if (file.exists(workflow) && !resume) stop("Use resume=TRUE for an existing workflow.")
  if (file.exists(saved)) {
    existing <- readRDS(saved)
    if (!identical(existing$frozen_bundle, plan$frozen_design) ||
        existing$master_seed != cfg$seed || existing$budget$R != cfg$R_validation ||
        !identical(existing$source_fingerprints, plan$source_fingerprints) ||
        existing$validation_id != paste0("local-validation-", substr(plan$plan_signature, 1L, 16L))) {
      stop("Workflow belongs to a different Validation user plan.")
    }
  }
  engine <- if (fixture) .aim2_validation_fixture_engine() else NULL
  inner <- NULL
  tryCatch({
    inner <- if (file.exists(saved)) readRDS(saved) else if (fixture) {
      engine$prepare_validation_debug(plan$frozen_design, R = cfg$R_validation,
        master_seed = cfg$seed,
        validation_id = paste0("local-validation-", substr(plan$plan_signature, 1L, 16L)),
        source_files = plan$source_fingerprints$path,
        prior_rng_schedule_files = sort(unique(c(plan$prior_rng_sources$path,
                                                plan$frozen_design$provenance$calibration_rng_schedule_path))))
    } else {
      make_independent_validation_plan(plan$calibration_evidence, plan$frozen_design,
        R = cfg$R_validation, master_seed = cfg$seed,
        validation_id = paste0("local-validation-", substr(plan$plan_signature, 1L, 16L)),
        output_dir = workflow, prior_rng_schedule_files = plan$prior_rng_sources$path,
        source_files = plan$source_fingerprints$path)
    }
    raw <- if (fixture) engine$run_validation_debug(inner, workflow,
      resume = resume && file.exists(saved), progress = progress) else {
      run_independent_validation(plan$frozen_design$selection, plan$frozen_design,
        plan$calibration_evidence, workflow, inner, resume = resume && file.exists(saved), progress = progress)
    }
    .aim2_validation_output(plan, raw)
  }, error = function(error) {
    if (!is.null(inner) && file.exists(saved)) {
      tryCatch({
        partial <- if (fixture) .validation_debug_outputs(inner, workflow, FALSE) else {
          .independent_validation_outputs(inner, workflow, FALSE)
        }
        .aim2_validation_output(plan, partial)
      }, error = function(partial_error) NULL)
    }
    .batch4_rds(list(message = conditionMessage(error), status = "incomplete_execution",
      plan_signature = plan$plan_signature, statistical_decision_assigned = FALSE),
      file.path(path, paste0("failure_", format(Sys.time(), "%Y%m%dT%H%M%OS6"), ".rds")))
    stop(error)
  })
}

# Read stopped, partial or completed user-facing output without execution.
read_aim2_validation <- function(output_dir) {
  path <- .aim2_validation_path(output_dir, TRUE)
  readRDS(file.path(path, "validation_output.rds"))
}
