# Independent validation of ONE calibrated/frozen rule; no search or selection.
# Source: manuscript 3862145, Section 4.2 and Supplement S2/S3.

# Purpose: verify a production bundle's identity, methods and live sources.
# Input: frozen producer bundle. Output: TRUE or an error, before any RNG/data.
# Evidence authority is checked separately by the recomputing handoff adapter.
.validate_frozen_calibrated_bundle <- function(bundle, verify_sources = TRUE) {
  if (!is.logical(verify_sources) || length(verify_sources) != 1L || is.na(verify_sources)) {
    stop("verify_sources must be explicit TRUE/FALSE.", call. = FALSE)
  }
  required <- c("schema", "mode", "manuscript_commit", "target_rule", "design_spec",
    "scenario_specs", "implementation_spec", "source_fingerprints", "runtime_environment",
    "calibration_id", "evidence_signature", "test_only", "calibration_status",
    "formal_validation_status", "frozen_design_id", "bundle_signature")
  if (!is.list(bundle) || anyDuplicated(names(bundle)) || !all(required %in% names(bundle)) ||
      !identical(bundle$schema, "tsah_frozen_calibrated_design_v1") ||
      !identical(bundle$mode, "formal_validation") || !identical(bundle$test_only, FALSE) ||
      !identical(bundle$calibration_status, "calibrated") ||
      !identical(bundle$formal_validation_status, "not_performed") ||
      !identical(bundle$bundle_signature,
        .simulation_signature(bundle[setdiff(names(bundle), "bundle_signature")]))) {
    stop("Invalid, non-production or changed frozen calibrated design.", call. = FALSE)
  }
  for (name in c("calibration_id", "evidence_signature", "frozen_design_id")) {
    .batch4_string(bundle[[name]], name)
  }
  rule <- bundle$target_rule
  validate_frozen_target_map(rule, expected_manuscript_commit = bundle$manuscript_commit)
  if (!identical(bundle$manuscript_commit, bundle$design_spec$manuscript_commit) ||
      !identical(bundle$design_spec$planning_config, rule$config)) {
    stop("Frozen map, design and manuscript do not match.", call. = FALSE)
  }
  if (!is.list(bundle$scenario_specs) || !identical(names(bundle$scenario_specs), c("H0", "H1"))) {
    stop("One frozen H0/H1 pair is required.", call. = FALSE)
  }
  lapply(bundle$scenario_specs, validate_simulation_scenario)
  implementation <- bundle$implementation_spec
  B <- .simulation_count(implementation$B, "frozen B", 1L)
  B_boot <- .simulation_count(implementation$B_boot, "frozen B_boot", 2L)
  expected <- .validation_implementation_spec(bundle$design_spec)
  expected$B <- B; expected$B_boot <- B_boot
  if (!identical(implementation, expected)) {
    stop("Frozen recruitment, EC review, inference, fallback or numerical controls differ from the implementation.", call. = FALSE)
  }
  if (verify_sources && (!identical(bundle$source_fingerprints,
      trial_batch_source_fingerprints(bundle$source_fingerprints$path)) ||
      !identical(bundle$runtime_environment, .batch4_environment()))) {
    stop("Frozen calibration sources/runtime changed; new calibration is required.", call. = FALSE)
  }
  invisible(TRUE)
}

.production_validation_json <- function(value, path) {
  .batch4_atomic(path, function(tmp) jsonlite::write_json(value, tmp,
    pretty = TRUE, auto_unbox = TRUE, null = "null", na = "null", digits = 16))
}

# Purpose: seal an independent plan AFTER a genuine calibration handoff.
# Inputs: original evidence/bundle, explicit R/seed/ID and registered prior RNG
# paths. Output: sealed plan/new streams/reservoirs; R is not outcome-adaptive.
# B/B_boot are taken from the evaluated implementation, never caller defaults.
make_independent_validation_plan <- function(calibration_evidence, frozen_bundle,
    R, master_seed, validation_id, output_dir, prior_rng_schedule_files = NULL,
    source_files = sort(list.files("R", pattern = "\\.R$", full.names = TRUE))) {
  if (is.character(calibration_evidence) && length(calibration_evidence) == 1L &&
      !is.na(calibration_evidence)) calibration_evidence <- readRDS(calibration_evidence)
  adapted <- adapt_calibration_evidence(calibration_evidence, verify_sources = TRUE)
  readiness <- check_validation_readiness(adapted$selection, frozen_bundle,
                                         calibration_evidence)
  if (!isTRUE(readiness$ready)) {
    stop("Cannot prepare a formal validation plan: ", readiness$status, call. = FALSE)
  }
  R <- .simulation_count(R, "R", 1L)
  master_seed <- .simulation_count(master_seed, "master_seed", 1L)
  .batch4_string(validation_id, "validation_id")
  output_dir <- .complete_audit_directory(output_dir, must_be_new = TRUE)
  .validate_frozen_calibrated_bundle(frozen_bundle)
  budget <- .production_budget(list(R = R, B = frozen_bundle$implementation_spec$B,
    B_boot = frozen_bundle$implementation_spec$B_boot), formal = TRUE, purpose = "validation")
  sources <- trial_batch_source_fingerprints(source_files)
  if (is.null(prior_rng_schedule_files)) prior_rng_schedule_files <- .production_prior_rng_paths()
  # A caller may add paths, but cannot omit an already registered earlier run.
  registered <- .production_prior_rng_paths()
  registered <- if (length(registered)) normalizePath(registered, winslash = "/", mustWork = TRUE) else character()
  supplied <- if (length(prior_rng_schedule_files)) normalizePath(prior_rng_schedule_files,
    winslash = "/", mustWork = TRUE) else character()
  if (!all(registered %in% supplied)) {
    stop("The validation RNG registry omits a registered earlier run.", call. = FALSE)
  }
  prior <- .production_prior_states(prior_rng_schedule_files)
  search <- calibration_evidence$search_spec
  calibration_states <- search$rng_schedule$rng_state
  if (!is.character(calibration_states) || anyNA(calibration_states)) {
    stop("Original calibration component states are required before independent validation.", call. = FALSE)
  }
  prior <- unique(c(prior, calibration_states))
  prior_sources <- if (length(prior_rng_schedule_files)) {
    trial_batch_source_fingerprints(prior_rng_schedule_files)
  } else data.frame(path = character(), md5 = character(), stringsAsFactors = FALSE)
  # All pre-RNG readiness/source checks above have succeeded.
  rng <- make_production_component_streams(master_seed, R, "validation", prior)
  scenarios <- frozen_bundle$scenario_specs
  capacity <- max(frozen_bundle$target_rule$config$candidates)
  reservoirs <- setNames(lapply(names(scenarios), function(id) {
    setNames(lapply(seq_len(R), function(i) {
      make_stage2_reservoir(capacity, scenarios[[id]], rng$streams[[id]][[i]])
    }), as.character(seq_len(R)))
  }), names(scenarios))
  payload <- list(schema = "tsah_independent_validation_plan_v1", mode = "formal_validation",
    validation_id = validation_id, calibration_id = frozen_bundle$calibration_id,
    evidence_signature = frozen_bundle$evidence_signature,
    frozen_design_id = frozen_bundle$frozen_design_id,
    calibration_evidence = calibration_evidence, frozen_bundle = frozen_bundle,
    scenarios = scenarios, budget = budget, output_dir = output_dir,
    master_seed = master_seed, source_fingerprints = sources,
    runtime_environment = .batch4_environment(), prior_rng_sources = prior_sources,
    prior_rng_state_count = length(prior), calibration_rng_states = calibration_states,
    rng_scheme = rng$scheme, rng_schedule = rng$schedule, streams = rng$streams,
    shared_reservoirs = reservoirs, capacity_M = capacity, unit_test = FALSE,
    test_only = FALSE, formal_validation_status = "not_performed")
  payload$validation_plan_signature <- .simulation_signature(payload)
  namespace <- paste(validation_id, frozen_bundle$frozen_design_id, sep = "__")
  context <- list(schema = "tsah_production_context_v1", purpose = "validation",
    mode = "formal_validation", test_only = FALSE, task_namespace = namespace,
    calibration_id = frozen_bundle$calibration_id,
    evidence_signature = frozen_bundle$evidence_signature,
    frozen_design_id = frozen_bundle$frozen_design_id, validation_id = validation_id,
    validation_plan_signature = payload$validation_plan_signature,
    target_rule_id = frozen_bundle$target_rule$rule_id,
    source_fingerprints = sources, budget = budget, streams = rng$streams, rng_schedule = rng$schedule,
    shared_reservoirs = reservoirs)
  representatives <- paste(namespace, "validation", c("H0", "H1"), "formal_validation",
                            "00001", sep = "__")
  payload$batch <- prepare_trial_batch(frozen_bundle$target_rule, frozen_bundle$design_spec,
    scenarios, phase = "validation", profiles = data.frame(profile_id = "formal_validation",
      R = R, B = payload$budget$B, B_boot = payload$budget$B_boot, stringsAsFactors = FALSE),
    master_seed = master_seed, representative_tasks = representatives,
    source_files = source_files, production_context = context)
  payload$integrity_signature <- .simulation_signature(payload)
  .validate_independent_validation_plan(payload)
  payload
}

# Purpose: reject changed identity/config/source and reused calibration states.
# Input: sealed plan. Output: TRUE or an error without allocating any new data.
.validate_independent_validation_plan <- function(plan, verify_sources = TRUE) {
  if (!is.logical(verify_sources) || length(verify_sources) != 1L || is.na(verify_sources)) {
    stop("verify_sources must be explicit TRUE/FALSE.", call. = FALSE)
  }
  if (!is.list(plan) || !identical(plan$schema, "tsah_independent_validation_plan_v1") ||
      !identical(plan$mode, "formal_validation") || !identical(plan$test_only, FALSE) ||
      !identical(plan$unit_test, FALSE) ||
      !identical(plan$integrity_signature,
        .simulation_signature(plan[setdiff(names(plan), "integrity_signature")]))) {
    stop("Invalid, debug-only or changed independent-validation plan.", call. = FALSE)
  }
  core <- plan[setdiff(names(plan), c("validation_plan_signature", "batch", "integrity_signature"))]
  if (!identical(plan$validation_plan_signature, .simulation_signature(core))) {
    stop("Independent-validation plan identity changed.", call. = FALSE)
  }
  bundle <- plan$frozen_bundle
  .validate_frozen_calibrated_bundle(bundle, verify_sources)
  evidence <- adapt_calibration_evidence(plan$calibration_evidence, verify_sources)
  if (!isTRUE(evidence$ready) || !identical(bundle, evidence$frozen_design) ||
      !identical(plan$frozen_design_id, bundle$frozen_design_id) ||
      !identical(plan$calibration_id, bundle$calibration_id) ||
      !identical(plan$evidence_signature, bundle$evidence_signature) ||
      !identical(plan$scenarios, bundle$scenario_specs) ||
      !identical(plan$budget$B, bundle$implementation_spec$B) ||
      !identical(plan$budget$B_boot, bundle$implementation_spec$B_boot)) {
    stop("Validation plan does not bind the original calibrated frozen rule and implementation.", call. = FALSE)
  }
  .simulation_count(plan$budget$R, "R", 1L)
  .production_budget(plan$budget, formal = TRUE, purpose = "validation")
  .simulation_count(plan$master_seed, "master_seed", 1L)
  .batch4_string(plan$validation_id, "validation_id")
  if (!is.character(plan$output_dir) || length(plan$output_dir) != 1L ||
      !identical(plan$output_dir, .complete_audit_canonical_path(plan$output_dir))) {
    stop("Validation output path must be the original canonical absolute directory.", call. = FALSE)
  }
  original_calibration_states <- plan$calibration_evidence$search_spec$rng_schedule$rng_state
  if (!is.character(original_calibration_states) || anyNA(original_calibration_states) ||
      !length(original_calibration_states) ||
      !identical(plan$calibration_rng_states, original_calibration_states)) {
    stop("The calibration RNG registry must be the original evidence schedule, not a replacement.", call. = FALSE)
  }
  schedule <- plan$rng_schedule
  if (!is.data.frame(schedule) || !all(c("phase", "rng_state") %in% names(schedule)) ||
      anyNA(schedule$rng_state) || anyDuplicated(schedule$rng_state) ||
      any(schedule$phase != "validation") ||
      any(schedule$rng_state %in% original_calibration_states)) {
    stop("Validation component-state schedule is not independent of calibration.", call. = FALSE)
  }
  # Reconstruct metadata-only component states from the declared scheduler. This
  # preserves caller RNG and creates no patients/outcomes. Matching hashes alone
  # cannot allow a resealed foreign seed, state schedule or stream list.
  expected_rng <- make_production_component_streams(plan$master_seed, plan$budget$R,
    "validation", original_calibration_states)
  if (!identical(plan$streams, expected_rng$streams) ||
      !identical(schedule, expected_rng$schedule) || !identical(plan$rng_scheme, expected_rng$scheme)) {
    stop("Validation streams/schedule do not come from the sealed seed and scheduler.", call. = FALSE)
  }
  capacity <- max(bundle$target_rule$config$candidates)
  if (!identical(plan$capacity_M, capacity) ||
      !is.list(plan$shared_reservoirs) ||
      !identical(names(plan$shared_reservoirs), c("H0", "H1"))) {
    stop("Validation reservoir capacity or scenario registry changed.", call. = FALSE)
  }
  for (scenario_id in c("H0", "H1")) {
    reservoirs <- plan$shared_reservoirs[[scenario_id]]
    if (!is.list(reservoirs) || !identical(names(reservoirs), as.character(seq_len(plan$budget$R)))) {
      stop("Validation reservoirs must retain every requested replicate.", call. = FALSE)
    }
    for (replicate_id in names(reservoirs)) {
      reservoir <- reservoirs[[replicate_id]]
      if (!identical(reservoir$capacity_M, capacity)) {
        stop("Validation reservoir capacity differs from the frozen mapping.", call. = FALSE)
      }
      validate_stage2_reservoir(reservoir, plan$scenarios[[scenario_id]],
        plan$streams[[scenario_id]][[replicate_id]])
    }
  }
  batch <- plan$batch
  namespace <- paste(plan$validation_id, plan$frozen_design_id, sep = "__")
  expected_context <- list(schema = "tsah_production_context_v1", purpose = "validation",
    mode = "formal_validation", test_only = FALSE, task_namespace = namespace,
    calibration_id = plan$calibration_id, evidence_signature = plan$evidence_signature,
    frozen_design_id = plan$frozen_design_id, validation_id = plan$validation_id,
    validation_plan_signature = plan$validation_plan_signature,
    target_rule_id = bundle$target_rule$rule_id, source_fingerprints = plan$source_fingerprints,
    budget = plan$budget, streams = plan$streams, rng_schedule = schedule,
    shared_reservoirs = plan$shared_reservoirs)
  expected_profiles <- data.frame(profile_id = "formal_validation", R = plan$budget$R,
    B = plan$budget$B, B_boot = plan$budget$B_boot, stringsAsFactors = FALSE)
  expected_tasks <- do.call(rbind, lapply(c("H0", "H1"), function(id) {
    data.frame(task_id = paste(namespace, "validation", id, "formal_validation",
      sprintf("%05d", seq_len(plan$budget$R)), sep = "__"),
      phase = "validation", scenario_id = id, profile_id = "formal_validation",
      replicate_id = seq_len(plan$budget$R), B = plan$budget$B, B_boot = plan$budget$B_boot,
      master_seed = plan$master_seed, rule_id = bundle$target_rule$rule_id,
      calibration_id = plan$calibration_id, frozen_design_id = plan$frozen_design_id,
      validation_id = plan$validation_id, validation_plan_signature = plan$validation_plan_signature,
      evidence_signature = plan$evidence_signature, stringsAsFactors = FALSE)
  }))
  rownames(expected_tasks) <- NULL
  representatives <- paste(namespace, "validation", c("H0", "H1"), "formal_validation",
    "00001", sep = "__")
  if (!identical(batch$phase, "validation") || !identical(batch$test_only, FALSE) ||
      !identical(batch$target_rule, bundle$target_rule) ||
      !identical(batch$design_spec, bundle$design_spec) ||
      !identical(batch$scenarios, plan$scenarios) ||
      !identical(batch$master_seed, plan$master_seed) ||
      !identical(batch$streams, plan$streams) ||
      !identical(batch$rng_schedule, schedule) ||
      !identical(batch$profiles, expected_profiles) ||
      !identical(batch$tasks, expected_tasks) ||
      !identical(batch$representative_tasks, representatives) ||
      !identical(batch$production_context, expected_context) ||
      !identical(batch$source_fingerprints, plan$source_fingerprints) ||
      !identical(batch$runtime_environment, plan$runtime_environment)) {
    stop("Validation batch tasks/budgets/context differ from the sealed plan.", call. = FALSE)
  }
  if (verify_sources) {
    if (!identical(plan$source_fingerprints,
        trial_batch_source_fingerprints(plan$source_fingerprints$path)) ||
        !identical(plan$runtime_environment, .batch4_environment())) {
      stop("Validation source files/runtime changed; refusing run/resume.", call. = FALSE)
    }
    prior_sources <- plan$prior_rng_sources
    if (nrow(prior_sources) && !identical(prior_sources,
        trial_batch_source_fingerprints(prior_sources$path))) {
      stop("Registered prior RNG schedule files changed.", call. = FALSE)
    }
    prior <- .production_prior_states(prior_sources$path)
    if (any(schedule$rng_state %in% prior)) {
      stop("Validation reuses an earlier registered random component state.", call. = FALSE)
    }
  }
  .batch4_validate(batch, verify_sources)
  invisible(TRUE)
}

# Purpose: classify all requested formal fixed-rule records without feedback.
# Input: task records plus the sealed plan. Output: pass/fail/inconclusive or
# incomplete_execution, conservative CP bounds and honest-denominator summaries.
.assess_independent_validation <- function(records, plan, execution_complete) {
  task_fields <- names(plan$batch$tasks)
  if (!is.data.frame(records) || !all(task_fields %in% names(records)) ||
      !identical(records[task_fields], plan$batch$tasks) ||
      !is.logical(records$test_only) || anyNA(records$test_only) || any(records$test_only)) {
    stop("Formal validation records do not match every requested production task.", call. = FALSE)
  }
  summary <- summarize_trial_records(records, group_by =
    c("validation_id", "frozen_design_id", "rule_id", "phase", "scenario_id", "profile_id"))
  g <- summary$groups
  if (nrow(g) != 2L || !setequal(g$scenario_id, c("H0", "H1"))) {
    stop("Formal validation requires exactly two fixed reference scenarios.", call. = FALSE)
  }
  g <- g[match(c("H0", "H1"), g$scenario_id), , drop = FALSE]
  if (any(g$R_requested != plan$budget$R)) stop("Validation requested denominator changed.", call. = FALSE)
  complete <- isTRUE(execution_complete) && all(records$status == "completed")
  assessed <- classify_validation_counts(
    list(r = g$positive_count[1L], u = g$decisions_unknown[1L], R = g$R_requested[1L]),
    list(r = g$positive_count[2L], u = g$decisions_unknown[2L], R = g$R_requested[2L]),
    execution_complete = complete, c0 = .05, c1 = .80, confidence = .95)
  list(classification = assessed$classification,
    diagnostic_statistical_classification = assessed$diagnostic_statistical_classification,
    formal_validation_status = assessed$classification,
    validation_status = assessed$classification, mode = "formal_validation", test_only = FALSE,
    validation_id = plan$validation_id, frozen_design_id = plan$frozen_design_id,
    calibration_id = plan$calibration_id, evidence_signature = plan$evidence_signature,
    validation_plan_signature = plan$validation_plan_signature,
    execution_complete = complete, CP_bounds = assessed$CP_bounds, counts = assessed$counts,
    c0 = .05, c1 = .80, confidence = .95,
    requested_trials = nrow(records), completed_trials = sum(records$status == "completed"),
    formal_trial_executions = sum(records$status %in% c("completed", "failed")),
    failed_trials = sum(records$status == "failed"),
    pending_trials = sum(!records$status %in% c("completed", "failed")),
    validation_data_used_for_calibration = FALSE, summary_tables = summary,
    interpretation = "Independent fixed-rule reference-scenario evaluation; no re-selection, parameter revision or outcome-triggered extra runs.")
}

.independent_validation_outputs <- function(plan, path, execution_complete) {
  folder <- file.path(path, "trials")
  batch <- if (file.exists(file.path(folder, "checkpoint.rds"))) read_trial_batch(folder) else NULL
  if (!is.null(batch) && !identical(batch$batch$batch_signature, plan$batch$batch_signature)) {
    stop("Validation checkpoint belongs to a different frozen plan.", call. = FALSE)
  }
  records <- if (is.null(batch)) .batch4_blank_records(plan$batch) else batch$records
  timings <- if (is.null(batch)) .batch4_empty_timing() else batch$timings
  assessed <- .assess_independent_validation(records, plan, execution_complete)
  .batch4_csv(records, file.path(path, "trial_records.csv"))
  .batch4_csv(timings, file.path(path, "stage_timings.csv"))
  for (name in names(assessed$summary_tables)) {
    .batch4_csv(assessed$summary_tables[[name]], file.path(path, paste0("summary_", name, ".csv")))
  }
  .batch4_csv(summarize_pilot_runtime(timings, records), file.path(path, "runtime_summary.csv"))
  .production_validation_json(assessed, file.path(path, "classification.json"))
  status <- assessed[setdiff(names(assessed), c("summary_tables", "CP_bounds", "counts"))]
  .production_validation_json(status, file.path(path, "validation_status.json"))
  list(plan = plan, records = records, timings = timings,
    classification = assessed, status = status, batch = batch, output_dir = path)
}

# Purpose: execute/resume a sealed formal plan using the existing repeat engine.
# Input: validated plan/new directory. Output: artifacts and fixed-rule result.
# Public callers have no test-runner/override argument; errors are rethrown after
# partial diagnostics. No outcome can trigger another search or more trials.
.run_validation_dispatch <- function(plan, output_dir, resume = FALSE, progress = NULL) {
  .validate_independent_validation_plan(plan)
  if (!is.logical(resume) || length(resume) != 1L || is.na(resume) ||
      (!is.null(progress) && !is.function(progress))) {
    stop("Invalid independent-validation run/resume/progress controls.", call. = FALSE)
  }
  path <- .complete_audit_directory(output_dir, must_be_new = !resume)
  if (!identical(path, plan$output_dir)) {
    stop("Validation output directory differs from its frozen plan.", call. = FALSE)
  }
  if (resume) {
    stored <- file.path(path, "validation_plan.rds")
    if (!file.exists(stored) || !identical(readRDS(stored), plan)) {
      stop("Resume requires exactly the original independent-validation plan.", call. = FALSE)
    }
  } else {
    if (!dir.create(path, recursive = TRUE)) stop("Cannot create independent-validation directory.", call. = FALSE)
    .batch4_rds(plan, file.path(path, "validation_plan.rds"))
    .batch4_rds(plan$frozen_bundle, file.path(path, "frozen_design.rds"))
    .batch4_rds(plan$calibration_evidence, file.path(path, "calibration_evidence.rds"))
    .production_validation_json(plan[c("schema", "mode", "validation_id", "calibration_id",
      "frozen_design_id", "evidence_signature", "budget", "output_dir", "master_seed", "source_fingerprints",
      "runtime_environment", "prior_rng_sources", "prior_rng_state_count", "rng_scheme",
      "capacity_M", "validation_plan_signature", "test_only")], file.path(path, "validation_plan.json"))
    .batch4_csv(plan$rng_schedule, file.path(path, "rng_schedule.csv"))
    .production_validation_json(plan$scenarios, file.path(path, "scenario_truth.json"))
  }
  tryCatch({
    folder <- file.path(path, "trials")
    result <- run_trial_batch(plan$batch, folder, resume = resume && dir.exists(folder), progress = progress)
    write_trial_batch_tables(result)
    .independent_validation_outputs(plan, path, TRUE)
  }, error = function(error) {
    partial_error <- NULL
    partial <- tryCatch(.independent_validation_outputs(plan, path, FALSE),
      error = function(e) { partial_error <<- conditionMessage(e); NULL })
    attempts <- list.files(path, pattern = "^validation_failure_[0-9]+\\.rds$")
    .batch4_rds(list(error_class = class(error), message = conditionMessage(error),
      validation_plan_signature = plan$validation_plan_signature,
      partial_output_error = partial_error,
      partial_status = if (is.null(partial)) NULL else partial$status),
      file.path(path, sprintf("validation_failure_%03d.rds", length(attempts) + 1L)))
    stop(structure(list(message = paste0("Independent validation stopped: ", conditionMessage(error)),
      call = NULL, parent = error, output_dir = path),
      class = c("tsah_independent_validation_error", "error", "condition")))
  })
}

# Purpose: inspect an existing saved production result without new data or RNG.
read_independent_validation <- function(output_dir) {
  path <- .complete_audit_directory(output_dir, must_be_new = FALSE)
  plan <- readRDS(file.path(path, "validation_plan.rds"))
  .validate_independent_validation_plan(plan, verify_sources = FALSE)
  batch <- if (file.exists(file.path(path, "trials", "checkpoint.rds"))) {
    read_trial_batch(file.path(path, "trials"))
  } else NULL
  list(plan = plan, batch = batch,
    records = if (is.null(batch)) .batch4_blank_records(plan$batch) else batch$records,
    classification = jsonlite::read_json(file.path(path, "classification.json"), simplifyVector = TRUE),
    status = jsonlite::read_json(file.path(path, "validation_status.json"), simplifyVector = TRUE),
    output_dir = path)
}
