# One fixed-input primary or sensitivity replicate. No outer simulation/calibration loop.
# All method conduct is baseline-only; the common outcome layer is opened only
# after all four conduct/lock decisions have completed.

.aim1_write_rds <- function(value, path) {
  temporary <- tempfile("aim1-", tmpdir = dirname(path))
  on.exit(unlink(temporary), add = TRUE)
  saveRDS(value, temporary, version = 3L)
  if (!file.rename(temporary, path)) stop("Cannot atomically write Aim 1 audit.")
}

.aim1_json <- function(value, path) {
  temporary <- tempfile("aim1-", tmpdir = dirname(path))
  on.exit(unlink(temporary), add = TRUE)
  jsonlite::write_json(value, temporary, pretty = TRUE, auto_unbox = TRUE,
    digits = 16, na = "null", null = "null")
  if (!file.rename(temporary, path)) stop("Cannot atomically write Aim 1 status.")
}

# Purpose: prospective ID x arm pairing, outside all design/selection functions.
# Input: baseline-only common packet, generating truth, config and outcome states.
# Output: isolated uniforms/probabilities/outcomes for common IDs. No method or
# execution order enters this layer. The two arm uniforms are independent.
aim1_make_outcome_bank <- function(data, truth, config, streams) {
  for (name in c("trial_candidates", "historical")) {
    validate_prototype_baselines(data[[name]], config)
    if ("Y" %in% names(data[[name]])) stop("Outcome bank requires baseline-only inputs.")
  }
  trial <- data$trial_candidates
  historical <- data$historical
  linear <- function(z) drop(as.matrix(z[config$covariates]) %*% truth$beta_X)
  trial$p_CC <- stats::plogis(truth$beta0 + linear(trial))
  trial$p_E <- stats::plogis(truth$beta0 + truth$betaT + linear(trial))
  uniforms <- with_prototype_rng(streams$trial_outcomes,
    matrix(stats::runif(2L * nrow(trial)), nrow = nrow(trial), ncol = 2L))
  trial$u_E <- uniforms[, 1L]; trial$u_CC <- uniforms[, 2L]
  trial$Y_E <- as.integer(trial$u_E < trial$p_E)
  trial$Y_CC <- as.integer(trial$u_CC < trial$p_CC)
  historical_logit <- truth$beta0 + linear(historical)
  if (!is.null(config[["historical_logit_shift"]])) {
    historical_logit <- historical_logit + config$historical_logit_shift
  }
  historical$p <- stats::plogis(historical_logit)
  historical$u <- with_prototype_rng(streams$historical_outcomes, stats::runif(nrow(historical)))
  historical$Y <- as.integer(historical$u < historical$p)
  payload <- list(trial = trial, historical = historical,
    policy = "independent_uniforms_by_patient_ID_and_arm_shared_across_methods")
  payload$signature <- .target_rule_md5(payload)
  payload
}

# Purpose: expose only realized rows/arms to a method after its EC lock.
# Input: baseline implementation and immutable common outcome bank.
# Output: observed Y, full applicable history, and row-level pairing evidence.
aim1_apply_outcomes <- function(implementation, bank, config) {
  if (!identical(bank$signature, .target_rule_md5(bank[setdiff(names(bank), "signature")]))) {
    stop("Shared outcome bank integrity changed.", call. = FALSE)
  }
  trial <- implementation$trial
  validate_prototype_baselines(trial, config)
  if ("Y" %in% names(trial) || !is.character(trial$arm) ||
      anyNA(trial$arm) || any(!trial$arm %in% c("E", "CC"))) stop("Invalid pre-outcome assigned cohort.")
  index <- match(trial$id, bank$trial$id)
  fields <- c("id", config$covariates)
  if (anyNA(index) || !all(vapply(fields, function(name) {
    identical(trial[[name]], bank$trial[[name]][index])
  }, logical(1)))) stop("Patient ID/baseline mismatch in outcome pairing.")
  p <- ifelse(trial$arm == "E", bank$trial$p_E[index], bank$trial$p_CC[index])
  u <- ifelse(trial$arm == "E", bank$trial$u_E[index], bank$trial$u_CC[index])
  trial$Y <- as.integer(u < p)
  historical <- bank$historical[, c("id", config$covariates,
    intersect("hist_component", names(bank$historical)), "Y"), drop = FALSE]
  if (identical(implementation$method, "rct_only")) historical <- historical[FALSE, , drop = FALSE]
  if (any(!implementation$locked_ec$id %in% historical$id)) stop("Locked IDs missing from outcome history.")
  pairing <- data.frame(id = trial$id, arm = trial$arm,
    outcome_key = paste(trial$id, trial$arm, sep = "::"),
    response_probability = p, uniform = u, Y = trial$Y,
    outcome_source = "common_ID_arm_bank_after_all_locks", stringsAsFactors = FALSE)
  if (nrow(historical)) {
    hi <- match(historical$id, bank$historical$id)
    pairing <- rbind(pairing, data.frame(id = historical$id, arm = "historical_control",
      outcome_key = paste(historical$id, "C", sep = "::"),
      response_probability = bank$historical$p[hi], uniform = bank$historical$u[hi],
      Y = historical$Y, outcome_source = "common_historical_ID_bank_after_all_locks"))
  }
  list(trial = trial, historical = historical, pairing = pairing)
}

.aim1_build_packet <- function(plan, task) {
  config <- .aim1_config(plan, task)
  streams <- plan$streams[[task$task_id]]
  audit <- new_prototype_audit(config)
  context <- new.env(parent = emptyenv())
  tryCatch({
    context$data <- generate_prototype_data(config, streams$shared, audit)
    sensitivity <- config[["aim1_sensitivity"]]
    if (identical(sensitivity, "mild_baseline_shift")) {
      context$data$trial_candidates$X5 <- context$data$trial_candidates$X5 + config$stage2_x5_mean
      context$data$truth <- .aim1_apply_sensitivity_truth(context$data$truth, sensitivity)
    }
    if (!isTRUE(all.equal(context$data$truth, task$truth, tolerance = 1e-12))) {
      stop("Generated scenario truth differs from frozen Aim 1 truth.")
    }
    if (!is.null(sensitivity)) {
      audit_event(audit, "data", "aim1_sensitivity_applied",
        list(sensitivity = sensitivity, controls = .aim1_sensitivity_profile(sensitivity),
          stage2_truth = context$data$truth))
    }
    run_matching <- "matching" %in% plan$spec$methods
    context$support_plan <- plan_ec_information(context$data$stage1, context$data$historical,
      config, streams$shared$planning_prediction, audit, capture_bank = run_matching)
    if (run_matching) {
      context$matching_plan <- aim1_matching_plan(context$support_plan$planning_bank,
        context$data$historical, config, audit)
    }
    context$initial_labels <- design_initial_allocation(config$M,
      context$support_plan$n_cc_plan, streams$shared$allocation_initial)
    c(list(config = config, streams = streams, shared_audit_events = audit$events), as.list(context))
  }, error = function(error) {
    error$aim1_partial_packet <- c(as.list(context), list(events = audit$events))
    stop(error)
  })
}

.aim1_conduct_all <- function(packet, plan, task) {
  config <- packet$config
  methods <- plan$spec$methods
  implementations <- audits <- setNames(vector("list", length(methods)), methods)
  timings <- setNames(numeric(length(methods)), methods)
  for (method in methods) {
    audit <- new_prototype_audit(config)
    audit_event(audit, "aim1", "shared_baselines_and_forecast_bound",
      list(packet_id = task$packet_id, method = method, outcomes_available = FALSE,
        stage1_outcomes_generated = FALSE))
    streams <- c(packet$streams$shared, packet$streams$methods[[method]])
    started <- proc.time()[["elapsed"]]
    im <- switch(method,
      support = implement_stage2(packet$data, packet$support_plan, config, streams, audit),
      matching = aim1_implement_matching(packet$data, packet$matching_plan, config, streams, audit),
      planning_only = aim1_implement_planning_only(packet$data, packet$support_plan,
        packet$initial_labels, config, audit),
      rct_only = {
        trial <- prototype_baseline_view(packet$data$trial_candidates, config)
        trial$arm <- design_initial_allocation(config$M, config$M, streams$allocation_initial)
        list(trial = trial, locked_ec = packet$data$historical[FALSE, , drop = FALSE],
          ec_eligible = FALSE, operation = list(n_e = NA_integer_, n_cc = NA_integer_,
            ess = NA_real_, ec_credit = NA_real_, n_cc_req = NA_integer_,
            n_cc_final = config$M, status = "not_applicable", reason = "randomized_only"),
          allocation = list(initial = trial$arm, full = trial$arm,
            trigger_index = NA_integer_, threshold_e = NA_integer_, threshold_cc = NA_integer_),
          lock_stage = "not_applicable", ess_lock = NA_real_)
      })
    im$method <- method
    if ("Y" %in% names(im$trial) || "Y" %in% names(im$locked_ec)) stop("Outcome blindness violated in conduct.")
    if (method %in% c("support", "planning_only") &&
        !identical(im$allocation$initial, packet$initial_labels)) {
      stop("Support and planning-only initial labels must be identical.")
    }
    timings[[method]] <- proc.time()[["elapsed"]] - started
    implementations[[method]] <- im; audits[[method]] <- audit
  }
  list(implementations = implementations, audits = audits, timings = timings)
}

.aim1_execute_method <- function(plan, task, method, packet, implementation, streams, audit) {
  config <- packet$config
  selected_plan <- switch(method, support = packet$support_plan,
    matching = packet$matching_plan, planning_only = packet$support_plan,
    rct_only = list(n_cc_plan = config$M, planning_ess = NA_real_, ec_credit = NA_real_,
      status = "not_applicable", draws = data.frame()))
  outcomes <- aim1_apply_outcomes(implementation, packet$outcome_bank, config)
  ids <- implementation$locked_ec$id
  locked <- outcomes$historical[match(ids, outcomes$historical$id), , drop = FALSE]
  if (!identical(ids, locked$id)) stop("Locked outcome rows changed ID order.")
  final_review <- list(eligible = isTRUE(implementation$ec_eligible),
    reason = "synthetic_primary_sources_harmonized_by_DGP",
    provenance = "Aim1_DGP_assumption_not_clinical_review", reviewed_ids = ids,
    review_stage = "final", outcome_blind = TRUE)
  analysis <- analyze_locked_stage2(outcomes$trial, locked, ids, config$M, config, streams,
    n_cc_final = implementation$operation$n_cc_final,
    operational_eligible = isTRUE(implementation$ec_eligible), final_review = final_review,
    audit = audit)
  list(plan = selected_plan, implementation = implementation, outcomes = outcomes,
       analysis = analysis, audit = list(config = config, events = audit$events))
}

# Each lock-timing replicate persists one outcome-blind snapshot for both scenarios.
.aim1_shared_conduct_path <- function(plan, task) {
  id <- task$conduct_id
  if (is.null(id) || is.na(id)) return(NULL)
  if (!grepl("^[A-Za-z0-9_-]+$", id)) stop("Invalid Aim 1 conduct ID.")
  directory <- .complete_audit_directory(
    file.path(plan$spec$output_dir, "shared_conduct"), must_be_new = FALSE)
  file.path(directory, paste0(id, ".rds"))
}

.aim1_shared_conduct <- function(plan, task, path, context) {
  streams <- plan$streams[[task$task_id]]
  conduct_streams <- streams$shared[.aim1_conduct_components()]
  created <- !file.exists(path)
  if (created) {
    packet <- .aim1_build_packet(plan, task)
    context$packet <- packet
    baseline_signature <- .target_rule_md5(packet$data)
    conduct <- .aim1_conduct_all(packet, plan, task)
    context$conduct <- conduct
    if (!identical(baseline_signature, .target_rule_md5(packet$data))) {
      stop("A method changed the shared baseline packet.")
    }
    # Keep scenario-specific analysis inputs out of the persisted conduct.
    packet$config <- NULL
    packet$streams <- NULL
    packet$data$truth <- NULL
    packet$shared_audit_events <- lapply(packet$shared_audit_events, function(event) {
      event$details$truth <- NULL
      event$details$stage2_truth <- NULL
      event
    })
    conduct$audits <- lapply(conduct$audits, function(audit) audit$events)
    saved <- list(schema = "tsah_aim1_shared_conduct_v1", plan_signature = plan$signature,
      conduct_id = task$conduct_id, source_task_id = task$task_id,
      streams = conduct_streams, packet = packet, conduct = conduct)
    saved$signature <- .target_rule_md5(saved)
    .aim1_write_rds(saved, path)
  } else {
    saved <- readRDS(path)
    owner <- match(saved$source_task_id, plan$tasks$task_id)
    if (!identical(saved$schema, "tsah_aim1_shared_conduct_v1") ||
        !identical(saved$plan_signature, plan$signature) ||
        !identical(saved$conduct_id, task$conduct_id) ||
        length(owner) != 1L || is.na(owner) ||
        !identical(plan$tasks$conduct_id[[owner]], task$conduct_id) ||
        !identical(saved$streams, conduct_streams) ||
        !identical(saved$signature,
          .target_rule_md5(saved[setdiff(names(saved), "signature")]))) {
      stop("Shared Aim 1 conduct identity or contents changed: ", path)
    }
  }

  config <- .aim1_config(plan, task)
  packet <- saved$packet
  packet$config <- config
  packet$streams <- streams
  packet$data$truth <- task$truth
  conduct <- saved$conduct
  conduct$audits <- lapply(conduct$audits, function(events) {
    audit <- new_prototype_audit(config)
    audit$events <- events
    audit_event(audit, "aim1", "lock_timing_shared_conduct",
      list(conduct_id = task$conduct_id, source_task_id = saved$source_task_id,
        analysis_task_id = task$task_id, conduct_created = created))
    audit
  })
  if (!created) conduct$timings[] <- 0
  list(packet = packet, conduct = conduct,
    reference = list(conduct_id = task$conduct_id, source_task_id = saved$source_task_id,
      md5 = unname(tools::md5sum(path)), created = created))
}

# Formal batches store the full frozen plan once in the user output root.
.aim1_replicate_plan_identity <- function(plan) {
  if (isTRUE(plan$test_only)) return(plan)
  list(schema = "tsah_aim1_replicate_plan_reference_v1",
       plan_id = plan$plan_id, signature = plan$signature)
}

# Purpose: one scenario/setting/replicate, configured method records and audit.
# Inputs: frozen plan and declared task identity.
# Output: one shared packet and its paired method results. Existing output is refused.
run_aim1_replicate <- function(plan, setting_id, scenario_id, replicate_id) {
  validate_aim1_plan(plan)
  .aim1_run_replicate(plan, setting_id, scenario_id, replicate_id)
}

.aim1_run_replicate <- function(plan, setting_id, scenario_id, replicate_id) {
  task <- .aim1_task(plan, setting_id, scenario_id, replicate_id)
  root <- file.path(plan$spec$output_dir, task$task_id)
  root <- .complete_audit_directory(root, must_be_new = TRUE)
  conduct_path <- .aim1_shared_conduct_path(plan, task)
  if (!is.null(conduct_path) && !file.exists(conduct_path)) {
    dir.create(dirname(conduct_path), recursive = TRUE, showWarnings = FALSE)
    claim <- paste0(conduct_path, ".lock")
    if (dir.create(claim, showWarnings = FALSE)) {
      on.exit(unlink(claim, recursive = TRUE), add = TRUE)
    } else if (!file.exists(conduct_path)) {
      stop("Shared Aim 1 conduct is already reserved or its directory is unavailable: ", claim)
    }
  }
  if (!dir.create(root, recursive = TRUE)) stop("Cannot create new Aim 1 replicate audit.")
  context <- new.env(parent = emptyenv())
  context$method_results <- list(); context$completed_methods <- character()
  stage <- "initialization"; current_method <- NA_character_
  started <- proc.time()[["elapsed"]]
  methods <- plan$spec$methods
  method_status <- data.frame(method = methods, status = "not_started", stringsAsFactors = FALSE)
  status_path <- file.path(root, "method_status.csv")
  utils::write.csv(method_status, status_path, row.names = FALSE)
  .aim1_write_rds(.aim1_replicate_plan_identity(plan), file.path(root, "plan.rds"))
  schedule <- plan$rng_schedule
  task_rows <- schedule$task_id == task$task_id
  if (!is.null(conduct_path)) {
    task_rows <- task_rows | (schedule$conduct_id %in% task$conduct_id &
      schedule$component %in% .aim1_conduct_components())
  }
  utils::write.csv(schedule[task_rows, ], file.path(root, "rng_schedule.csv"), row.names = FALSE)
  tryCatch({
    stage <- "shared_packet_and_planning"
    if (is.null(conduct_path)) {
      context$packet <- .aim1_build_packet(plan, task)
      baseline_signature <- .target_rule_md5(context$packet$data)
      stage <- "all_outcome_blind_conduct"
      context$conduct <- .aim1_conduct_all(context$packet, plan, task)
      if (!identical(baseline_signature, .target_rule_md5(context$packet$data))) {
        stop("A method changed the shared baseline packet.")
      }
    } else {
      stage <- "lock_timing_shared_conduct"
      shared <- .aim1_shared_conduct(plan, task, conduct_path, context)
      context$packet <- shared$packet
      context$conduct <- shared$conduct
      context$conduct_reference <- shared$reference
    }
    method_status$status <- "conduct_completed"
    utils::write.csv(method_status, status_path, row.names = FALSE)
    stage <- "common_outcomes_after_all_locks"
    context$packet$outcome_bank <- aim1_make_outcome_bank(context$packet$data, task$truth,
      context$packet$config, context$packet$streams$shared)
    .aim1_write_rds(context$packet, file.path(root, "shared_packet.rds"))
    utils::write.csv(context$packet$data$stage1, file.path(root, "stage1_baselines.csv"), row.names = FALSE)
    utils::write.csv(context$packet$data$historical, file.path(root, "historical_baselines.csv"), row.names = FALSE)
    utils::write.csv(context$packet$data$trial_candidates, file.path(root, "trial_candidate_baselines.csv"), row.names = FALSE)
    utils::write.csv(context$packet$support_plan$draws, file.path(root, "support_planning_draws.csv"), row.names = FALSE)
    if ("matching" %in% methods) {
      utils::write.csv(context$packet$matching_plan$draws,
        file.path(root, "matching_planning_draws.csv"), row.names = FALSE)
    }
    rows <- list()
    for (method in methods) {
      stage <- "final_analysis"; current_method <- method
      method_status$status[method_status$method == method] <- "analysis_started"
      utils::write.csv(method_status, status_path, row.names = FALSE)
      method_start <- proc.time()[["elapsed"]]
      method_dir <- file.path(root, "methods", method)
      if (!dir.create(method_dir, recursive = TRUE)) stop("Cannot create method audit directory.")
      streams <- c(context$packet$streams$shared, context$packet$streams$methods[[method]])
      value <- .aim1_execute_method(plan, task, method, context$packet,
        context$conduct$implementations[[method]], streams, context$conduct$audits[[method]])
      context$method_results[[method]] <- value
      elapsed <- proc.time()[["elapsed"]] - method_start + context$conduct$timings[[method]]
      path <- file.path(method_dir, "result.rds")
      .aim1_write_rds(value, path)
      rows[[method]] <- aim1_method_record(plan, task, method, context$packet$config,
        value, elapsed, audit_path = path, audit_hash = unname(tools::md5sum(path)))
      utils::write.csv(value$outcomes$trial, file.path(method_dir, "trial_completed.csv"), row.names = FALSE)
      utils::write.csv(value$outcomes$pairing, file.path(method_dir, "outcome_pairing.csv"), row.names = FALSE)
      utils::write.csv(value$analysis$bootstrap, file.path(method_dir, "bootstrap_draws.csv"), row.names = FALSE)
      utils::write.csv(value$analysis$weights, file.path(method_dir, "final_weights.csv"), row.names = FALSE)
      utils::write.csv(data.frame(id = value$analysis$locked_ids), file.path(method_dir, "locked_ec_ids.csv"), row.names = FALSE)
      .aim1_json(value$audit$events, file.path(method_dir, "audit_events.json"))
      method_status$status[method_status$method == method] <- "completed"
      context$completed_methods <- c(context$completed_methods, method)
      utils::write.csv(method_status, status_path, row.names = FALSE)
    }
    stage <- "audit_finalization"; current_method <- NA_character_
    records <- do.call(rbind, rows); rownames(records) <- NULL
    result <- list(schema = "tsah_aim1_replicate_v1", run_status = "completed", plan_id = plan$plan_id,
      task = task, method_records = records, shared_packet = context$packet,
      method_results = context$method_results, method_status = method_status,
      source = plan$source, runtime = plan$runtime,
      elapsed_seconds = proc.time()[["elapsed"]] - started, test_only = plan$test_only,
      calibration_status = plan$calibration_status, validation_status = plan$validation_status,
      audit_path = root)
    if (!plan$test_only) result$validation_handoff <- plan$validation_handoff
    result$shared_conduct <- context$conduct_reference
    .aim1_write_rds(result, file.path(root, "replicate.rds"))
    utils::write.csv(records, file.path(root, "method_records.csv"), row.names = FALSE)
    new_conduct <- is.null(context$conduct_reference) || context$conduct_reference$created
    status <- list(status = "completed", task_id = task$task_id,
      independent_baseline_packets = as.integer(new_conduct), method_stage2_executions = length(methods),
      shared_prediction_draws_generated = if (new_conduct) {
        sum(context$packet$support_plan$draws$state != "not_generated")
      } else 0L,
      stage1_outcomes_generated = FALSE, complete_two_stage_trials = 0L,
      formal_simulation_executions = as.integer(!plan$test_only), formal_calibration_executions = 0L,
      formal_validation_executions = 0L, elapsed_seconds = result$elapsed_seconds,
      test_only = plan$test_only, M_source = plan$M_source, validation_status = plan$validation_status,
      validation_id = plan$validation_handoff$validation_id,
      selected_design = plan$validation_handoff$frozen_design_id)
    status$shared_conduct <- context$conduct_reference
    .aim1_json(status, file.path(root, "run_status.json"))
    files <- list.files(root, recursive = TRUE, full.names = TRUE)
    utils::write.csv(data.frame(file = substring(files, nchar(root) + 2L),
      bytes = file.info(files)$size, md5 = unname(tools::md5sum(files))),
      file.path(root, "artifact_manifest.csv"), row.names = FALSE)
    result
  }, error = function(error) {
    if (!is.na(current_method)) method_status$status[method_status$method == current_method] <- "failed"
    utils::write.csv(method_status, status_path, row.names = FALSE)
    .aim1_write_rds(list(run_status = "execution_error", stage = stage, method = current_method,
      task = task, plan = plan, completed_context = as.list(context),
      build_partial = error$aim1_partial_packet, condition_class = class(error),
      error = conditionMessage(error), statistical_decision_assigned = FALSE,
      elapsed_seconds = proc.time()[["elapsed"]] - started), file.path(root, "failure.rds"))
    .aim1_json(list(status = "execution_error", stage = stage, method = current_method,
      error = conditionMessage(error), statistical_decision_assigned = FALSE), file.path(root, "run_status.json"))
    message("Aim 1 execution stopped; saved snapshot: ", file.path(root, "failure.rds"))
    stop(error)
  })
}
