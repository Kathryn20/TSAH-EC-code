# Shared production execution contracts, not a calibration/search controller.
# Purpose: bind fresh executions to a prespecified design, budget and provenance.
# Inputs: explicit plans/component streams. Outputs: sealed tasks and records.
# Source: manuscript 3862145, Sections 3--6 and Supplement S2/S3.

.production_prior_rng_paths <- function() {
  roots <- c("results/batch4_pilots", "results/batch5_debug", "results/batch6_debug",
             "results/batch7_debug", "results/calibration", "results/validation")
  paths <- unlist(lapply(roots[dir.exists(roots)], list.files,
    pattern = "^rng_schedule\\.csv$", recursive = TRUE, full.names = TRUE), use.names = FALSE)
  sort(unique(normalizePath(as.character(paths), winslash = "/", mustWork = TRUE)))
}

.production_prior_states <- function(paths) {
  if (!is.character(paths) || anyNA(paths) || anyDuplicated(paths) ||
      any(!file.exists(paths))) stop("Registered RNG schedules must be existing unique paths.")
  if (!length(paths)) return(character())
  unique(unlist(lapply(paths, function(path) {
    value <- utils::read.csv(path, stringsAsFactors = FALSE)
    if (!"rng_state" %in% names(value) || !is.character(value$rng_state) ||
        anyNA(value$rng_state)) stop("Malformed registered RNG schedule: ", path)
    value$rng_state
  }), use.names = FALSE))
}

# Purpose: reserve fresh prefix-stable streams; never use a calibration sample
# in validation. R/seed/phase are supplied before outcomes; caller RNG preserved.
make_production_component_streams <- function(master_seed, R, phase,
                                               prior_states = character()) {
  .simulation_count(master_seed, "master_seed", 1L)
  R <- .simulation_count(R, "R", 1L)
  if (!is.character(phase) || length(phase) != 1L ||
      !phase %in% c("calibration", "validation") ||
      !is.character(prior_states) || anyNA(prior_states)) stop("Invalid production RNG inputs.")
  base <- make_complete_trial_streams(master_seed)
  components <- names(base)
  offset <- if (phase == "calibration") 3L else 4L
  root <- base[[1L]]
  for (i in seq_len(offset)) root <- parallel::nextRNGSubStream(root)
  streams <- setNames(vector("list", 2L), c("H0", "H1")); rows <- list()
  last <- 22 * (as.double(R) - 1) + 21
  if (last > .Machine$integer.max) stop("Production stream schedule is too large.")
  for (scenario in names(streams)) {
    slot <- match(scenario, names(streams)) - 1L
    values <- setNames(vector("list", R), as.character(seq_len(R)))
    state <- root; k <- 0L; wanted <- slot
    for (index in 0:as.integer(last)) {
      if (index == wanted) {
        rep <- k %/% length(components) + 1L
        component <- components[k %% length(components) + 1L]
        values[[rep]][[component]] <- state
        rows[[length(rows) + 1L]] <- data.frame(phase = phase, scenario_id = scenario,
          replicate_id = rep, component = component, stream_index = index,
          root_substream_offset = offset, rng_state = paste(state, collapse = ":"),
          stringsAsFactors = FALSE)
        k <- k + 1L; wanted <- wanted + 2L
      }
      if (index < last) state <- parallel::nextRNGStream(state)
    }
    lapply(values, .validate_complete_trial_component_streams)
    streams[[scenario]] <- values
  }
  schedule <- do.call(rbind, rows); rownames(schedule) <- NULL
  if (anyDuplicated(schedule$rng_state) || any(schedule$rng_state %in% prior_states)) {
    stop("New component states overlap registered states; choose a new prespecified seed/namespace.")
  }
  list(streams = streams, schedule = schedule,
       scheme = paste0("fresh_seed_substream", offset, "_two_slots_22_whole_streams_v1"))
}

.production_budget <- function(budget, formal = FALSE, purpose = "calibration") {
  if (!is.list(budget) || !identical(sort(names(budget)), sort(c("R", "B", "B_boot")))) {
    stop("Supply an explicit R/B/B_boot budget, without implicit defaults.")
  }
  for (name in names(budget)) budget[[name]] <- .simulation_count(budget[[name]], name,
    if (name == "B_boot") 2L else 1L)
  budget <- budget[c("R", "B", "B_boot")]
  if (formal && !identical(budget, list(R = if (purpose == "calibration") 2000L else 5000L,
      B = 1000L, B_boot = 1000L))) stop("Formal budget must match the frozen manuscript profile.")
  budget
}

.production_reference_parameters <- function(manuscript_commit) {
  current <- design_reference_parameters()
  if (identical(manuscript_commit, current$manuscript_commit)) return(current)
  legacy <- design_reference_parameters("legacy_20261026")
  if (identical(manuscript_commit, legacy$manuscript_commit)) return(legacy)
  stop("Unsupported frozen manuscript profile; use an explicitly reviewed configuration.")
}

.production_formal_search_config <- function(cfg, budget) {
  .production_budget(budget, TRUE, "calibration")
  ref <- .production_reference_parameters(cfg$manuscript_commit)
  checks <- list(n_S = ref$n_S, r_L = ref$r_L, r_U = ref$r_U,
    experimental_prior = ref$experimental_prior, control_prior = ref$control_prior,
    theta_L = ref$theta_L, eta_grid = ref$eta_range, theta_U_grid = ref$theta_U_range,
    candidates = ref$candidates, p0 = .45, p1 = .60, alpha_star = .05,
    c0 = .05, c1 = .8, reference_c0 = .10, reference_c1 = .8,
    max_shortlist = 3L, grid_scope = "manuscript_grid",
    manuscript_commit = ref$manuscript_commit)
  for (name in names(checks)) if (!isTRUE(all.equal(cfg[[name]], checks[[name]],
      tolerance = 0, check.attributes = FALSE))) stop("Formal search grid/profile disagrees: ", name)
  invisible(TRUE)
}

.production_calibration_profile <- function(preparation, budget, mode, unit_test = FALSE) {
  validate_calibration_preparation(preparation)
  formal <- identical(mode, "formal_calibration")
  if (!formal && !identical(mode, "calibration_handoff_debug")) stop("Unknown calibration mode.")
  if (formal && isTRUE(unit_test)) stop("A formal profile cannot be a unit fixture.")
  .production_budget(budget, formal, "calibration")
  cfg <- preparation$config
  if (formal) {
    .production_formal_search_config(cfg, budget)
    if (preparation$threshold_pair_count != length(cfg$eta_grid) * length(cfg$theta_U_grid)) {
      stop("Formal search omitted threshold pairs.")
    }
  } else if (!identical(cfg$grid_scope, "debug_subgrid")) stop("Handoff debug requires explicit subgrid scope.")
  invisible(TRUE)
}

.production_critical_source_paths <- function() {
  tsah_source_files("production")
}

.production_require_source_coverage <- function(fingerprints) {
  required <- normalizePath(.production_critical_source_paths(), winslash = "/", mustWork = TRUE)
  if (!all(required %in% fingerprints$path)) stop("Production source manifest omits critical engine/orchestration files.")
  invisible(TRUE)
}

.production_primary_downstream_profile <- function(design_spec, scenarios) {
  ref <- .production_reference_parameters(design_spec$manuscript_commit)
  fixed <- list(kappa=.5,rho_min=.1,alpha_star=.05,xi=.5,
                source_model="six_main_effects",cc_cap_rule="M")
  for (name in names(fixed)) if (!isTRUE(all.equal(design_spec[[name]], fixed[[name]],
      tolerance=0,check.attributes=FALSE))) stop("Formal primary downstream rule differs: ",name)
  if (!identical(names(scenarios),c("H0","H1"))) stop("Formal reference scenarios must be exactly H0/H1.")
  for (id in names(scenarios)) {
    scenario <- scenarios[[id]]
    validate_simulation_scenario(scenario)
    if (!identical(scenario$scenario_id,id) || scenario$p0!=.45 || scenario$p1!=.60 ||
        scenario$n_H!=ref$n_H || scenario$lambda!=.5 ||
        !identical(as.numeric(scenario$beta_X),c(.02,.12,-.15,-.02,.28,-.08))) {
      stop("Formal calibration requires the frozen primary reference scenarios.")
    }
  }
  invisible(TRUE)
}

.production_validate_context <- function(context, phase, target_rule, scheduled = TRUE) {
  needed <- c("schema", "purpose", "mode", "test_only", "task_namespace",
    "target_rule_id", "source_fingerprints", "budget")
  if (scheduled) needed <- c(needed, "streams", "rng_schedule", "shared_reservoirs")
  if (!scheduled) needed <- c(needed, "execution_context_signature")
  .simulation_fields(context, needed, "production_context")
  if (!identical(context$schema, "tsah_production_context_v1") ||
      !context$purpose %in% c("calibration", "validation") ||
      !is.logical(context$test_only) || length(context$test_only) != 1L || is.na(context$test_only) ||
      !identical(context$target_rule_id, target_rule$rule_id)) stop("Invalid production execution context.")
  expected <- if (context$purpose == "validation") "validation" else if (context$test_only) {
    "calibration_handoff_debug"
  } else "calibration"
  mode <- if (context$purpose == "validation") "formal_validation" else if (context$test_only) {
    "calibration_handoff_debug"
  } else "formal_calibration"
  if (!identical(phase, expected) || !identical(context$mode, mode) ||
      (context$purpose == "validation" && context$test_only)) stop("Production purpose/mode/phase disagree.")
  identities <- if (context$purpose == "calibration") {
    c("calibration_id", "candidate_id", "search_signature")
  } else c("calibration_id", "evidence_signature", "frozen_design_id", "validation_id",
           "validation_plan_signature")
  for (name in c("task_namespace", identities)) .batch4_string(context[[name]], name)
  if (!identical(context$source_fingerprints,
      trial_batch_source_fingerprints(context$source_fingerprints$path))) stop("Production context source changed.")
  invisible(TRUE)
}

# Purpose: adapt qualification metadata locally, never change the frozen design.
# Inputs: original design and test_only from an already checked production mode.
# Output: kernel-compatible copy differing only in test_only; no RNG or data.
.production_kernel_design <- function(design_spec, expected_test_only) {
  if (!is.logical(expected_test_only) || length(expected_test_only) != 1L ||
      is.na(expected_test_only) || !is.list(design_spec) ||
      anyDuplicated(names(design_spec)) ||
      !identical(design_spec[["test_only"]], expected_test_only)) {
    stop("Production design qualification disagrees with its execution context.", call. = FALSE)
  }
  kernel_design <- design_spec
  kernel_design$test_only <- TRUE
  kernel_design
}

# Purpose: give the strict legacy writer its actual kernel view, with both
# original specifications retained separately for the production audit.
# Input: production result. Output: checked kernel view; no qualification bypass.
.production_kernel_audit_view <- function(result) {
  required <- c("production_execution", "design_spec", "kernel_design_spec",
                "record", "kernel_record", "kernel_run_spec")
  if (!is.list(result) || !all(required %in% names(result))) {
    stop("Production audit requires both outer and kernel specifications.", call. = FALSE)
  }
  evidence <- result$production_execution
  if (!identical(evidence$integrity_signature,
      .simulation_signature(evidence[setdiff(names(evidence), "integrity_signature")])) ||
      !identical(evidence$production_design_signature, .simulation_signature(result$design_spec)) ||
      !identical(evidence$kernel_design_signature, .simulation_signature(result$kernel_design_spec)) ||
      !identical(evidence$kernel_record_signature, .simulation_signature(result$kernel_record)) ||
      !identical(result$kernel_design_spec,
        .production_kernel_design(result$design_spec, evidence$test_only))) {
    stop("Production/kernel audit specifications or provenance changed.", call. = FALSE)
  }
  view <- result
  view$run_type <- "single_complete_trial_debug"
  view$record <- result$kernel_record
  view$run_spec <- result$kernel_run_spec
  view$design_spec <- result$kernel_design_spec
  view
}

# Purpose: execute the unchanged full-trial kernel under a NEW bound production
# task. The kernel's legacy debug metadata is retained verbatim, not re-stamped.
# This wrapper never imports a saved debug trial or accepts a patient fixture.
simulate_production_trial <- function(target_rule, design_spec, scenario_spec, run_spec,
    failure_dir = NULL, component_streams, stage2_reservoir) {
  context <- run_spec$production_execution_context
  .production_validate_context(context, run_spec$batch_phase, target_rule, scheduled = FALSE)
  kernel_design <- .production_kernel_design(design_spec, context$test_only)
  .validate_complete_trial_component_streams(component_streams)
  validate_stage2_reservoir(stage2_reservoir, scenario_spec, component_streams)
  if (!identical(run_spec$B, context$budget$B) ||
      !identical(run_spec$B_boot, context$budget$B_boot) ||
      !is.character(run_spec$task_id) || !nzchar(run_spec$task_id)) stop("Trial budget or task binding changed.")
  legacy_run <- run_spec
  legacy_run$mode <- "single_complete_trial_debug"
  legacy_run$test_only <- TRUE
  legacy_run$not_calibrated <- TRUE
  legacy_run$production_execution_context <- NULL
  result <- simulate_complete_trial(target_rule, kernel_design, scenario_spec, legacy_run,
    failure_dir = failure_dir, component_streams = component_streams,
    stage2_reservoir = stage2_reservoir)
  if (!identical(result$streams, component_streams) || isTRUE(result$test_mode) ||
      !identical(result$record$stage1_generation, "conditional_Bernoulli_given_generated_baselines")) {
    stop("Production backend did not generate an ordinary fresh joint trial.")
  }
  result$kernel_record <- result$record
  result$kernel_run_spec <- legacy_run
  result$kernel_design_spec <- kernel_design
  result$design_spec <- design_spec
  result$production_execution <- list(schema = "tsah_production_trial_execution_v1",
    execution_origin = "production_runtime_fresh_trial", task_id = run_spec$task_id,
    purpose = context$purpose, mode = context$mode, test_only = context$test_only,
    source_fingerprints = context$source_fingerprints,
    context_signature = context$execution_context_signature,
    kernel_record_signature = .simulation_signature(result$kernel_record),
    production_design_signature = .simulation_signature(design_spec),
    kernel_design_signature = .simulation_signature(kernel_design),
    kernel_mode = legacy_run$mode, source_identity_unchanged = TRUE)
  result$production_execution$integrity_signature <- .simulation_signature(result$production_execution)
  result$record$execution_origin <- "production_runtime_fresh_trial"
  result$record$execution_context_signature <- context$execution_context_signature
  result$record$kernel_record_signature <- .simulation_signature(result$kernel_record)
  result$record$kernel_run_type <- legacy_run$mode
  result$record$run_type <- context$mode
  result$record$test_only <- context$test_only
  result$record$calibration_id <- context$calibration_id
  result$record$calibration_status <- if (context$purpose == "validation") "calibrated" else "not_calibrated"
  result$record$not_calibrated <- context$purpose != "validation"
  result$record$interpretation <- "Fresh execution under a sealed runtime context; qualification belongs to search/validation evidence, not this single record."
  result$run_spec <- run_spec
  result$run_type <- context$mode
  result
}

# Purpose: verify an entire predeclared search without generating a mapping or
# patients. Read-only preparation validation rechecks the stored reference screen.
.validate_production_calibration_search <- function(search, verify_sources = TRUE) {
  if (!is.list(search) || !identical(search$schema, "tsah_hybrid_calibration_search_v1") ||
      !identical(search$integrity_signature,
        .simulation_signature(search[setdiff(names(search), "integrity_signature")]))) stop("Calibration search integrity changed.")
  payload <- search[setdiff(names(search), c("search_signature", "batches", "integrity_signature"))]
  if (!identical(search$search_signature, .simulation_signature(payload))) stop("Calibration search identity changed.")
  .production_calibration_profile(search$preparation, search$budget, search$mode, search$unit_test)
  formal <- identical(search$mode, "formal_calibration")
  if (!formal && !identical(search$mode, "calibration_handoff_debug")) stop("Unknown calibration mode.")
  if (!identical(search$test_only, !formal) ||
      (formal && isTRUE(search$unit_test))) stop("Formal search cannot originate from a test fixture.")
  if (formal) {
    .production_require_source_coverage(search$source_fingerprints)
    .production_primary_downstream_profile(search$base_design_spec,search$scenarios)
  }
  if (!identical(names(search$batches), search$preparation$shortlist_ids)) stop("Search omitted shortlisted candidates.")
  if (verify_sources) {
    for (name in c("source_fingerprints", "engine_source_fingerprints", "orchestration_source_fingerprints")) {
      expected <- search[[name]]
      if (!identical(expected, trial_batch_source_fingerprints(expected$path))) stop("Search sources changed: ", name)
    }
    if (!identical(search$runtime_environment, .batch4_environment())) stop("Search runtime changed.")
    if (nrow(search$prior_rng_sources) && !identical(search$prior_rng_sources,
        trial_batch_source_fingerprints(search$prior_rng_sources$path))) stop("Registered prior RNG sources changed.")
  }
  for (id in names(search$batches)) {
    batch <- search$batches[[id]]; .batch4_validate(batch, verify_sources)
    expected_design <- search$base_design_spec
    expected_design$planning_config <- search$preparation$candidates[[id]]$target_rule$config
    expected_profile <- if (search$unit_test) "unit_test_handoff" else if (search$test_only) {
      "handoff_debug"
    } else "formal_calibration"
    expected_phase <- if (formal) "calibration" else "calibration_handoff_debug"
    context <- batch$production_context
    actual_schedule <- batch$rng_schedule; rownames(actual_schedule) <- NULL
    expected_schedule <- search$rng_schedule; rownames(expected_schedule) <- NULL
    if (!identical(batch$design_spec, expected_design) || !identical(batch$scenarios, search$scenarios) ||
        !identical(batch$phase, expected_phase) || !identical(batch$test_only, search$test_only) ||
        !identical(batch$source_fingerprints, search$source_fingerprints) ||
        !identical(batch$runtime_environment, search$runtime_environment) ||
        !identical(batch$profiles, data.frame(profile_id=expected_profile,
          R=search$budget$R,B=search$budget$B,B_boot=search$budget$B_boot)) ||
        !identical(context$purpose, "calibration") || !identical(context$mode, search$mode) ||
        !identical(context$test_only, search$test_only) || !identical(context$calibration_id, search$calibration_id) ||
        !identical(context$budget, search$budget) || !identical(context$source_fingerprints, search$source_fingerprints) ||
        !identical(context$streams, search$streams) || !identical(batch$streams, search$streams) ||
        !identical(context$rng_schedule, search$rng_schedule) || !identical(actual_schedule, expected_schedule) ||
        !identical(context$shared_reservoirs, search$shared_reservoirs) ||
        any(batch$tasks$B != search$budget$B | batch$tasks$B_boot != search$budget$B_boot)) {
      stop("Search batch downstream rules, budgets or execution provenance disagree.")
    }
    if (!identical(batch$production_context$search_signature, search$search_signature) ||
        !identical(batch$production_context$candidate_id, id) ||
        nrow(batch$tasks) != 2L * search$budget$R ||
        !identical(batch$target_rule, search$preparation$candidates[[id]]$target_rule)) stop("Search batch/task binding changed.")
  }
  invisible(TRUE)
}
