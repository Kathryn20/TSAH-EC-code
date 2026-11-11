# One complete two-stage trial; outer repetition remains in a separate module.
# Source: Overleaf 3862145, Sections 3-6, 7.1/7.3 and Supplement S2/S3.

# Purpose: bind the supplied planning artifact to explicit runtime specifications.
# Inputs: precomputed rule, independent design/scenario/run specifications.
# Output: canonical planning configuration; failures are ordinary input errors.
validate_complete_trial_inputs <- function(target_rule, design_spec,
                                            scenario_spec, run_spec) {
  needed <- c("planning_config", "manuscript_commit", "kappa", "rho_min",
              "alpha_star", "xi", "source_model", "cc_cap_rule")
  if (!is.list(design_spec) || anyDuplicated(names(design_spec)) ||
      !all(needed %in% names(design_spec))) {
    stop("Supply the explicit complete-trial design specification.", call. = FALSE)
  }
  cfg <- .target_planning_config(design_spec[["planning_config"]])
  expected_commit <- .target_rule_commit(design_spec[["manuscript_commit"]])
  validate_frozen_target_map(target_rule, cfg, expected_commit)
  for (name in c("kappa", "rho_min", "alpha_star", "xi")) {
    x <- design_spec[[name]]
    if (!is.numeric(x) || is.complex(x) || length(x) != 1L ||
        !is.finite(x) || x < 0 || x > 1) {
      stop("Invalid design probability: ", name, call. = FALSE)
    }
  }
  if (design_spec$kappa <= 0 || design_spec$kappa >= 1 ||
      design_spec$rho_min <= 0 || design_spec$alpha_star <= 0 ||
      design_spec$alpha_star >= .5 ||
      !identical(design_spec$source_model, "six_main_effects") ||
      !identical(design_spec$cc_cap_rule, "M")) {
    stop("This entry implements the primary six-covariate, cap=M design.", call. = FALSE)
  }
  if (!is.list(run_spec) || anyDuplicated(names(run_spec)) ||
      !all(c("seed", "B", "B_boot", "mode") %in% names(run_spec)) ||
      !identical(run_spec[["mode"]], "single_complete_trial_debug")) {
    stop("Supply an explicit single_complete_trial_debug run specification.", call. = FALSE)
  }
  for (name in c("seed", "B")) prototype_count(run_spec[[name]], name, 1L)
  prototype_count(run_spec[["B_boot"]], "B_boot", 2L)
  for (spec in list(design_spec, run_spec)) {
    flag <- spec[["test_only"]]
    if (!is.null(flag) && !identical(flag, TRUE)) {
      stop("This uncalibrated debug entry cannot be labelled non-test-only.", call. = FALSE)
    }
  }
  validate_simulation_scenario(scenario_spec)
  cfg
}

# Purpose: accept deterministic branch fixtures only in an explicit test run.
# Inputs: n_S rows of X/Y, scenario truth and the true conditional probabilities.
# Output: validated joint cohort; Y may be forced for control-flow tests only.
.complete_trial_stage1_fixture <- function(fixture, n_S, scenario_spec) {
  validate_prototype_baselines(fixture, list(covariates = paste0("X", 1:6)))
  if (nrow(fixture) != n_S || !"Y" %in% names(fixture) ||
      !is.numeric(fixture$Y) || is.complex(fixture$Y) ||
      !is.null(dim(fixture$Y)) || length(fixture$Y) != n_S ||
      any(!is.finite(fixture$Y)) ||
      any(!fixture$Y %in% c(0, 1))) {
    stop("A Stage 1 test fixture needs exactly n_S baseline rows and a finite binary numeric Y vector of length n_S.", call. = FALSE)
  }
  truth <- scenario_spec$truth
  p <- stats::plogis(truth$beta0 + truth$betaT +
    drop(as.matrix(fixture[paste0("X", 1:6)]) %*% truth$beta_X))
  if ("response_probability" %in% names(fixture) &&
      (!is.numeric(fixture$response_probability) ||
       any(!is.finite(fixture$response_probability)) ||
       any(abs(fixture$response_probability - p) > 1e-12))) {
    stop("Fixture probabilities must agree with its X and the fixed scenario truth.", call. = FALSE)
  }
  fixture$response_probability <- p
  fixture
}

# Purpose: extract one unambiguous trial-level result across all four paths.
# Inputs: actual completed-stage objects, specifications and gate.
# Output: an ordinary result list; this is not the first-batch TrialRecord class.
complete_trial_record <- function(context, design_spec, scenario_spec, run_spec,
                                   target_rule, test_mode) {
  gate <- context$gate
  target <- context$target
  analysis <- context$analysis
  started <- !is.null(target) && target$M > 0L
  path <- if (gate$early_positive) "stage1_early_positive" else if (!gate$is_continuation) {
    "stage1_futility"
  } else if (!started) "continuation_M0" else "stage2_completed"
  phi2 <- NA_integer_
  if (started) {
    decision <- analysis$phi2
    if (!is.numeric(decision) || is.complex(decision) || length(decision) != 1L ||
        !is.finite(decision) || !decision %in% c(0L, 1L)) {
      stop("A completed Stage 2 trial requires a known numeric binary phi2.", call. = FALSE)
    }
    phi2 <- as.integer(decision)
  }
  n_s <- nrow(context$data$stage1)
  n_e <- if (started) sum(context$outcomes$trial$arm == "E") else 0L
  n_cc <- if (started) sum(context$outcomes$trial$arm == "CC") else 0L
  early <- as.integer(gate$early_positive)
  comparative <- if (started) phi2 else 0L
  list(run_type = run_spec$mode, scenario_id = scenario_spec$scenario_id,
    rule_id = target_rule$rule_id, manuscript_commit = design_spec$manuscript_commit,
    seed = run_spec$seed, path = path, x = gate$x,
    M = if (is.null(target)) NA_integer_ else as.integer(target$M),
    stage2_started = started, n_s = n_s, n_e = n_e, n_cc = n_cc,
    n_cc_plan = if (started) context$plan$n_cc_plan else NA_integer_,
    n_cc_final = if (started) context$implementation$operation$n_cc_final else 0L,
    n_new = n_s + n_e + n_cc,
    n_locked_ec = if (started) nrow(context$implementation$locked_ec) else 0L,
    ec_eligible = if (started) context$implementation$ec_eligible else NA,
    ess_plan = if (started) context$plan$planning_ess else NA_real_,
    ess_op = if (started) context$implementation$operation$ess else NA_real_,
    ess_final = if (started) analysis$ess_final else NA_real_,
    estimate = if (started) analysis$estimate else NA_real_,
    se = if (started) analysis$se else NA_real_,
    ci_lower = if (started) analysis$ci_lower else NA_real_,
    ci_upper = if (started) analysis$ci_upper else NA_real_,
    ci_level = if (started && !is.null(analysis$ci_level)) analysis$ci_level else NA_real_,
    p_one_sided = if (started) analysis$p_one_sided else NA_real_,
    phi2 = phi2, phi_pos = early + comparative,
    stage1_positive = early, stage2_positive = comparative,
    ci_available = if (started) analysis$ci_available else FALSE,
    analysis_status = if (started) analysis$analysis_status else "not_run",
    fallback_reason = if (started) analysis$fallback_reason else NA_character_,
    decision_status = "known",
    target_status = if (is.null(target)) "not_queried" else target$status,
    stage1_generation = if (isTRUE(context$stage1_fixture_used)) {
      "test_fixture_not_a_random_trial"
    } else "conditional_Bernoulli_given_generated_baselines",
    test_mode = test_mode, test_only = TRUE, not_calibrated = TRUE,
    calibration_status = "not_calibrated", validation_status = "not_performed",
    true_ate = scenario_spec$truth$tau,
    interpretation = paste("One complete-trial debug record; no operating-characteristic",
      "estimates, selected primary rule or independent validation is established."))
}

# Purpose: validate an explicitly scheduled set of eleven independent components.
# Input: the exact named L'Ecuyer-CMRG states; output: validation only.
# Source: Supplement S2 complete hybrid simulation component-stream requirement.
.validate_complete_trial_component_streams <- function(streams) {
  expected <- names(make_complete_trial_streams(1L))
  .simulation_streams(streams, expected)
  if (!identical(names(streams), expected) ||
      anyDuplicated(vapply(streams, function(x) paste(x, collapse = ","), character(1)))) {
    stop("Explicit trial components require exactly eleven named, distinct RNG states.",
         call. = FALSE)
  }
  invisible(TRUE)
}

# Purpose: simulate exactly one joint Stage 1 -> gate -> M(x) -> Stage 2 path.
# Inputs: a precomputed complete mapping, explicit specifications and named seed;
# fixtures/faults require test_mode. Output: completed stages, record and audit.
# The supplied Stage 1 cohort is reused for planning, never regenerated by the
# old fixed-input runner. Stage 1 Y never enters final ATE analysis.
simulate_complete_trial <- function(target_rule, design_spec, scenario_spec,
                                     run_spec, failure_dir = "results/simulation_failures",
                                     test_mode = FALSE, stage1_fixture = NULL,
                                     fault_controls = list(), component_streams = NULL,
                                     stage2_reservoir = NULL) {
  context <- new.env(parent = emptyenv())
  context$data <- list(stage1 = NULL, historical = NULL, trial_candidates = NULL,
                       truth = NULL)
  context$gate <- context$target <- context$plan <- context$implementation <- NULL
  context$outcomes <- context$analysis <- NULL
  context$stage1_fixture_used <- FALSE
  context$stage <- "initialization"
  streams <- NULL
  audit <- new_prototype_audit(list(design = design_spec, scenario = scenario_spec,
                                     run = run_spec))
  timings <- numeric()
  stage <- function(name, expr) {
    context$stage <- name
    started <- proc.time()[["elapsed"]]
    audit_event(audit, name, "stage_started")
    value <- eval(substitute(expr), parent.frame())
    timings[[name]] <<- proc.time()[["elapsed"]] - started
    audit_event(audit, name, "stage_completed", list(elapsed_sec = timings[[name]]))
    value
  }
  finish <- function() {
    record <- complete_trial_record(context, design_spec, scenario_spec, run_spec,
                                      target_rule, test_mode)
    audit_event(audit, "complete_trial", "completed", list(path = record$path,
      x = record$x, M = record$M, phi2 = record$phi2, phi_pos = record$phi_pos,
      n_new = record$n_new, analytic_stage1_probability_added = FALSE))
    list(run_type = run_spec$mode, run_status = "completed", design_spec = design_spec,
      scenario_spec = scenario_spec, run_spec = run_spec, target_rule = target_rule,
      streams = streams, data = context$data, gate = context$gate, target = context$target,
      plan = context$plan, implementation = context$implementation,
      outcomes = context$outcomes, analysis = context$analysis, record = record,
      audit = list(config = audit$config, events = audit$events), timings = timings,
      test_mode = test_mode)
  }
  tryCatch({
    planning <- validate_complete_trial_inputs(target_rule, design_spec,
                                               scenario_spec, run_spec)
    context$data$truth <- scenario_spec$truth
    require_prototype_dependencies()
    if (!is.logical(test_mode) || length(test_mode) != 1L || is.na(test_mode) ||
        !is.list(fault_controls) ||
        ((!is.null(stage1_fixture) || length(fault_controls)) && !test_mode)) {
      stop("Fixtures/faults require explicit test_mode=TRUE.", call. = FALSE)
    }
    # Explicit scheduling supports repeated runs; NULL preserves the historical
    # single-trial factory and its original eleven streams exactly.
    if (is.null(component_streams)) {
      streams <- make_complete_trial_streams(run_spec$seed)
    } else {
      .validate_complete_trial_component_streams(component_streams)
      streams <- component_streams
    }
    if (!is.null(stage2_reservoir)) {
      validate_stage2_reservoir(stage2_reservoir, scenario_spec, streams)
      context$shared_stage2_reservoir <- stage2_reservoir
    }
    audit_event(audit, "complete_trial", "started", list(
      run_type = run_spec$mode, source_commit = design_spec$manuscript_commit,
      rule_id = target_rule$rule_id, seed = run_spec$seed, test_mode = test_mode,
      fixtures_supplied = !is.null(stage1_fixture), calibration_claim = FALSE))
    if (is.null(stage1_fixture)) {
      context$data$stage1 <- stage("stage1_joint_generation",
        generate_stage1_cohort(planning$n_S, scenario_spec, streams, audit))
    } else {
      context$data$stage1 <- stage("stage1_test_fixture",
        .complete_trial_stage1_fixture(stage1_fixture, planning$n_S, scenario_spec))
      context$stage1_fixture_used <- TRUE
      audit_event(audit, "stage1", "test_fixture_used",
                  list(not_a_random_trial = TRUE, n_s = planning$n_S))
    }
    if (prototype_fault(fault_controls, "complete_trial_programming_error")) {
      stop("Injected complete-trial programming defect.", call. = FALSE)
    }
    x <- sum(context$data$stage1$Y)
    context$gate <- stage("stage1_gate",
      stage1_gate(x, planning$n_S, planning$r_L, planning$r_U))
    audit_event(audit, "stage1", "gate_applied", list(x = x,
      decision = context$gate$decision, x_computed_from_actual_Y = TRUE))
    if (!context$gate$is_continuation) return(finish())
    context$target <- stage("target_lookup", query_target_size(target_rule, x,
      expected_config = design_spec$planning_config,
      expected_manuscript_commit = design_spec$manuscript_commit))
    if (context$target$M == 0L) return(finish())
    config <- make_stage2_compat_config(design_spec, scenario_spec, run_spec,
                                        x = x, M = context$target$M)
    context$stage2_config <- config
    baselines <- stage("stage2_baseline_generation", {
      if (is.null(stage2_reservoir)) {
        generate_stage2_baselines(config$M, scenario_spec, streams, audit)
      } else {
        consume_stage2_reservoir(config$M, scenario_spec, streams, stage2_reservoir, audit)
      }
    })
    context$data$historical <- baselines$historical
    context$data$trial_candidates <- baselines$trial_candidates
    stage1_baseline <- context$data$stage1[c("id", config$covariates)]
    audit_event(audit, "ec_planning", "realized_stage1_baselines_reused", list(
      ids = stage1_baseline$id, n_s = nrow(stage1_baseline),
      responses_passed_to_planner = FALSE, supplied_fixed_x = FALSE))
    context$plan <- stage("ec_planning", plan_ec_information(stage1_baseline,
      context$data$historical, config, streams$planning_prediction,
      audit = audit, faults = fault_controls))
    context$implementation <- stage("stage2_implementation", implement_stage2(
      context$data, context$plan, config, streams, audit, fault_controls))
    context$outcomes <- stage("stage2_outcome_generation", draw_prototype_outcomes(
      context$implementation, context$data$historical, scenario_spec$truth,
      config, streams, audit))
    ids <- context$implementation$locked_ec$id
    index <- match(ids, context$outcomes$historical$id)
    if (anyNA(index)) stop("Locked EC IDs disappeared before final analysis.", call. = FALSE)
    locked <- context$outcomes$historical[index, , drop = FALSE]
    final_review <- list(eligible = isTRUE(context$implementation$ec_eligible),
      reason = "synthetic_primary_sources_harmonized_by_scenario",
      provenance = "simulation_DGP_assumption_not_clinical_review",
      reviewed_ids = ids, review_stage = "final", outcome_blind = TRUE)
    context$final_review <- final_review
    context$analysis <- stage("final_analysis", analyze_locked_stage2(
      context$outcomes$trial, locked, locked_ids = ids, M = config$M,
      config = config, streams = streams,
      n_cc_final = context$implementation$operation$n_cc_final,
      operational_eligible = context$implementation$ec_eligible,
      final_review = final_review, audit = audit, faults = fault_controls))
    if (!identical(ids, context$implementation$locked_ec$id)) {
      stop("EC lock changed during final analysis.", call. = FALSE)
    }
    finish()
  }, error = function(e) {
    audit_event(audit, "complete_trial", "execution_error", list(
      stage = context$stage, condition_class = class(e), message = conditionMessage(e),
      no_statistical_decision_assigned = TRUE))
    tryCatch({
      saved <- save_complete_trial_failure(e, as.list(context), design_spec,
        scenario_spec, run_spec, target_rule, streams,
        list(config = audit$config, events = audit$events), timings, failure_dir)
      if (is.character(saved) && length(saved) == 1L && !is.na(saved) && nzchar(saved)) {
        message("Complete trial stopped; same-seed recovery snapshot: ", saved)
      } else {
        message("Complete trial stopped; no recovery snapshot could be saved.")
      }
    }, error = function(snapshot_error) {
      message("Original execution error retained; recovery snapshot unavailable: ",
              conditionMessage(snapshot_error))
    })
    stop(e)
  })
}
