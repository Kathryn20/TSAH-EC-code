# Single-rule independent workflow debugging only. No candidate construction,
# ranking, calibration controller or production validation is invoked here.
# Source: manuscript 3862145, Section 4.2 and Supplement S2/S3.

# Purpose: allocate independent validation component states without changing
# either historical scheduler. Input: seed/R and registered prior states.
# Output: H0/H1 streams and a complete schedule; no patient data are generated.
make_validation_debug_streams <- function(master_seed, R, prior_states = character()) {
  .simulation_count(master_seed, "master_seed", 1L)
  R <- .simulation_count(R, "R", 1L)
  if (!is.character(prior_states) || anyNA(prior_states)) {
    stop("Prior validation-isolation states must be explicit character encodings.", call. = FALSE)
  }
  components <- names(make_complete_trial_streams(master_seed))
  root <- make_complete_trial_streams(master_seed)[[1L]]
  root <- parallel::nextRNGSubStream(parallel::nextRNGSubStream(root))
  streams <- setNames(vector("list", 2L), c("H0", "H1"))
  rows <- list()
  for (j in seq_along(streams)) {
    states <- setNames(lapply(seq_len(R), function(i) {
      setNames(vector("list", length(components)), components)
    }), as.character(seq_len(R)))
    slot <- j - 1L
    last <- 2 * length(components) * (as.double(R) - 1) +
            2 * (length(components) - 1) + slot
    if (last > .Machine$integer.max) stop("Validation stream schedule too large.", call. = FALSE)
    state <- root; wanted <- slot; k <- 0L
    for (index in 0:as.integer(last)) {
      if (index == wanted) {
        rep_id <- k %/% length(components) + 1L
        component <- components[k %% length(components) + 1L]
        states[[rep_id]][[component]] <- state
        rows[[length(rows) + 1L]] <- data.frame(phase = "validation_debug",
          scenario_id = names(streams)[j], replicate_id = rep_id,
          component = component, stream_index = index, root_substream_offset = 2L,
          rng_state = paste(state, collapse = ":"), stringsAsFactors = FALSE)
        k <- k + 1L; wanted <- wanted + 2L
      }
      if (index < last) state <- parallel::nextRNGStream(state)
    }
    lapply(states, .validate_complete_trial_component_streams)
    streams[[j]] <- states
  }
  schedule <- do.call(rbind, rows); rownames(schedule) <- NULL
  if (anyDuplicated(schedule$rng_state) || any(schedule$rng_state %in% prior_states)) {
    stop("Validation component states overlap one another or a registered earlier run.", call. = FALSE)
  }
  list(streams = streams, schedule = schedule,
    scheme = "fresh_seed_substream2_two_slots_22_whole_streams_per_replicate_v1")
}

.validation_prior_states <- function(paths) {
  if (!is.character(paths) || anyNA(paths) || anyDuplicated(paths) ||
      any(!file.exists(paths))) stop("Registered prior RNG schedule paths must exist.", call. = FALSE)
  if (!length(paths)) return(character())
  values <- lapply(paths, function(path) {
    x <- utils::read.csv(path, stringsAsFactors = FALSE)
    if (!"rng_state" %in% names(x) || !is.character(x$rng_state) || anyNA(x$rng_state)) {
      stop("Malformed prior RNG schedule: ", path, call. = FALSE)
    }
    x$rng_state
  })
  unique(unlist(values, use.names = FALSE))
}

# Purpose: freeze a finite validation plan for one explicit, uncalibrated fixture.
# Inputs: sealed debug bundle, its fixed scenarios, R, fresh seed and source/RNG
# registries. Output: immutable plan and existing repeat-engine batch. B/B_boot
# come from the frozen implementation specification and cannot be overridden.
prepare_validation_debug <- function(bundle, scenarios = NULL, R = 20L,
    master_seed = 20261028L, validation_id = "batch6_validation_debug",
    source_files = sort(list.files("R", pattern = "\\.R$", full.names = TRUE)),
    prior_rng_schedule_files = c(
      "results/batch4_pilots/20261026_batch4/workflow/rng_schedule.csv",
      "results/batch4_pilots/20261026_batch4/runtime/rng_schedule.csv",
      "results/batch5_debug/20261026_batch5/rng_schedule.csv"), unit_test = FALSE) {
  validate_frozen_validation_bundle(bundle, mode = "validation_debug", verify_sources = TRUE)
  R <- .simulation_count(R, "R", 1L, 20L)
  .simulation_count(master_seed, "master_seed", 1L)
  .batch4_string(validation_id, "validation_id")
  if (!is.logical(unit_test) || length(unit_test) != 1L || is.na(unit_test)) {
    stop("unit_test must be explicit TRUE/FALSE.", call. = FALSE)
  }
  if (is.null(scenarios)) scenarios <- bundle$scenario_specs
  if (!is.list(scenarios) || !identical(sort(names(scenarios)), c("H0", "H1"))) {
    stop("Validation needs exactly the frozen H0 and H1 scenarios.", call. = FALSE)
  }
  scenarios <- scenarios[c("H0", "H1")]
  if (!identical(scenarios, bundle$scenario_specs[c("H0", "H1")])) {
    stop("Validation scenario/truth configuration differs from the frozen fixture.", call. = FALSE)
  }
  lapply(scenarios, validate_simulation_scenario)
  B <- .simulation_count(bundle$implementation_spec$B, "frozen B", 1L, 50L)
  B_boot <- .simulation_count(bundle$implementation_spec$B_boot, "frozen B_boot", 2L, 100L)
  sources <- trial_batch_source_fingerprints(source_files)
  prior <- .validation_prior_states(prior_rng_schedule_files)
  prior_sources <- if (length(prior_rng_schedule_files)) {
    trial_batch_source_fingerprints(prior_rng_schedule_files)
  } else data.frame(path = character(), md5 = character(), stringsAsFactors = FALSE)
  rng <- make_validation_debug_streams(master_seed, R, prior)
  capacity <- max(bundle$target_rule$config$candidates)
  reservoirs <- setNames(lapply(names(scenarios), function(id) {
    setNames(lapply(seq_len(R), function(i) {
      make_stage2_reservoir(capacity, scenarios[[id]], rng$streams[[id]][[i]])
    }), as.character(seq_len(R)))
  }), names(scenarios))
  payload <- list(schema = "tsah_validation_debug_plan_v1", validation_id = validation_id,
    frozen_design_id = bundle$frozen_design_id, frozen_bundle = bundle,
    scenarios = scenarios, budget = list(R = R, B = B, B_boot = B_boot),
    master_seed = as.integer(master_seed), source_fingerprints = sources,
    runtime_environment = .batch4_environment(), prior_rng_sources = prior_sources,
    prior_rng_state_count = length(prior), rng_scheme = rng$scheme,
    rng_schedule = rng$schedule, streams = rng$streams, shared_reservoirs = reservoirs,
    capacity_M = capacity, unit_test = unit_test, test_only = TRUE,
    formal_validation_status = "not_performed", formal_trial_executions = 0L)
  payload$validation_plan_signature <- .simulation_signature(payload)
  namespace <- paste(validation_id, bundle$frozen_design_id, sep = "__")
  profile <- if (unit_test) "unit_test_validation_debug" else "validation_debug"
  context <- list(schema = "tsah_validation_context_v1", task_namespace = namespace,
    streams = rng$streams, rng_schedule = rng$schedule, shared_reservoirs = reservoirs,
    frozen_design_id = bundle$frozen_design_id, validation_id = validation_id,
    validation_plan_signature = payload$validation_plan_signature,
    target_rule_id = bundle$target_rule$rule_id)
  representatives <- paste(namespace, "validation_debug", c("H0", "H1"), profile,
                            "00001", sep = "__")
  payload$batch <- prepare_trial_batch(bundle$target_rule, bundle$design_spec, scenarios,
    phase = "validation_debug", profiles = data.frame(profile_id = profile, R = R,
      B = B, B_boot = B_boot, stringsAsFactors = FALSE), master_seed = master_seed,
    representative_tasks = if (unit_test) character() else representatives,
    source_files = source_files, validation_context = context)
  payload$integrity_signature <- .simulation_signature(payload)
  payload
}

.validate_validation_debug_plan <- function(plan, verify_sources = TRUE) {
  if (!is.list(plan) || !identical(plan$schema, "tsah_validation_debug_plan_v1") ||
      !identical(plan$integrity_signature,
        .simulation_signature(plan[setdiff(names(plan), "integrity_signature")]))) {
    stop("Validation plan changed after freezing.", call. = FALSE)
  }
  core <- plan[setdiff(names(plan), c("validation_plan_signature", "batch", "integrity_signature"))]
  if (!identical(plan$validation_plan_signature, .simulation_signature(core)) ||
      !identical(plan$frozen_design_id, plan$frozen_bundle$frozen_design_id)) {
    stop("Validation identity does not match its frozen design/plan.", call. = FALSE)
  }
  validate_frozen_validation_bundle(plan$frozen_bundle, mode = "validation_debug",
                                   verify_sources = verify_sources)
  if (verify_sources) {
    if (!identical(plan$source_fingerprints,
        trial_batch_source_fingerprints(plan$source_fingerprints$path)) ||
        !identical(plan$runtime_environment, .batch4_environment())) {
      stop("Validation sources or runtime environment changed; refusing run/resume.", call. = FALSE)
    }
    if (nrow(plan$prior_rng_sources) && !identical(plan$prior_rng_sources,
        trial_batch_source_fingerprints(plan$prior_rng_sources$path))) {
      stop("Registered prior RNG schedules changed.", call. = FALSE)
    }
  }
  .batch4_validate(plan$batch, verify_sources)
  invisible(TRUE)
}

.validation_plain_json <- function(value, path) {
  # Plain semantic output, not the historical fitted-object projection. In
  # particular no decision/classification field may turn NULL into a descriptor.
  .batch4_atomic(path, function(tmp) jsonlite::write_json(value, tmp,
    pretty = TRUE, auto_unbox = TRUE, na = "null", null = "null", digits = 16))
}

.validation_debug_outputs <- function(plan, output_dir, execution_complete) {
  folder <- file.path(output_dir, "trials")
  if (file.exists(file.path(folder, "checkpoint.rds"))) {
    batch <- read_trial_batch(folder)
    if (!identical(batch$batch$batch_signature, plan$batch$batch_signature)) {
      stop("Validation checkpoint belongs to another frozen design/plan.", call. = FALSE)
    }
    records <- batch$records; timings <- batch$timings
  } else {
    batch <- NULL; records <- .batch4_blank_records(plan$batch); timings <- .batch4_empty_timing()
  }
  summary <- summarize_trial_records(records)
  classification <- classify_validation_records(records, execution_complete = execution_complete,
    mode = "validation_debug", c0 = .05, c1 = .80, confidence = .95,
    expected_R = plan$budget$R)
  .batch4_csv(records, file.path(output_dir, "trial_records.csv"))
  .batch4_csv(timings, file.path(output_dir, "stage_timings.csv"))
  for (name in names(summary)) .batch4_csv(summary[[name]],
    file.path(output_dir, paste0("summary_", name, ".csv")))
  runtime <- summarize_pilot_runtime(timings, records)
  .batch4_csv(runtime, file.path(output_dir, "runtime_summary.csv"))
  .validation_plain_json(classification, file.path(output_dir, "classification.json"))
  status <- list(validation_id = plan$validation_id, frozen_design_id = plan$frozen_design_id,
    validation_plan_signature = plan$validation_plan_signature,
    execution_complete = isTRUE(classification$execution_complete),
    requested_trials = nrow(records), completed_trials = sum(records$status == "completed"),
    failed_trials = sum(records$status == "failed"),
    pending_trials = sum(records$status == "not_started"),
    debug_classification = classification$debug_classification,
    formal_validation_status = "not_validated", formal_trial_executions = 0L,
    test_only = TRUE, validation_data_used_for_calibration = FALSE,
    interpretation = "Independent workflow debugging of an unselected, uncalibrated fixture only.")
  .validation_plain_json(status, file.path(output_dir, "validation_status.json"))
  list(plan = plan, records = records, timings = timings, summary = summary,
    runtime_summary = runtime, classification = classification, status = status,
    batch = batch, output_dir = output_dir)
}

# Purpose: run or resume one fixed debug rule on newly allocated independent data.
# Inputs: sealed plan/new directory or explicit exact resume. Output: all-requested
# records and debug classification; no result triggers calibration or another run.
run_validation_debug <- function(plan, output_dir, resume = FALSE,
                                  progress = NULL, test_runner = NULL) {
  .validate_validation_debug_plan(plan)
  if (!is.logical(resume) || length(resume) != 1L || is.na(resume) ||
      (!is.null(progress) && !is.function(progress)) ||
      (!is.null(test_runner) && (!isTRUE(plan$unit_test) || !is.function(test_runner)))) {
    stop("Invalid validation run/resume/test-runner control.", call. = FALSE)
  }
  path <- .complete_audit_directory(output_dir, must_be_new = !resume)
  if (resume) {
    original <- file.path(path, "validation_plan.rds")
    if (!file.exists(original) || !identical(readRDS(original), plan)) {
      stop("Resume requires exactly the original frozen validation plan.", call. = FALSE)
    }
  } else {
    if (!dir.create(path, recursive = TRUE)) stop("Cannot create new validation directory.", call. = FALSE)
    .batch4_rds(plan, file.path(path, "validation_plan.rds"))
    .batch4_rds(plan$frozen_bundle, file.path(path, "frozen_design.rds"))
    .validation_plain_json(plan[c("schema", "validation_id", "frozen_design_id", "budget",
      "master_seed", "source_fingerprints", "runtime_environment", "prior_rng_sources",
      "prior_rng_state_count", "rng_scheme", "capacity_M", "validation_plan_signature",
      "test_only", "formal_validation_status", "formal_trial_executions")],
      file.path(path, "validation_plan.json"))
    .batch4_csv(plan$rng_schedule, file.path(path, "rng_schedule.csv"))
    .validation_plain_json(plan$scenarios, file.path(path, "scenario_truth.json"))
  }
  tryCatch({
    folder <- file.path(path, "trials")
    batch <- run_trial_batch(plan$batch, folder, resume = resume && dir.exists(folder),
                             progress = progress, test_runner = test_runner)
    write_trial_batch_tables(batch)
    .validation_debug_outputs(plan, path, execution_complete = TRUE)
  }, error = function(error) {
    partial_error <- NULL
    partial <- tryCatch(.validation_debug_outputs(plan, path, execution_complete = FALSE),
      error = function(e) { partial_error <<- conditionMessage(e); NULL })
    attempts <- list.files(path, pattern = "^validation_failure_[0-9]+\\.rds$")
    .batch4_rds(list(error_class = class(error), message = conditionMessage(error),
      validation_plan_signature = plan$validation_plan_signature,
      partial_output_error = partial_error, formal_validation_status = "not_validated",
      partial_status = if (is.null(partial)) NULL else partial$status),
      file.path(path, sprintf("validation_failure_%03d.rds", length(attempts) + 1L)))
    stop(structure(list(message = paste0("Validation workflow stopped: ", conditionMessage(error)),
      call = NULL, parent = error, output_dir = path),
      class = c("tsah_validation_debug_error", "error", "condition")))
  })
}

# Purpose: inspect saved validation without generating data or altering a decision.
# Input: existing directory. Output: saved all-requested records/status/plan.
read_validation_debug <- function(output_dir) {
  path <- .complete_audit_directory(output_dir, must_be_new = FALSE)
  plan <- readRDS(file.path(path, "validation_plan.rds"))
  .validate_validation_debug_plan(plan, verify_sources = FALSE)
  checkpoint <- file.path(path, "trials", "checkpoint.rds")
  batch <- if (file.exists(checkpoint)) read_trial_batch(file.path(path, "trials")) else NULL
  list(plan = plan, records = if (is.null(batch)) .batch4_blank_records(plan$batch) else batch$records,
    timings = if (is.null(batch)) .batch4_empty_timing() else batch$timings, batch = batch,
    classification = jsonlite::read_json(file.path(path, "classification.json"), simplifyVector = TRUE),
    status = jsonlite::read_json(file.path(path, "validation_status.json"), simplifyVector = TRUE),
    output_dir = path)
}
