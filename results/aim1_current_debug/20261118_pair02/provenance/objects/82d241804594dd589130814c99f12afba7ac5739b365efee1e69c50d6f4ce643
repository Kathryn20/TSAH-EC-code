# Shared serial execution engine; outer contexts own formal qualification.
# Source: manuscript 3862145 Sections 7.1/7.3 and Supplement S2/S3; budgets
# below are supplied explicitly by the caller, not chosen from trial outcomes.

.batch4_string <- function(x, name) {
  if (!is.character(x) || length(x) != 1L || is.na(x) ||
      !grepl("^[A-Za-z0-9][A-Za-z0-9_.-]*$", x)) {
    stop(name, " must be a nonempty safe identifier.", call. = FALSE)
  }
  x
}

# Purpose: record the exact source files that a batch is allowed to resume with.
# Input: explicit readable source paths. Output: sorted path/MD5 data frame.
trial_batch_source_fingerprints <- function(source_files =
    sort(tsah_source_files("simulation"))) {
  if (!is.character(source_files) || !length(source_files) || anyNA(source_files) ||
      anyDuplicated(source_files) || any(!file.exists(source_files)) ||
      any(dir.exists(source_files))) stop("Supply existing unique source files.", call. = FALSE)
  paths <- sort(normalizePath(source_files, winslash = "/", mustWork = TRUE))
  hashes <- unname(tools::md5sum(paths))
  if (anyNA(hashes)) stop("Cannot fingerprint batch source files.", call. = FALSE)
  data.frame(path = paths, md5 = hashes, stringsAsFactors = FALSE)
}

.batch4_environment <- function() {
  packages <- c("brglm2", "detectseparation", "jsonlite")
  versions <- vapply(packages, function(package) {
    if (requireNamespace(package, quietly = TRUE)) {
      as.character(utils::packageVersion(package))
    } else NA_character_
  }, character(1))
  list(R_version = as.character(getRversion()), platform = R.version$platform,
       package_versions = versions)
}

.batch4_atomic <- function(path, writer) {
  tmp <- tempfile(".batch4-write-", tmpdir = dirname(path))
  on.exit(unlink(tmp), add = TRUE)
  writer(tmp)
  if (!file.rename(tmp, path)) stop("Cannot atomically write ", path, call. = FALSE)
  invisible(path)
}

.batch4_rds <- function(x, path) {
  .batch4_atomic(path, function(tmp) saveRDS(x, tmp, version = 3L))
}

.batch4_csv <- function(x, path) {
  .batch4_atomic(path, function(tmp) utils::write.csv(x, tmp, row.names = FALSE, na = ""))
}

.batch4_json <- function(x, path) {
  .batch4_atomic(path, function(tmp) jsonlite::write_json(
    .complete_audit_json_safe(x), tmp, pretty = TRUE, auto_unbox = TRUE,
    na = "null", null = "null", digits = 16))
}

.batch4_empty_timing <- function() {
  data.frame(task_id = character(), phase = character(), scenario_id = character(),
    profile_id = character(), replicate_id = integer(), attempt_id = integer(), stage = character(),
    elapsed_sec = numeric(), user_sec = numeric(), system_sec = numeric(),
    stringsAsFactors = FALSE)
}

# Purpose: reserve disjoint component streams with an R-independent schedule.
# Inputs: master seed, workflow/runtime, H0/H1 and requested R.
# Output: list of 11 named streams per replicate and a reviewable schedule.
# Four fixed phase/scenario slots are interleaved; each replicate reserves 44
# whole RNG streams. Profiles intentionally reuse their replicate's streams.
make_trial_batch_streams <- function(master_seed, phase, scenario_id, R) {
  .simulation_count(master_seed, "master_seed", 1L)
  R <- .simulation_count(R, "R", 1L)
  if (!is.character(phase) || length(phase) != 1L || is.na(phase) ||
      !phase %in% c("workflow", "runtime") ||
      !is.character(scenario_id) || length(scenario_id) != 1L || is.na(scenario_id) ||
      !scenario_id %in% c("H0", "H1")) {
    stop("Pilot streams require workflow/runtime and H0/H1.", call. = FALSE)
  }
  original <- make_complete_trial_streams(master_seed)
  components <- names(original)
  slot <- match(paste(phase, scenario_id, sep = "::"),
    c("workflow::H0", "workflow::H1", "runtime::H0", "runtime::H1")) - 1L
  stride <- 4L * length(components)
  last <- stride * (as.double(R) - 1) + 4 * (length(components) - 1L) + slot
  if (last > .Machine$integer.max) stop("Requested stream schedule is too large.", call. = FALSE)
  state <- original[[1L]]
  streams <- vector("list", R)
  names(streams) <- as.character(seq_len(R))
  rows <- vector("list", R * length(components))
  wanted <- slot
  record_index <- 0L
  for (index in 0:as.integer(last)) {
    if (index == wanted) {
      record_index <- record_index + 1L
      rep_id <- ((record_index - 1L) %/% length(components)) + 1L
      component <- components[((record_index - 1L) %% length(components)) + 1L]
      streams[[rep_id]][[component]] <- state
      rows[[record_index]] <- data.frame(phase = phase, scenario_id = scenario_id,
        replicate_id = rep_id, component = component, stream_index = index,
        rng_state = paste(state, collapse = ":"), stringsAsFactors = FALSE)
      wanted <- wanted + 4L
    }
    if (index < last) state <- parallel::nextRNGStream(state)
  }
  list(streams = streams, schedule = do.call(rbind, rows),
       stride = stride, slot = slot)
}

# Purpose: bind one planning rule, fixed scenarios and finite pilot tasks before
# data generation. Inputs: existing design/scenarios, explicit profiles and seed.
# Output: integrity-sealed batch specification; no generated trial or rule search.
prepare_trial_batch <- function(target_rule, design_spec, scenarios, phase,
                                profiles, master_seed,
                                representative_tasks = character(),
                                source_files = sort(tsah_source_files("simulation")),
                                calibration_context = NULL, validation_context = NULL,
                                production_context = NULL) {
  if (!is.character(phase) || length(phase) != 1L || is.na(phase) ||
      !phase %in% c("workflow", "runtime", "calibration_debug", "validation_debug",
                    "calibration_handoff_debug", "calibration", "validation")) {
    stop("phase must be workflow/runtime/calibration_debug/validation_debug.", call. = FALSE)
  }
  if (sum(!vapply(list(calibration_context, validation_context, production_context),
                  is.null, logical(1))) > 1L) {
    stop("Calibration and validation contexts must be separate.", call. = FALSE)
  }
  if (identical(phase, "calibration_debug")) {
    required_context <- c("schema", "task_namespace", "streams", "rng_schedule",
      "shared_reservoirs", "search_signature", "candidate_id")
    .simulation_fields(calibration_context, required_context, "calibration_context")
    if (!identical(calibration_context$schema, "tsah_calibration_context_v1")) {
      stop("Unknown calibration debug context schema.", call. = FALSE)
    }
    for (name in c("task_namespace", "search_signature", "candidate_id")) {
      .batch4_string(calibration_context[[name]], name)
    }
    if (!identical(calibration_context$candidate_id, target_rule$rule_id)) {
      stop("Calibration candidate identity must match the supplied frozen rule.", call. = FALSE)
    }
  } else if (!is.null(calibration_context)) {
    stop("Historical workflow/runtime phases cannot accept calibration context.", call. = FALSE)
  }
  if (identical(phase, "validation_debug")) {
    required_context <- c("schema", "task_namespace", "streams", "rng_schedule",
      "shared_reservoirs", "frozen_design_id", "validation_id",
      "validation_plan_signature", "target_rule_id")
    .simulation_fields(validation_context, required_context, "validation_context")
    if (!identical(validation_context$schema, "tsah_validation_context_v1")) {
      stop("Unknown validation debug context schema.", call. = FALSE)
    }
    for (name in c("task_namespace", "frozen_design_id", "validation_id",
                   "validation_plan_signature", "target_rule_id")) {
      .batch4_string(validation_context[[name]], name)
    }
    if (!identical(validation_context$target_rule_id, target_rule$rule_id)) {
      stop("Validation context does not bind the supplied frozen planning map.", call. = FALSE)
    }
  } else if (!is.null(validation_context)) {
    stop("Only validation_debug accepts a validation context.", call. = FALSE)
  }
  if (!is.null(production_context)) {
    if (!exists(".production_validate_context", mode = "function")) stop("Load the production runtime contract first.")
    .production_validate_context(production_context, phase, target_rule)
  } else if (phase %in% c("calibration_handoff_debug", "calibration", "validation")) {
    stop("Production phases require a bound execution context.")
  }
  # Shared transport only; production identity is a separate explicit contract.
  provided_context <- if (!is.null(production_context)) production_context else if (!is.null(validation_context)) {
    validation_context
  } else calibration_context
  .simulation_fields(scenarios, names(scenarios), "scenarios")
  if (!length(scenarios) || !all(names(scenarios) %in% c("H0", "H1"))) {
    stop("Supply explicitly prepared H0/H1 scenarios.", call. = FALSE)
  }
  scenarios <- scenarios[sort(names(scenarios))]
  if (!is.data.frame(profiles) || !identical(names(profiles), c("profile_id", "R", "B", "B_boot")) ||
      !nrow(profiles) || !is.character(profiles$profile_id) || anyDuplicated(profiles$profile_id)) {
    stop("profiles requires unique profile_id,R,B,B_boot columns.", call. = FALSE)
  }
  for (i in seq_len(nrow(profiles))) {
    .batch4_string(profiles$profile_id[i], "profile_id")
    for (name in c("R", "B", "B_boot")) {
      profiles[[name]][i] <- .simulation_count(profiles[[name]][i], name,
                                               if (name == "B_boot") 2L else 1L)
    }
  }
  .simulation_count(master_seed, "master_seed", 1L)
  tasks <- list(); streams <- list(); schedule <- list()
  for (scenario_id in names(scenarios)) {
    scenario <- scenarios[[scenario_id]]
    validate_simulation_scenario(scenario)
    if (!identical(scenario$scenario_id, scenario_id)) stop("Scenario key disagrees with its ID.", call. = FALSE)
    if (is.null(provided_context)) {
      rng <- make_trial_batch_streams(master_seed, phase, scenario_id, max(profiles$R))
    } else {
      common <- provided_context$streams[[scenario_id]]
      reservoirs <- provided_context$shared_reservoirs[[scenario_id]]
      if (!is.list(common) || !identical(names(common), as.character(seq_len(max(profiles$R)))) ||
          !is.list(reservoirs) || !identical(names(reservoirs), names(common))) {
        stop("Explicit debug streams/reservoirs must cover every requested replicate.", call. = FALSE)
      }
      for (rep_id in names(common)) {
        .validate_complete_trial_component_streams(common[[rep_id]])
        validate_stage2_reservoir(reservoirs[[rep_id]], scenario, common[[rep_id]])
      }
      explicit_schedule <- provided_context$rng_schedule
      if (!is.data.frame(explicit_schedule) ||
          !all(c("scenario_id", "replicate_id", "component", "rng_state") %in% names(explicit_schedule)) ||
          anyNA(explicit_schedule[c("scenario_id", "replicate_id", "component", "rng_state")]) ||
          any(!explicit_schedule$scenario_id %in% names(scenarios))) {
        stop("Explicit debug context requires its RNG schedule.", call. = FALSE)
      }
      expected_schedule <- do.call(rbind, lapply(names(common), function(rep_id) {
        data.frame(replicate_id = as.integer(rep_id), component = names(common[[rep_id]]),
          rng_state = vapply(common[[rep_id]], paste, character(1), collapse = ":"),
          stringsAsFactors = FALSE)
      }))
      actual_schedule <- explicit_schedule[explicit_schedule$scenario_id == scenario_id,
        c("replicate_id", "component", "rng_state"), drop = FALSE]
      key <- function(x) paste(x$replicate_id, x$component, sep = "::")
      index <- match(key(expected_schedule), key(actual_schedule))
      if (nrow(actual_schedule) != nrow(expected_schedule) ||
          anyDuplicated(key(actual_schedule)) || anyNA(index) ||
          !identical(actual_schedule$rng_state[index], expected_schedule$rng_state)) {
        stop("Debug audit schedule disagrees with actual component streams.", call. = FALSE)
      }
      if (identical(phase, "validation_debug") &&
          (!"phase" %in% names(explicit_schedule) ||
           anyNA(explicit_schedule$phase) || any(explicit_schedule$phase != "validation_debug"))) {
        stop("Validation streams require their own correctly labelled namespace.", call. = FALSE)
      }
      rng <- list(streams = common,
        schedule = explicit_schedule[explicit_schedule$scenario_id == scenario_id, , drop = FALSE])
    }
    streams[[scenario_id]] <- rng$streams
    schedule[[scenario_id]] <- rng$schedule
    for (p in seq_len(nrow(profiles))) {
      profile <- profiles[p, , drop = FALSE]
      run <- list(seed = master_seed, B = profile$B, B_boot = profile$B_boot,
        mode = "single_complete_trial_debug", test_only = TRUE, not_calibrated = TRUE)
      kernel_design <- if (is.null(production_context)) design_spec else
        .production_kernel_design(design_spec, production_context$test_only)
      validate_complete_trial_inputs(target_rule, kernel_design, scenario, run)
      for (rep_id in seq_len(profile$R)) {
        task_id <- paste(phase, scenario_id, profile$profile_id, sprintf("%05d", rep_id), sep = "__")
        if (!is.null(provided_context)) {
          task_id <- paste(provided_context$task_namespace, task_id, sep = "__")
        }
        tasks[[length(tasks) + 1L]] <- data.frame(task_id = task_id, phase = phase,
          scenario_id = scenario_id, profile_id = profile$profile_id,
          replicate_id = rep_id, B = profile$B, B_boot = profile$B_boot,
          master_seed = as.integer(master_seed), rule_id = target_rule$rule_id,
          stringsAsFactors = FALSE)
      }
    }
  }
  tasks <- do.call(rbind, tasks)
  rownames(tasks) <- NULL
  if (!is.null(calibration_context)) {
    tasks$candidate_id <- calibration_context$candidate_id
    tasks$search_signature <- calibration_context$search_signature
  }
  if (!is.null(validation_context)) {
    tasks$frozen_design_id <- validation_context$frozen_design_id
    tasks$validation_id <- validation_context$validation_id
    tasks$validation_plan_signature <- validation_context$validation_plan_signature
  }
  if (!is.null(production_context)) {
    for (name in intersect(c("calibration_id", "candidate_id", "search_signature",
        "frozen_design_id", "validation_id", "validation_plan_signature", "evidence_signature"),
        names(production_context))) tasks[[name]] <- production_context[[name]]
  }
  if (!is.character(representative_tasks) || anyNA(representative_tasks) ||
      anyDuplicated(representative_tasks) || any(!representative_tasks %in% tasks$task_id)) {
    stop("representative_tasks must be unique, predeclared task IDs.", call. = FALSE)
  }
  out <- list(schema = "tsah_ec_pilot_batch_v1", phase = phase,
    master_seed = as.integer(master_seed), target_rule = target_rule,
    design_spec = design_spec, scenarios = scenarios, profiles = profiles,
    tasks = tasks, streams = streams, rng_schedule = do.call(rbind, schedule),
    representative_tasks = representative_tasks,
    source_fingerprints = trial_batch_source_fingerprints(source_files),
    runtime_environment = .batch4_environment(),
    execution = "serial", test_only = TRUE, calibration_status = "not_calibrated",
    validation_status = "not_performed",
    rng_scheme = "fixed_four_slots_44_whole_streams_per_replicate_profiles_paired_v1")
  if (!is.null(calibration_context)) {
    out$calibration_context <- calibration_context
    out$rng_scheme <- "explicit_calibration_debug_common_components_and_reservoirs_v1"
  }
  if (!is.null(validation_context)) {
    out$validation_context <- validation_context
    out$rng_scheme <- "explicit_independent_validation_debug_components_v1"
  }
  if (!is.null(production_context)) {
    out$production_context <- production_context
    out$test_only <- production_context$test_only
    out$calibration_status <- if (production_context$purpose == "validation") "calibrated" else "not_calibrated"
    out$rng_scheme <- "explicit_bound_production_components_v1"
  }
  out$batch_signature <- .simulation_signature(out)
  out
}

.batch4_validate <- function(batch, verify_sources = TRUE) {
  if (!is.list(batch) || !identical(batch$schema, "tsah_ec_pilot_batch_v1") ||
      !is.character(batch$batch_signature) || length(batch$batch_signature) != 1L ||
      !identical(batch$batch_signature,
        .simulation_signature(batch[setdiff(names(batch), "batch_signature")]))) {
    stop("Batch specification changed after preparation.", call. = FALSE)
  }
  if (verify_sources && !identical(batch$source_fingerprints,
      trial_batch_source_fingerprints(batch$source_fingerprints$path))) {
    stop("Batch source files changed; refusing to run/resume this batch.", call. = FALSE)
  }
  if (verify_sources && !identical(batch$runtime_environment, .batch4_environment())) {
    stop("R/platform/package versions changed; refusing to run/resume this batch.", call. = FALSE)
  }
  invisible(TRUE)
}

.batch4_blank_records <- function(batch) {
  records <- batch$tasks
  records$status <- "not_started"
  numeric_fields <- c("seed", "x", "M", "n_s", "n_e", "n_cc", "n_cc_plan", "n_cc_final",
    "n_new", "n_locked_ec", "ess_plan", "ess_op", "ess_final", "estimate", "se", "ci_lower",
    "ci_upper", "ci_level", "p_one_sided", "phi2", "phi_pos", "stage1_positive", "stage2_positive", "true_ate")
  for (name in numeric_fields) records[[name]] <- NA_real_
  for (name in c("stage2_started", "ec_eligible", "ci_available", "test_mode")) records[[name]] <- NA
  for (name in c("path", "analysis_status", "fallback_reason", "target_status", "stage1_generation",
                 "manuscript_commit", "error_message")) records[[name]] <- NA_character_
  records$decision_status <- "unknown"
  records$test_only <- TRUE
  records$not_calibrated <- TRUE
  records$calibration_status <- "not_calibrated"
  records$validation_status <- "not_performed"
  if (!is.null(batch$production_context)) {
    records$test_only <- batch$production_context$test_only
    records$calibration_status <- batch$calibration_status
    records$not_calibrated <- batch$production_context$purpose != "validation"
    for (name in c("execution_origin", "execution_context_signature", "kernel_record_signature",
                   "kernel_run_type")) records[[name]] <- NA_character_
  }
  records
}

.batch4_put_record <- function(records, i, record, status) {
  for (name in intersect(names(records), names(record))) {
    if (length(record[[name]]) != 1L || !is.atomic(record[[name]])) {
      stop("Trial record field is not scalar: ", name, call. = FALSE)
    }
    if (name %in% c("task_id", "phase", "scenario_id", "profile_id", "replicate_id",
        "B", "B_boot", "master_seed", "rule_id", "status", "candidate_id", "search_signature",
        "frozen_design_id", "validation_id", "validation_plan_signature", "calibration_id",
        "evidence_signature")) next
    records[[name]][i] <- record[[name]]
  }
  records$status[i] <- status
  records
}

.batch4_time_rows <- function(task, stage, elapsed, user = NA_real_, system = NA_real_) {
  data.frame(task_id = task$task_id, phase = task$phase, scenario_id = task$scenario_id,
    profile_id = task$profile_id, replicate_id = task$replicate_id,
    attempt_id = if (is.null(task$attempt_id)) 1L else task$attempt_id,
    stage = stage, elapsed_sec = as.numeric(elapsed), user_sec = as.numeric(user),
    system_sec = as.numeric(system), stringsAsFactors = FALSE)
}

.batch4_runtime_evidence <- function(result) {
  events <- result$audit$events
  firth <- vapply(events, function(event) {
    identical(event$event, "source_fit_attempt") && identical(event$details$method, "firth")
  }, logical(1))
  draws <- result$plan$draws
  boot <- result$analysis$bootstrap
  count_boot <- function(branch) if (is.null(boot)) 0L else sum(boot$branch == branch)
  list(prediction_rows = if (is.null(draws)) 0L else nrow(draws),
    prediction_generated = if (is.null(draws)) 0L else sum(draws$state != "not_generated"),
    prediction_available = if (is.null(draws)) 0L else sum(draws$available),
    bootstrap_hybrid_attempted = count_boot("hybrid"),
    bootstrap_cc_attempted = count_boot("cc_only"),
    bootstrap_valid = if (is.null(boot)) 0L else sum(boot$valid),
    firth_attempts = sum(firth),
    firth_accepted = sum(vapply(events[firth], function(event) isTRUE(event$details$accepted), logical(1))),
    stage1_hash = .simulation_signature(result$data$stage1),
    gate_target_hash = .simulation_signature(list(result$gate, result$target)),
    baseline_hash = .simulation_signature(list(result$data$historical, result$data$trial_candidates)),
    # Hash scientific payloads, omitting model formula environments. Exact
    # fitted objects remain in representative full audits; serialization of
    # environments is not a valid common-random-number comparison.
    planning_hash = .simulation_signature(if (is.null(result$plan)) NULL else
      result$plan[setdiff(names(result$plan), "fit")]),
    implementation_hash = .simulation_signature(if (is.null(result$implementation)) NULL else
      list(trial = result$implementation$trial, locked_ec = result$implementation$locked_ec,
        allocation = result$implementation$allocation, ec_eligible = result$implementation$ec_eligible,
        operation = result$implementation$operation[setdiff(names(result$implementation$operation), "fit")])),
    outcomes_hash = .simulation_signature(result$outcomes))
}

.batch4_manifest_save <- function(manifest, path) {
  .batch4_rds(manifest, file.path(path, "checkpoint.rds"))
  .batch4_csv(manifest$records, file.path(path, "trial_records.csv"))
  .batch4_csv(manifest$timings, file.path(path, "stage_timings.csv"))
  .batch4_json(manifest[c("schema", "batch_signature", "status", "started_utc", "updated_utc",
                         "attempts", "checkpoint_hashes")], file.path(path, "manifest.json"))
  invisible(TRUE)
}

.batch4_validate_checkpoint <- function(x, batch, task_id) {
  if (!is.list(x) || !identical(x$batch_signature, batch$batch_signature) ||
      !identical(x$task_id, task_id) || !identical(x$status, "completed") ||
      !is.list(x$record) || !is.numeric(x$record$phi_pos) ||
      length(x$record$phi_pos) != 1L || is.na(x$record$phi_pos) ||
      !x$record$phi_pos %in% c(0, 1)) {
    stop("Invalid or foreign completed trial checkpoint: ", task_id, call. = FALSE)
  }
  task <- batch$tasks[batch$tasks$task_id == task_id, , drop = FALSE]
  expected <- batch$streams[[task$scenario_id]][[as.character(task$replicate_id)]]
  if (!identical(x$streams, expected)) stop("Trial checkpoint RNG states changed.", call. = FALSE)
  invisible(TRUE)
}

# Purpose: run fixed pilot tasks serially, checkpoint once per task, and stop on
# engineering errors. Inputs: sealed batch/new directory or explicit resume.
# Output: all-requested records, stage timings and manifest. The optional fake
# test runner is restricted to explicitly marked test-only unit-test batches.
run_trial_batch <- function(batch, output_dir, resume = FALSE, progress = NULL,
                             test_runner = NULL) {
  .batch4_validate(batch)
  # The validated batch context is immutable throughout this invocation.
  # Hash its shared reservoir bank once, retaining the original signature value.
  execution_context_signature <- if (is.null(batch$production_context)) NULL else {
    .simulation_signature(batch$production_context)
  }
  if (!is.logical(resume) || length(resume) != 1L || is.na(resume) ||
      (!is.null(progress) && !is.function(progress))) stop("Invalid resume/progress control.", call. = FALSE)
  if (!is.null(test_runner) && (!is.function(test_runner) ||
      !all(startsWith(batch$tasks$profile_id, "unit_test")) ||
      (!is.null(batch$production_context) && !isTRUE(batch$production_context$test_only)))) {
    stop("Injected test runners require unit_test profile IDs.", call. = FALSE)
  }
  runner <- if (!is.null(test_runner)) test_runner else if (!is.null(batch$production_context)) {
    simulate_production_trial
  } else simulate_complete_trial
  if (!requireNamespace("jsonlite", quietly = TRUE)) stop("jsonlite is required.", call. = FALSE)
  path <- .complete_audit_directory(output_dir, must_be_new = !resume)
  if (resume) {
    if (!file.exists(file.path(path, "batch_spec.rds")) || !file.exists(file.path(path, "checkpoint.rds"))) {
      stop("Resume requires an existing batch specification and checkpoint.", call. = FALSE)
    }
    stored <- readRDS(file.path(path, "batch_spec.rds"))
    if (!identical(stored, batch)) stop("Resume batch/config/source/budgets do not match.", call. = FALSE)
    manifest <- readRDS(file.path(path, "checkpoint.rds"))
    if (!identical(manifest$batch_signature, batch$batch_signature) ||
        !identical(manifest$records$task_id, batch$tasks$task_id) ||
        anyDuplicated(manifest$records$task_id) ||
        !all(manifest$records$status %in% c("not_started", "failed", "completed"))) {
      stop("Resume manifest has foreign, duplicate or invalid tasks.", call. = FALSE)
    }
  } else {
    if (!dir.create(path, recursive = TRUE, showWarnings = FALSE)) stop("Cannot create new batch directory.", call. = FALSE)
    for (subdir in c("trials", "failures", "representative_audits")) dir.create(file.path(path, subdir))
    .batch4_rds(batch, file.path(path, "batch_spec.rds"))
    .batch4_json(batch[c("schema", "phase", "master_seed", "profiles", "representative_tasks",
                        "source_fingerprints", "runtime_environment", "batch_signature", "rng_scheme", "calibration_status",
                        "validation_status")], file.path(path, "batch_spec.json"))
    .batch4_csv(batch$rng_schedule, file.path(path, "rng_schedule.csv"))
    manifest <- list(schema = "tsah_ec_pilot_checkpoint_v1", batch_signature = batch$batch_signature,
      status = "not_started", records = .batch4_blank_records(batch), timings = .batch4_empty_timing(),
      runtime = list(), attempts = setNames(integer(nrow(batch$tasks)), batch$tasks$task_id),
      checkpoint_hashes = setNames(rep(NA_character_, nrow(batch$tasks)), batch$tasks$task_id),
      started_utc = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"), updated_utc = NA_character_)
    .batch4_manifest_save(manifest, path)
  }
  # A checkpoint written before an interruption but not yet referenced by the
  # manifest is adopted, rather than rerun. Every referenced file is checked.
  for (i in seq_len(nrow(batch$tasks))) {
    id <- batch$tasks$task_id[i]
    checkpoint <- file.path(path, "trials", paste0(id, ".rds"))
    if (file.exists(checkpoint)) {
      saved <- readRDS(checkpoint)
      .batch4_validate_checkpoint(saved, batch, id)
      hash <- unname(tools::md5sum(checkpoint))
      if (!is.na(manifest$checkpoint_hashes[[id]]) &&
          !identical(manifest$checkpoint_hashes[[id]], hash)) {
        stop("Completed checkpoint bytes changed: ", id, call. = FALSE)
      }
      if (manifest$records$status[i] != "completed") {
        manifest$records <- .batch4_put_record(manifest$records, i, saved$record, "completed")
        keep <- manifest$timings$task_id != id | manifest$timings$stage == "trial_failed_attempt"
        manifest$timings <- rbind(manifest$timings[keep, , drop = FALSE], saved$timings)
        manifest$runtime[[id]] <- saved$runtime
      }
      manifest$checkpoint_hashes[[id]] <- hash
    } else if (manifest$records$status[i] == "completed") {
      stop("Completed task checkpoint is missing: ", id, call. = FALSE)
    }
  }
  manifest$status <- "running"
  .batch4_manifest_save(manifest, path)
  for (i in seq_len(nrow(batch$tasks))) {
    if (manifest$records$status[i] == "completed") next
    task <- batch$tasks[i, , drop = FALSE]
    id <- task$task_id
    manifest$attempts[[id]] <- manifest$attempts[[id]] + 1L
    task$attempt_id <- manifest$attempts[[id]]
    # Reserve the attempt durably before running it. An interruption must not
    # reuse an existing failure/audit attempt name on the next resume.
    .batch4_manifest_save(manifest, path)
    streams <- batch$streams[[task$scenario_id]][[as.character(task$replicate_id)]]
    run <- list(seed = batch$master_seed, B = task$B, B_boot = task$B_boot,
      mode = "single_complete_trial_debug", test_only = TRUE, not_calibrated = TRUE,
      batch_phase = task$phase, profile_id = task$profile_id, replicate_id = task$replicate_id,
      task_id = id, batch_signature = batch$batch_signature,
      rng_source = "explicit_component_stream_schedule",
      execution_source_fingerprints = batch$source_fingerprints,
      execution_runtime_environment = batch$runtime_environment)
    if (!is.null(batch$calibration_context)) {
      run$search_signature <- batch$calibration_context$search_signature
      run$candidate_id <- batch$calibration_context$candidate_id
    }
    if (!is.null(batch$validation_context)) {
      run$frozen_design_id <- batch$validation_context$frozen_design_id
      run$validation_id <- batch$validation_context$validation_id
      run$validation_plan_signature <- batch$validation_context$validation_plan_signature
    }
    if (!is.null(batch$production_context)) {
      # Per-trial specs retain small provenance, not every trial's reservoir.
      run$production_execution_context <- batch$production_context[setdiff(
        names(batch$production_context), c("streams", "rng_schedule", "shared_reservoirs"))]
      run$production_execution_context$execution_context_signature <- execution_context_signature
      run$mode <- batch$production_context$mode
      run$test_only <- batch$production_context$test_only
    }
    result <- NULL
    started <- proc.time()
    attempt <- tryCatch({
      run_context <- if (!is.null(batch$production_context)) batch$production_context else if (!is.null(batch$validation_context)) {
        batch$validation_context
      } else batch$calibration_context
      if (is.null(run_context)) {
        result <- runner(batch$target_rule, batch$design_spec, batch$scenarios[[task$scenario_id]],
          run, failure_dir = file.path(path, "failures", id), component_streams = streams)
      } else {
        result <- runner(batch$target_rule, batch$design_spec, batch$scenarios[[task$scenario_id]],
          run, failure_dir = file.path(path, "failures", id), component_streams = streams,
          stage2_reservoir = run_context$shared_reservoirs[[task$scenario_id]][[as.character(task$replicate_id)]])
      }
      elapsed <- proc.time() - started
      if (!is.list(result) || !identical(result$run_status, "completed") ||
          !is.list(result$record) || !is.numeric(result$record$phi_pos) ||
          length(result$record$phi_pos) != 1L || is.na(result$record$phi_pos) ||
          !result$record$phi_pos %in% c(0, 1) ||
          !identical(result$streams, streams)) stop("Trial runner returned an invalid result or different RNG streams.", call. = FALSE)
      times <- .batch4_time_rows(task, "trial_total", elapsed[["elapsed"]],
                                 elapsed[["user.self"]], elapsed[["sys.self"]])
      if (length(result$timings)) {
        times <- rbind(times, .batch4_time_rows(task, names(result$timings), result$timings))
      }
      io <- proc.time()[["elapsed"]]
      if (id %in% batch$representative_tasks) {
        audit_path <- file.path(path, "representative_audits", id)
        # Existing representative packets are preserved after an interrupted
        # write. A retry obtains an explicitly numbered, entirely new packet.
        if (dir.exists(audit_path)) audit_path <- paste0(audit_path, "__attempt", manifest$attempts[[id]])
        audit_view <- result
        if (!is.null(result$production_execution)) {
          # The legacy writer validates its original schema. Preserve that view
          # exactly, and attach outer runtime evidence as separate artifacts.
          audit_view <- .production_kernel_audit_view(result)
        }
        write_complete_trial_audit(audit_view, audit_path)
        if (!is.null(result$production_execution)) {
          .batch4_rds(result$production_execution, file.path(audit_path, "production_execution.rds"))
          .batch4_rds(result$kernel_record, file.path(audit_path, "legacy_kernel_record.rds"))
          .batch4_rds(result$record, file.path(audit_path, "production_record.rds"))
          .batch4_rds(result$run_spec, file.path(audit_path, "production_run_spec.rds"))
          .batch4_rds(result$design_spec, file.path(audit_path, "production_design_spec.rds"))
          .batch4_rds(result$kernel_design_spec, file.path(audit_path, "kernel_design_spec.rds"))
          extra <- file.path(audit_path,c("production_execution.rds","legacy_kernel_record.rds",
            "production_record.rds","production_run_spec.rds",
            "production_design_spec.rds","kernel_design_spec.rds"))
          .batch4_csv(data.frame(file=basename(extra),md5=unname(tools::md5sum(extra)),
            bytes=as.numeric(file.info(extra)$size)), file.path(audit_path,"production_artifact_manifest.csv"))
        }
      }
      times <- rbind(times, .batch4_time_rows(task, "representative_audit_io",
                                             proc.time()[["elapsed"]] - io))
      runtime <- .batch4_runtime_evidence(result)
      saved <- list(schema = "tsah_ec_pilot_trial_v1", batch_signature = batch$batch_signature,
        task_id = id, task = task, status = "completed", record = result$record,
        streams = streams, run_spec = run, timings = times, runtime = runtime)
      if (!is.null(result$production_execution)) {
        saved$production_execution <- result$production_execution
        saved$kernel_record <- result$kernel_record
      }
      io <- proc.time()[["elapsed"]]
      checkpoint <- file.path(path, "trials", paste0(id, ".rds"))
      .batch4_rds(saved, checkpoint)
      times <- rbind(times, .batch4_time_rows(task, "trial_checkpoint_io",
                                             proc.time()[["elapsed"]] - io))
      # The compact checkpoint contains scientific stage timings; its own
      # persistence overhead is recorded in the manifest, avoiding recursion.
      manifest$records <- .batch4_put_record(manifest$records, i, result$record, "completed")
      manifest$records$error_message[i] <- NA_character_
      keep <- manifest$timings$task_id != id | manifest$timings$stage == "trial_failed_attempt"
      manifest$timings <- rbind(manifest$timings[keep, , drop = FALSE], times)
      manifest$runtime[[id]] <- runtime
      manifest$checkpoint_hashes[[id]] <- unname(tools::md5sum(checkpoint))
      manifest$updated_utc <- format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
      .batch4_manifest_save(manifest, path)
      TRUE
    }, error = function(error) error)
    if (inherits(attempt, "error")) {
      elapsed <- proc.time() - started
      manifest$timings <- rbind(manifest$timings,
        .batch4_time_rows(task, "trial_failed_attempt", elapsed[["elapsed"]],
          elapsed[["user.self"]], elapsed[["sys.self"]]))
      manifest$records$status[i] <- "failed"
      manifest$records$error_message[i] <- conditionMessage(attempt)
      manifest$status <- "failed"
      manifest$updated_utc <- format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
      failure <- list(error_class = class(attempt), message = conditionMessage(attempt),
        task = task, run_spec = run, streams = streams, batch_signature = batch$batch_signature,
        completed_result = result, manifest_records = manifest$records)
      failure_path <- file.path(path, "failures", paste0(id, "__attempt", manifest$attempts[[id]], ".rds"))
      .batch4_rds(failure, failure_path)
      .batch4_manifest_save(manifest, path)
      stop(structure(list(message = paste0("Pilot stopped at ", id, ": ", conditionMessage(attempt)),
        call = NULL, task_id = id, output_dir = path, parent = attempt),
        class = c("tsah_pilot_execution_error", "error", "condition")))
    }
    if (!is.null(progress)) {
      callback <- tryCatch({ progress(manifest$records, task); NULL }, error = identity)
      if (inherits(callback, "error")) {
        # Scientific completion remains known; a reporting failure cannot turn
        # that trial into a negative decision or erase its checkpoint.
        manifest$status <- "failed"
        manifest$updated_utc <- format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
        .batch4_rds(list(stage = "progress_callback", error_class = class(callback),
          message = conditionMessage(callback), task = task, streams = streams),
          file.path(path, "failures", paste0(id, "__progress_callback.rds")))
        .batch4_manifest_save(manifest, path)
        stop(structure(list(message = paste0("Pilot progress callback stopped after ", id,
          ": ", conditionMessage(callback)), call = NULL, parent = callback,
          task_id = id, output_dir = path),
          class = c("tsah_pilot_execution_error", "error", "condition")))
      }
    }
  }
  manifest$status <- "completed"
  manifest$updated_utc <- format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
  .batch4_manifest_save(manifest, path)
  list(records = manifest$records, timings = manifest$timings, manifest = manifest,
       batch = batch, output_dir = path)
}

# Purpose: inspect a completed or interrupted batch without rerunning trials.
# Input: existing output directory. Output: the same all-requested result view.
read_trial_batch <- function(output_dir) {
  path <- .complete_audit_directory(output_dir, must_be_new = FALSE)
  batch <- readRDS(file.path(path, "batch_spec.rds"))
  .batch4_validate(batch, verify_sources = FALSE)
  manifest <- readRDS(file.path(path, "checkpoint.rds"))
  if (!identical(manifest$batch_signature, batch$batch_signature) ||
      !identical(manifest$records$task_id, batch$tasks$task_id)) stop("Invalid batch checkpoint.", call. = FALSE)
  list(records = manifest$records, timings = manifest$timings, manifest = manifest,
       batch = batch, output_dir = path)
}

# Purpose: publish compact batch tables, without duplicating full trial packets.
# Input: run/read result. Output: file paths; authoritative local RDS unchanged.
write_trial_batch_tables <- function(result) {
  path <- result$output_dir
  test_only <- result$batch$test_only
  formal <- result$batch$phase %in% c("calibration", "validation")
  if (!is.logical(test_only) || length(test_only) != 1L || is.na(test_only) ||
      test_only == formal || !is.logical(result$records$test_only) ||
      anyNA(result$records$test_only) || any(result$records$test_only != test_only)) {
    stop("Batch and record reporting qualifications disagree.", call. = FALSE)
  }
  .batch4_csv(result$records, file.path(path, "trial_records.csv"))
  .batch4_json(result$records, file.path(path, "trial_records.json"))
  .batch4_csv(result$timings, file.path(path, "stage_timings.csv"))
  .batch4_csv(result$batch$rng_schedule, file.path(path, "rng_schedule.csv"))
  runtime <- lapply(names(result$manifest$runtime), function(id) {
    values <- result$manifest$runtime[[id]]
    task <- result$batch$tasks[result$batch$tasks$task_id == id, , drop = FALSE]
    cbind(task, as.data.frame(values, stringsAsFactors = FALSE))
  })
  runtime <- if (length(runtime)) do.call(rbind, runtime) else data.frame(task_id = character())
  .batch4_csv(runtime, file.path(path, "runtime_evidence.csv"))
  .batch4_json(list(requested = nrow(result$records),
    completed = sum(result$records$status == "completed"),
    failed = sum(result$records$status == "failed"),
    not_started = sum(result$records$status == "not_started"),
    status = result$manifest$status, batch_signature = result$batch$batch_signature,
    test_only = test_only, calibration_status = result$batch$calibration_status,
    validation_status = if (!test_only && identical(result$batch$phase, "validation") &&
        any(result$records$status %in% c("completed", "failed"))) {
      "pending_assessment"
    } else "not_performed"), file.path(path, "run_status.json"))
  invisible(file.path(path, c("trial_records.csv", "trial_records.json", "stage_timings.csv",
                             "rng_schedule.csv", "runtime_evidence.csv", "run_status.json")))
}
