# A finite, test-only hybrid calibration workflow. This module reuses the
# complete-trial and Batch 4 repeat/summary/checkpoint engines; it neither runs
# the manuscript's production budgets nor implements independent validation.
# Source: manuscript 3862145 Section 4.2 and Supplement S2/S3.

# Purpose: allocate a new paired-candidate RNG namespace without changing the
# original four-slot scheduler. Inputs: seed, R, optionally prior saved states.
# Output: H0/H1 replicate/component streams and their complete audit schedule.
# A fresh seed and one nextRNGSubStream offset separate this namespace; each
# replicate reserves 22 whole streams (two scenarios x eleven components).
make_calibration_debug_streams <- function(master_seed, R, prior_states = character()) {
  .simulation_count(master_seed, "master_seed", 1L)
  R <- .simulation_count(R, "R", 1L)
  if (!is.character(prior_states) || anyNA(prior_states)) {
    stop("Prior RNG states must be explicit character encodings.", call. = FALSE)
  }
  base <- make_complete_trial_streams(master_seed)
  components <- names(base)
  root <- parallel::nextRNGSubStream(base[[1L]])
  streams <- setNames(vector("list", 2L), c("H0", "H1"))
  rows <- list()
  for (j in seq_along(streams)) {
    slot <- j - 1L
    states <- setNames(vector("list", R), as.character(seq_len(R)))
    for (r in seq_len(R)) states[[r]] <- setNames(vector("list", length(components)), components)
    wanted <- slot
    state <- root
    last <- 2 * length(components) * (as.double(R) - 1) + 2 * (length(components) - 1) + slot
    if (last > .Machine$integer.max) stop("Debug stream schedule too large.", call. = FALSE)
    k <- 0L
    for (index in 0:as.integer(last)) {
      if (index == wanted) {
        r <- k %/% length(components) + 1L
        component <- components[k %% length(components) + 1L]
        states[[r]][[component]] <- state
        rows[[length(rows) + 1L]] <- data.frame(phase = "calibration_debug",
          scenario_id = names(streams)[j], replicate_id = r, component = component,
          stream_index = index, root_substream_offset = 1L,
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
    stop("Calibration debug RNG states overlap each other or prior registered states.", call. = FALSE)
  }
  list(streams = streams, schedule = schedule,
    scheme = "fresh_seed_substream1_two_slots_22_whole_streams_per_replicate_v1")
}

.calibration_prior_states <- function(paths) {
  if (!is.character(paths) || anyNA(paths) || anyDuplicated(paths) ||
      any(!file.exists(paths))) stop("Prior RNG schedule files must exist.", call. = FALSE)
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

# Purpose: seal the whole debug search and all candidate batches before trials.
# Inputs: screened candidates, one fixed downstream design, H0/H1 truth, finite
# budgets, seed and prior RNG schedules. Output: immutable search specification.
# The only variation across candidates is the target mapping/planning config.
prepare_hybrid_calibration_debug <- function(preparation, design_spec, scenarios,
    R = 20L, B = 50L, B_boot = 100L, master_seed = 20261027L,
    search_id = "batch5_debug", source_files = sort(list.files("R", pattern = "\\.R$", full.names = TRUE)),
    prior_rng_schedule_files = c(
      "results/batch4_pilots/20261026_batch4/workflow/rng_schedule.csv",
      "results/batch4_pilots/20261026_batch4/runtime/rng_schedule.csv"), unit_test = FALSE) {
  validate_calibration_preparation(preparation)
  R <- .simulation_count(R, "R", 1L, 20L)
  B <- .simulation_count(B, "B", 1L, 50L)
  B_boot <- .simulation_count(B_boot, "B_boot", 2L, 100L)
  .simulation_count(master_seed, "master_seed", 1L)
  .batch4_string(search_id, "search_id")
  if (!is.logical(unit_test) || length(unit_test) != 1L || is.na(unit_test)) {
    stop("unit_test must be explicit TRUE/FALSE.", call. = FALSE)
  }
  cfg <- preparation$config
  if (!identical(cfg$grid_scope, "debug_subgrid") ||
      !is.list(design_spec) || !identical(design_spec$manuscript_commit, cfg$manuscript_commit) ||
      !identical(as.numeric(design_spec$alpha_star), as.numeric(cfg$alpha_star))) {
    stop("Debug search requires matching manuscript, alpha_star and debug_subgrid scope.", call. = FALSE)
  }
  if (!is.list(scenarios) || !identical(sort(names(scenarios)), c("H0", "H1"))) {
    stop("Prepare exactly the two explicit reference scenarios H0 and H1.", call. = FALSE)
  }
  scenarios <- scenarios[c("H0", "H1")]
  for (id in names(scenarios)) {
    s <- scenarios[[id]]; validate_simulation_scenario(s)
    if (!identical(s$scenario_id, id) || s$p0 != cfg$p0 || s$p1 != cfg$p1) {
      stop("Scenario risks/identity disagree with the reference screen.", call. = FALSE)
    }
  }
  sources <- trial_batch_source_fingerprints(source_files)
  prior_states <- .calibration_prior_states(prior_rng_schedule_files)
  prior_sources <- if (length(prior_rng_schedule_files)) {
    trial_batch_source_fingerprints(prior_rng_schedule_files)
  } else data.frame(path = character(), md5 = character(), stringsAsFactors = FALSE)
  active <- preparation$shortlist_ids
  capacity <- max(cfg$candidates)
  rng <- if (length(active)) make_calibration_debug_streams(master_seed, R, prior_states) else {
    list(streams = list(), schedule = data.frame(), scheme = "no_shortlisted_trials")
  }
  reservoirs <- list()
  if (length(active)) {
    for (id in names(scenarios)) {
      reservoirs[[id]] <- setNames(lapply(seq_len(R), function(r) {
        make_stage2_reservoir(capacity, scenarios[[id]], rng$streams[[id]][[r]])
      }), as.character(seq_len(R)))
    }
  }
  payload <- list(schema = "tsah_hybrid_calibration_debug_v1", search_id = search_id,
    preparation = preparation, base_design_spec = design_spec, scenarios = scenarios,
    budget = list(R = R, B = B, B_boot = B_boot), master_seed = as.integer(master_seed),
    source_fingerprints = sources, runtime_environment = .batch4_environment(),
    prior_rng_sources = prior_sources, prior_rng_state_count = length(prior_states),
    rng_scheme = rng$scheme, rng_schedule = rng$schedule, streams = rng$streams,
    shared_reservoirs = reservoirs, capacity_M = capacity, unit_test = unit_test,
    test_only = TRUE, calibration_status = "not_calibrated", validation_status = "not_performed")
  payload$search_signature <- .simulation_signature(payload)
  batches <- list()
  for (id in active) {
    candidate <- preparation$candidates[[id]]
    design <- design_spec
    design$planning_config <- candidate$target_rule$config
    namespace <- paste(search_id, id, sep = "__")
    profile_id <- if (unit_test) "unit_test_hybrid_debug" else "hybrid_debug"
    reps <- paste(namespace, "calibration_debug", c("H0", "H1"), profile_id, "00001", sep = "__")
    context <- list(schema = "tsah_calibration_context_v1", task_namespace = namespace,
      candidate_id = id, search_signature = payload$search_signature,
      streams = rng$streams, rng_schedule = rng$schedule, shared_reservoirs = reservoirs)
    batches[[id]] <- prepare_trial_batch(candidate$target_rule, design, scenarios,
      phase = "calibration_debug", profiles = data.frame(profile_id = profile_id,
        R = R, B = B, B_boot = B_boot, stringsAsFactors = FALSE),
      master_seed = master_seed, representative_tasks = if (unit_test) character() else reps,
      source_files = source_files, calibration_context = context)
  }
  payload$batches <- batches
  payload$integrity_signature <- .simulation_signature(payload)
  payload
}

.validate_hybrid_calibration_debug <- function(search, verify_sources = TRUE) {
  if (!is.list(search) || !identical(search$schema, "tsah_hybrid_calibration_debug_v1") ||
      !identical(search$integrity_signature,
        .simulation_signature(search[setdiff(names(search), "integrity_signature")]))) {
    stop("Debug search changed after preparation.", call. = FALSE)
  }
  payload <- search[setdiff(names(search), c("search_signature", "batches", "integrity_signature"))]
  if (!identical(search$search_signature, .simulation_signature(payload))) {
    stop("Whole-search identity does not match its configuration.", call. = FALSE)
  }
  validate_calibration_preparation(search$preparation)
  if (verify_sources) {
    if (!identical(search$source_fingerprints,
        trial_batch_source_fingerprints(search$source_fingerprints$path)) ||
        !identical(search$runtime_environment, .batch4_environment())) {
      stop("Search source or runtime environment changed; refusing run/resume.", call. = FALSE)
    }
    if (nrow(search$prior_rng_sources) && !identical(search$prior_rng_sources,
        trial_batch_source_fingerprints(search$prior_rng_sources$path))) {
      stop("Registered prior RNG schedules changed.", call. = FALSE)
    }
  }
  for (batch in search$batches) .batch4_validate(batch, verify_sources)
  invisible(TRUE)
}

.hybrid_debug_collect <- function(search, output_dir) {
  records <- timings <- list(); batches <- list()
  for (id in names(search$batches)) {
    folder <- file.path(output_dir, "candidates", id)
    if (file.exists(file.path(folder, "checkpoint.rds"))) {
      value <- read_trial_batch(folder)
      if (!identical(value$batch$batch_signature, search$batches[[id]]$batch_signature)) {
        stop("Candidate checkpoint belongs to a different search.", call. = FALSE)
      }
      records[[id]] <- value$records; timings[[id]] <- value$timings
      batches[[id]] <- value
    } else records[[id]] <- .batch4_blank_records(search$batches[[id]])
  }
  list(records = if (length(records)) do.call(rbind, records) else data.frame(),
    timings = if (length(timings)) do.call(rbind, timings) else .batch4_empty_timing(), batches = batches)
}

.hybrid_debug_outputs <- function(search, output_dir, complete) {
  data <- .hybrid_debug_collect(search, output_dir)
  .batch4_csv(data$records, file.path(output_dir, "trial_records.csv"))
  .batch4_csv(data$timings, file.path(output_dir, "stage_timings.csv"))
  table <- search$preparation$candidate_table
  table <- table[match(search$preparation$shortlist_ids, table$candidate_id), , drop = FALSE]
  if (nrow(table)) {
    summary <- summarize_trial_records(data$records)
    for (name in names(summary)) .batch4_csv(summary[[name]],
      file.path(output_dir, paste0("summary_", name, ".csv")))
    assessment <- assess_hybrid_candidates(data$records, table,
      c0 = search$preparation$config$c0, c1 = search$preparation$config$c1,
      confidence = .95, search_complete = complete)
    selection <- select_hybrid_rule(assessment, search_complete = complete, mode = "calibration_debug")
  } else {
    summary <- list(); assessment <- data.frame()
    selection <- list(status = "no_candidate_advanced_under_debug_screen",
      selected_candidate_id = NULL, ranking = data.frame(), test_only = TRUE,
      calibration_status = "not_calibrated", validation_status = "not_performed")
  }
  .batch4_csv(assessment, file.path(output_dir, "hybrid_assessment.csv"))
  # This is an ordinary decision payload, not a fitted-object projection.
  # Preserve a missing winner as JSON null (the general audit projection treats
  # R NULL as a pairlist descriptor for model-object introspection).
  .batch4_atomic(file.path(output_dir, "selection.json"), function(tmp) {
    jsonlite::write_json(selection, tmp, pretty = TRUE, auto_unbox = TRUE,
      na = "null", null = "null", digits = 16)
  })
  status <- list(search_id = search$search_id, search_signature = search$search_signature,
    execution_complete = complete, requested_trials = nrow(data$records),
    completed_trials = if (nrow(data$records)) sum(data$records$status == "completed") else 0L,
    failed_trials = if (nrow(data$records)) sum(data$records$status == "failed") else 0L,
    pending_trials = if (nrow(data$records)) sum(data$records$status == "not_started") else 0L,
    threshold_pairs = search$preparation$threshold_pair_count,
    unique_mappings = search$preparation$unique_mapping_count,
    shortlisted_mappings = length(search$preparation$shortlist_ids),
    selection_status = selection$status, test_only = TRUE,
    calibration_status = "not_calibrated", independent_validation_run = FALSE,
    budget_interpretation = "Finite workflow debugging; no formal admissibility conclusion.")
  .batch4_json(status, file.path(output_dir, "search_status.json"))
  list(search = search, records = data$records, timings = data$timings,
    summary = summary, assessment = assessment, selection = selection,
    batches = data$batches, status = status, output_dir = output_dir)
}

# Purpose: evaluate the predeclared shortlist with paired complete hybrid trials.
# Inputs: sealed search and a NEW output directory, or explicit matching resume.
# Output: all-requested records, conservative MC assessment and debug selection.
# Errors preserve partial output, never yield a winner, and are rethrown.
run_hybrid_calibration_debug <- function(search, output_dir, resume = FALSE,
                                         progress = NULL, test_runner = NULL) {
  .validate_hybrid_calibration_debug(search)
  if (!is.logical(resume) || length(resume) != 1L || is.na(resume) ||
      (!is.null(progress) && !is.function(progress)) ||
      (!is.null(test_runner) && (!isTRUE(search$unit_test) || !is.function(test_runner)))) {
    stop("Invalid debug run/resume/test-runner control.", call. = FALSE)
  }
  path <- .complete_audit_directory(output_dir, must_be_new = !resume)
  if (resume) {
    original <- file.path(path, "search_spec.rds")
    if (!file.exists(original) || !identical(readRDS(original), search)) {
      stop("Resume requires the identical whole-search specification.", call. = FALSE)
    }
  } else {
    dir.create(path, recursive = TRUE)
    dir.create(file.path(path, "candidates"))
    .batch4_rds(search, file.path(path, "search_spec.rds"))
    .batch4_json(search[c("schema", "search_id", "search_signature", "budget", "master_seed",
      "capacity_M", "source_fingerprints", "runtime_environment", "prior_rng_sources",
      "prior_rng_state_count", "rng_scheme", "test_only", "calibration_status", "validation_status")],
      file.path(path, "search_spec.json"))
    .batch4_json(search$preparation$config, file.path(path, "search_config.json"))
    .batch4_csv(search$preparation$aliases, file.path(path, "threshold_aliases.csv"))
    .batch4_csv(search$preparation$candidate_table, file.path(path, "reference_screen.csv"))
    .batch4_csv(search$preparation$reference_q, file.path(path, "reference_probabilities.csv"))
    .batch4_csv(search$rng_schedule, file.path(path, "rng_schedule.csv"))
    .batch4_json(search$preparation$shortlist_ids, file.path(path, "shortlist.json"))
  }
  tryCatch({
    for (id in names(search$batches)) {
      folder <- file.path(path, "candidates", id)
      batch <- run_trial_batch(search$batches[[id]], folder,
        resume = resume && dir.exists(folder), progress = progress, test_runner = test_runner)
      write_trial_batch_tables(batch)
      write_pilot_summary(batch)
      .hybrid_debug_outputs(search, path, complete = FALSE)
    }
    .hybrid_debug_outputs(search, path, complete = TRUE)
  }, error = function(error) {
    partial_error <- NULL
    partial <- tryCatch(.hybrid_debug_outputs(search, path, complete = FALSE),
      error = function(e) { partial_error <<- conditionMessage(e); NULL })
    files <- list.files(path, pattern = "^controller_failure_[0-9]+\\.rds$")
    .batch4_rds(list(error_class = class(error), message = conditionMessage(error),
      search_signature = search$search_signature, partial_output_error = partial_error,
      no_winner = TRUE, partial_status = if (is.null(partial)) NULL else partial$status),
      file.path(path, sprintf("controller_failure_%03d.rds", length(files) + 1L)))
    stop(structure(list(message = paste0("Hybrid debug search stopped: ", conditionMessage(error)),
      call = NULL, parent = error, output_dir = path),
      class = c("tsah_calibration_debug_error", "error", "condition")))
  })
}

# Purpose: inspect a completed/failed search without generating or changing data.
read_hybrid_calibration_debug <- function(output_dir) {
  path <- .complete_audit_directory(output_dir, must_be_new = FALSE)
  search <- readRDS(file.path(path, "search_spec.rds"))
  .validate_hybrid_calibration_debug(search, verify_sources = FALSE)
  data <- .hybrid_debug_collect(search, path)
  data$search <- search
  data$status <- jsonlite::read_json(file.path(path, "search_status.json"), simplifyVector = TRUE)
  data$selection <- jsonlite::read_json(file.path(path, "selection.json"), simplifyVector = TRUE)
  data$output_dir <- path
  data
}
