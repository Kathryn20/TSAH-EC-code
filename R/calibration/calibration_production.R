# Production-capable calibration orchestration; no invocation runs on source().
# Purpose: seal/execute a predeclared shortlist and publish recomputable evidence.
# Inputs: saved complete preparation, fixed downstream/scenarios, explicit budget.
# Outputs: search/evidence/selection/audit. Source: 3862145 Section 4.2, Supp S2.

prepare_hybrid_calibration <- function(preparation, design_spec, scenarios, budget,
    master_seed, calibration_id, mode, source_files = sort(tsah_source_files("production")),
    prior_rng_schedule_files = .production_prior_rng_paths(), unit_test = FALSE) {
  if (!is.logical(unit_test) || length(unit_test) != 1L || is.na(unit_test)) stop("unit_test must be explicit logical.")
  budget <- .production_budget(budget, identical(mode, "formal_calibration"), "calibration")
  .production_calibration_profile(preparation, budget, mode, unit_test)
  if (mode == "calibration_handoff_debug" && !unit_test &&
      (budget$R > 5L || budget$B != 50L || budget$B_boot != 100L)) stop("Batch7 handoff debug is capped at R5/B50/bootstrap100.")
  .batch4_string(calibration_id, "calibration_id")
  .simulation_count(master_seed, "master_seed", 1L)
  if (!is.list(scenarios) || !identical(names(scenarios), c("H0", "H1"))) stop("Supply exactly H0/H1 scenarios.")
  cfg <- preparation$config
  if (!identical(design_spec$manuscript_commit, cfg$manuscript_commit) ||
      design_spec$alpha_star != cfg$alpha_star) stop("Design and search source/nominal level disagree.")
  # Reject qualification mismatches before allocating streams or reservoirs.
  .production_kernel_design(design_spec, mode != "formal_calibration")
  for (id in names(scenarios)) {
    validate_simulation_scenario(scenarios[[id]])
    if (!identical(scenarios[[id]]$scenario_id, id) || scenarios[[id]]$p0 != cfg$p0 ||
        scenarios[[id]]$p1 != cfg$p1) stop("Reference scenario mismatch.")
  }
  fingerprints <- trial_batch_source_fingerprints(source_files)
  if (identical(mode, "formal_calibration")) {
    .production_require_source_coverage(fingerprints)
    .production_primary_downstream_profile(design_spec,scenarios)
  }
  prior <- .production_prior_states(prior_rng_schedule_files)
  rng <- if (length(preparation$shortlist_ids)) make_production_component_streams(
    master_seed, budget$R, "calibration", prior) else list(streams = list(), schedule = data.frame(), scheme = "no_shortlisted_trials")
  phase <- if (mode == "formal_calibration") "calibration" else "calibration_handoff_debug"
  if (nrow(rng$schedule)) rng$schedule$phase <- phase
  reservoirs <- list(); capacity <- max(cfg$candidates)
  if (length(preparation$shortlist_ids)) for (scenario in names(scenarios)) {
    reservoirs[[scenario]] <- setNames(lapply(seq_len(budget$R), function(rep) {
      make_stage2_reservoir(capacity, scenarios[[scenario]], rng$streams[[scenario]][[rep]])
    }), as.character(seq_len(budget$R)))
  }
  source_groups <- .validation_engine_source_paths()
  payload <- list(schema = "tsah_hybrid_calibration_search_v1", calibration_id = calibration_id,
    mode = mode, preparation = preparation, base_design_spec = design_spec, scenarios = scenarios,
    budget = budget, master_seed = as.integer(master_seed), source_fingerprints = fingerprints,
    engine_source_fingerprints = trial_batch_source_fingerprints(source_groups),
    orchestration_source_fingerprints = trial_batch_source_fingerprints(setdiff(source_files, source_groups)),
    runtime_environment = .batch4_environment(),
    prior_rng_sources = if (length(prior_rng_schedule_files)) trial_batch_source_fingerprints(prior_rng_schedule_files) else data.frame(path = character(), md5 = character()),
    prior_rng_state_count = length(prior), rng_schedule = rng$schedule,
    streams = rng$streams, shared_reservoirs = reservoirs, rng_scheme = rng$scheme,
    capacity_M = capacity, unit_test = unit_test, test_only = mode != "formal_calibration",
    search_complete_target = "prespecified_search")
  payload$search_signature <- .simulation_signature(payload)
  payload$batches <- list()
  profile <- if (unit_test) "unit_test_handoff" else if (payload$test_only) "handoff_debug" else "formal_calibration"
  for (id in preparation$shortlist_ids) {
    candidate <- preparation$candidates[[id]]
    design <- design_spec; design$planning_config <- candidate$target_rule$config
    namespace <- paste(calibration_id, id, sep = "__")
    context <- list(schema = "tsah_production_context_v1", purpose = "calibration",
      mode = mode, test_only = payload$test_only, task_namespace = namespace,
      calibration_id = calibration_id, candidate_id = id, search_signature = payload$search_signature,
      target_rule_id = candidate$target_rule$rule_id, budget = budget,
      source_fingerprints = fingerprints, streams = rng$streams, rng_schedule = rng$schedule,
      shared_reservoirs = reservoirs)
    reps <- paste(namespace, phase, c("H0", "H1"), profile, "00001", sep = "__")
    payload$batches[[id]] <- prepare_trial_batch(candidate$target_rule, design, scenarios,
      phase = phase, profiles = data.frame(profile_id = profile, R = budget$R,
        B = budget$B, B_boot = budget$B_boot), master_seed = master_seed,
      representative_tasks = if (unit_test) character() else reps,
      source_files = source_files, production_context = context)
  }
  payload$integrity_signature <- .simulation_signature(payload)
  .validate_production_calibration_search(payload)
  payload
}

.calibration_handoff_collect <- function(search, output_dir) {
  records <- timings <- batches <- list()
  for (id in names(search$batches)) {
    folder <- file.path(output_dir, "candidates", id)
    if (file.exists(file.path(folder, "checkpoint.rds"))) {
      result <- read_trial_batch(folder)
      if (!identical(result$batch, search$batches[[id]])) stop("Foreign candidate checkpoint.")
      records[[id]] <- result$records; timings[[id]] <- result$timings; batches[[id]] <- result
    } else records[[id]] <- .batch4_blank_records(search$batches[[id]])
  }
  all_records <- if (length(records)) do.call(rbind, records) else data.frame()
  rownames(all_records) <- NULL
  list(records = all_records,
    timings = if (length(timings)) do.call(rbind, timings) else .batch4_empty_timing(), batches = batches)
}

.calibration_handoff_write <- function(search, path, complete) {
  data <- .calibration_handoff_collect(search, path)
  evidence <- make_calibration_evidence(search, data$records, execution_complete = complete)
  .batch4_rds(evidence, file.path(path, "calibration_evidence.rds"))
  .batch4_csv(data$records, file.path(path, "trial_records.csv"))
  .batch4_csv(data$timings, file.path(path, "stage_timings.csv"))
  .batch4_atomic(file.path(path, "selection.json"), function(tmp) jsonlite::write_json(
    evidence$selection, tmp, pretty = TRUE, auto_unbox = TRUE, null = "null", na = "null", digits = 16))
  .batch4_csv(evidence$candidate_assessments, file.path(path, "candidate_assessments.csv"))
  .batch4_csv(evidence$ranking, file.path(path, "ranking.csv"))
  adapter <- adapt_calibration_evidence(evidence)
  .batch4_rds(adapter, file.path(path, "adapter_result.rds"))
  .batch4_atomic(file.path(path, "handoff_status.json"), function(tmp) jsonlite::write_json(
    list(calibration_id = search$calibration_id, mode = search$mode, status = evidence$status,
      selected_candidate_id = evidence$selection$selected_candidate_id, readiness = adapter$status,
      formal_calibration_trial_executions = if (search$test_only) 0L else sum(data$records$status %in% c("completed", "failed")),
      debug_trial_executions = if (search$test_only) sum(data$records$status %in% c("completed", "failed")) else 0L,
      formal_validation_trial_executions = 0L), tmp, pretty = TRUE, auto_unbox = TRUE,
    null = "null", na = "null", digits = 16))
  list(search = search, records = data$records, timings = data$timings,
    evidence = evidence, selection = evidence$selection, adapter = adapter,
    batches = data$batches, output_dir = path)
}

# Purpose: execute fixed search tasks; producer and adapter use all requested
# slots. Engineering errors write incomplete evidence then stop, never select.
run_hybrid_calibration <- function(search, output_dir, resume = FALSE, progress = NULL) {
  .validate_production_calibration_search(search)
  if (!is.logical(resume) || length(resume) != 1L || is.na(resume)) stop("Invalid resume flag.")
  if (isTRUE(search$unit_test)) stop("Public calibration dispatcher cannot execute unit fixtures.")
  path <- .complete_audit_directory(output_dir, must_be_new = !resume)
  if (resume) {
    if (!file.exists(file.path(path, "search_spec.rds")) ||
        !identical(readRDS(file.path(path, "search_spec.rds")), search)) stop("Resume requires the original sealed search.")
  } else {
    if (!dir.create(path, recursive = TRUE)) stop("Cannot create calibration output directory.")
    .batch4_rds(search, file.path(path, "search_spec.rds"))
    .batch4_csv(search$rng_schedule, file.path(path, "rng_schedule.csv"))
    .batch4_csv(search$preparation$candidate_table, file.path(path, "candidate_screen.csv"))
    .batch4_csv(search$preparation$aliases, file.path(path, "candidate_aliases.csv"))
  }
  tryCatch({
    for (id in names(search$batches)) {
      folder <- file.path(path, "candidates", id)
      run_trial_batch(search$batches[[id]], folder, resume = resume && dir.exists(folder), progress = progress)
    }
    .calibration_handoff_write(search, path, TRUE)
  }, error = function(error) {
    partial <- tryCatch(.calibration_handoff_write(search, path, FALSE), error = identity)
    .batch4_rds(list(message = conditionMessage(error), calibration_id = search$calibration_id,
      search_signature = search$search_signature,
      partial_output_error = if (inherits(partial, "error")) conditionMessage(partial) else NULL),
      file.path(path, paste0("failure_", format(Sys.time(), "%Y%m%dT%H%M%OS6", tz = "UTC"), ".rds")))
    stop(error)
  })
}
