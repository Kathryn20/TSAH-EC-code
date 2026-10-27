# Frozen-rule handoff/readiness; checks never allocate RNG or patient data.
# Source: manuscript 3862145, Section 4.2 and Supplement S2 freeze/validation.
# Planning-map integrity remains separate from evidence of actual calibration.

.validation_engine_source_paths <- function() {
  file.path("R", c("design_stage1.R", "planning_helpers.R", "target_size_planning.R",
    "design_target_size.R", "prototype_core.R", "prototype_source.R", "prototype_ec.R",
    "design_recruitment.R", "prototype_analysis.R", "prototype_data.R",
    "simulation_data.R", "simulation_reservoir.R", "simulate_complete_trial.R"))
}

.validation_orchestration_source_paths <- function() {
  candidates <- c("R/simulation_replicates.R", "R/simulation_summary.R",
    "R/calibration_selection.R", list.files("R", pattern = "^validation_.*\\.R$", full.names = TRUE),
    list.files("R", pattern = "^load_validation.*\\.R$", full.names = TRUE))
  sort(unique(candidates[file.exists(candidates)]))
}

.validation_implementation_spec <- function(design_spec) {
  numeric_controls <- prototype_config()
  list(B = 50L, B_boot = 100L,
    recruitment = list(M_fixed = TRUE, cc_cap_rule = design_spec$cc_cap_rule,
      initial_control_target = "max(ceiling(rho_min*M),ceiling(M-planning_ESS))",
      checkpoint = "first_simultaneous_arm_thresholds_at_kappa",
      reassessment_data = "accrued_E_and_CC_baselines_only",
      topup = "capped_preserve_accrued_assignments_and_initial_CC_commitment"),
    source_model = list(formula = "source ~ X1 + X2 + X3 + X4 + X5 + X6",
      covariates = paste0("X", 1:6), fitting = "MLE_then_one_Firth_AS_mean_retry",
      glm_control = numeric_controls$glm_control, firth_control = numeric_controls$firth_control),
    external_controls = list(screening = "logit_Source_PS_support_radius_0.2_pooled_within_source_SD",
      weights = "source_odds_capped_at_pool_1st_and_99th_percentiles",
      quantile_type = numeric_controls$quantile_type,
      ESS = "Kish_(sum_w)^2/sum_w2",
      planning_summary = "xi_quantile_of_predictive_ESS_with_empty_pool_zero",
      unavailable_ESS = "NA_with_zero_recruitment_credit",
      operational_review = "explicit_outcome_blind_synthetic_DGP_harmonization_assumption",
      final_review = "independent_explicit_outcome_blind_synthetic_DGP_harmonization_assumption",
      clinical_review_verified = FALSE,
      lock = "operational_membership_immutable_eligibility_recorded_separately"),
    analysis = list(cohort = "complete_Stage2_E_CC_and_locked_EC_only",
      final_source_PS = "refit_on_complete_Stage2_trial_and_locked_EC",
      mixing = "EC_ESS_cap_at_1_minus_rho_min",
      estimator = "marginal_risk_difference_hybrid_ATE",
      bootstrap = "stratified_E_CC_EC_with_replacement_retain_duplicate_observations",
      test = "one_sided_normal_ATE_over_bootstrap_SE",
      alpha_star = design_spec$alpha_star,
      fallback = "whole_analysis_CC_only_with_independent_CC_bootstrap",
      terminal_statistical_failure = "known_phi2_zero_no_valid_CI",
      engineering_error = "save_context_and_stop_never_recode_as_nonrejection"))
}

# Purpose: publish the future formal handoff requirements without fabricating a
# producer or accepting a manually asserted passed flag. Output is a contract,
# not a ready/calibrated/validated artifact. No data or RNG are touched.
validation_handoff_contract <- function() {
  connected <- exists("adapt_calibration_evidence", mode = "function") &&
    exists("freeze_calibration_winner", mode = "function")
  list(schema = "tsah_validation_handoff_contract_v1",
    required_calibration_evidence = c("calibration_id", "mode", "search_complete",
      "selected_candidate_id", "selection_provenance", "requested_trial_records",
      "candidate_assessments", "ranking", "frozen_design", "source_fingerprints",
      "integrity_signature"),
    requirements = c("actual_formal_calibration_not_debug_or_unit_fixture",
      "one_traceable_winner_from_completed_prespecified_search",
      "recomputable_MC_bounds_U0_le_0.05_and_L1_ge_0.80",
      "prespecified_complete_tie_break_and_enrollment_accounting",
      "all_continuation_M_including_zero_and_all_downstream_rules_frozen",
      "independent_validation_not_yet_required_to_have_passed"),
    dependencies = c("production_calibration_artifact_producer",
                     "formal_calibration_evidence_adapter"),
    implemented_scope = if (connected) "recomputed_production_evidence_and_frozen_handoff" else
      "readiness_and_debug_fixture_handoff_only",
    production_handoff_connected = connected)
}

# Purpose: stop the formal entry before allocating random streams or data when
# no genuine calibration winner is available. Inputs: selection and optional
# frozen bundle/evidence. Output: structured pre-RNG readiness with zero trials.
# With the production loader, the adapter recomputes evidence before declaring
# readiness. Legacy/debug-only loaders retain an explicit unavailable state.
check_validation_readiness <- function(selection, frozen_bundle = NULL,
                                       calibration_evidence = NULL) {
  if (is.character(selection) && length(selection) == 1L && !is.na(selection)) {
    if (!requireNamespace("jsonlite", quietly = TRUE)) stop("jsonlite is required.", call. = FALSE)
    selection <- jsonlite::read_json(selection, simplifyVector = TRUE)
  }
  response <- function(status, reasons, missing = character()) {
    list(ready = FALSE, status = status, stage = "pre_rng_pre_data",
      formal_trials_planned = 0L, formal_trials_executed = 0L,
      selected_candidate_id = if (is.null(selection)) NULL else selection[["selected_candidate_id"]],
      reasons = reasons, missing_handoff_fields = missing,
      dependencies = validation_handoff_contract()$dependencies,
      formal_validation_status = "not_performed",
      interpretation = "No formal trial may start; a debug fixture is a separate explicitly labelled entry.")
  }
  if (is.null(selection)) return(response("not_ready_no_selected_rule", "selection_not_supplied"))
  if (!is.list(selection) || is.data.frame(selection) || is.null(names(selection)) ||
      anyDuplicated(names(selection)) || !"selected_candidate_id" %in% names(selection)) {
    stop("Readiness requires a selection artifact with an explicit selected_candidate_id.", call. = FALSE)
  }
  id <- selection[["selected_candidate_id"]]
  if (is.null(id)) return(response("not_ready_no_selected_rule",
    c("selected_candidate_id_is_null", "formal_calibration_has_not_produced_a_winner")))
  if (!is.character(id) || length(id) != 1L || is.na(id) || !nzchar(trimws(id))) {
    stop("selected_candidate_id must be one nonempty ID or true NULL.", call. = FALSE)
  }
  if (isTRUE(selection[["test_only"]]) || isTRUE(selection[["not_calibrated"]]) ||
      identical(selection[["mode"]], "calibration_debug") ||
      !identical(selection[["calibration_status"]], "calibrated")) {
    return(response("not_ready_debug_only_calibration_source",
      "A debug selection or asserted winner is not evidence of completed formal calibration."))
  }
  if (!is.null(frozen_bundle) && (isTRUE(frozen_bundle[["test_only"]]) ||
      identical(frozen_bundle[["mode"]], "validation_debug"))) {
    return(response("not_ready_debug_only_frozen_bundle", "The supplied frozen bundle is a workflow fixture."))
  }
  contract <- validation_handoff_contract()
  evidence_names <- if (is.list(calibration_evidence)) names(calibration_evidence) else character()
  missing <- setdiff(contract$required_calibration_evidence, evidence_names)
  if (!contract$production_handoff_connected) {
    return(response("not_ready_formal_calibration_handoff_unavailable",
      c("Production calibration artifact producer/evidence adapter is not connected.",
        "Manual status or admissible fields do not substitute for traceable calibration evidence."), missing))
  }
  if (is.null(calibration_evidence)) {
    return(response("not_ready_missing_calibration_evidence",
      "The original calibration evidence is required; selected/passed flags are insufficient.", missing))
  }
  adapted <- adapt_calibration_evidence(calibration_evidence, verify_sources = TRUE)
  if (!isTRUE(adapted$ready)) {
    return(response(if (isTRUE(adapted$test_only)) "not_ready_debug_only_calibration_source" else
      paste0("not_ready_", adapted$status),
      paste0("Recomputed calibration handoff status: ", adapted$status)))
  }
  if (!identical(id, adapted$selection$selected_candidate_id)) {
    stop("The supplied selection is not the winner recomputed from calibration evidence.", call. = FALSE)
  }
  if (is.null(frozen_bundle)) {
    return(response("not_ready_missing_frozen_bundle", "Supply the frozen bundle produced from the same calibration evidence."))
  }
  if (!identical(frozen_bundle, adapted$frozen_design)) {
    stop("The supplied frozen bundle differs from the recomputed calibration winner.", call. = FALSE)
  }
  if (!identical(frozen_bundle$schema, "tsah_frozen_calibrated_design_v1") ||
      !identical(frozen_bundle$mode, "formal_validation") ||
      !identical(frozen_bundle$test_only, FALSE)) {
    return(response("not_ready_debug_only_frozen_bundle", "Only a production calibration winner can enter formal validation."))
  }
  if (!exists(".validate_frozen_calibrated_bundle", mode = "function")) {
    return(response("not_ready_formal_validation_runtime_unavailable", "Load the production independent-validation entry."))
  }
  .validate_frozen_calibrated_bundle(frozen_bundle, verify_sources = TRUE)
  list(ready = TRUE, status = "ready", stage = "pre_rng_pre_data",
    formal_trials_planned = 0L, formal_trials_executed = 0L,
    selected_candidate_id = id, calibration_id = frozen_bundle$calibration_id,
    evidence_signature = frozen_bundle$evidence_signature,
    frozen_design_id = frozen_bundle$frozen_design_id,
    reasons = "Calibration evidence, unique selected winner and frozen implementation recomputed and consistent.",
    missing_handoff_fields = character(), dependencies = character(),
    formal_validation_status = "not_performed",
    interpretation = "Handoff readiness is not independent-validation passing; an explicit sealed validation plan is still required.")
}

.validate_validation_debug_design <- function(target_rule, design_spec, scenario_specs) {
  if (!identical(names(scenario_specs), c("H0", "H1"))) {
    stop("The frozen fixture requires both named reference scenarios.", call. = FALSE)
  }
  expected <- list(n_S = 68L, r_L = 28L, r_U = 45L,
    experimental_prior = c(1,1), control_prior = c(9,11), eta = .93,
    theta_L = .10, theta_U = .35, candidates = c(140L,160L,180L,189L,200L))
  validate_frozen_target_map(target_rule, expected, design_spec$manuscript_commit)
  if (!identical(target_rule$mapping$x, 29:44) ||
      !identical(target_rule$mapping$M, c(0L,0L,0L,189L,rep(140L,12L)))) {
    stop("The fixture must retain the exact manuscript illustration mapping.", call. = FALSE)
  }
  fixed <- list(kappa = .5, rho_min = .1, alpha_star = .05, xi = .5,
                cc_cap_rule = "M", source_model = "six_main_effects")
  for (name in names(fixed)) {
    if (!identical(design_spec[[name]], fixed[[name]])) {
      stop("Frozen downstream fixture setting disagrees: ", name, call. = FALSE)
    }
  }
  run <- list(seed = 1L, B = 50L, B_boot = 100L,
              mode = "single_complete_trial_debug", test_only = TRUE)
  for (name in names(scenario_specs)) {
    s <- scenario_specs[[name]]
    validate_complete_trial_inputs(target_rule, design_spec, s, run)
    if (!identical(s$scenario_id, name) || s$p0 != .45 || s$p1 != .60 ||
        s$n_H != 230L || s$lambda != .5 ||
        !identical(s$beta_X, c(.02,.12,-.15,-.02,.28,-.08))) {
      stop("Frozen generating scenario disagrees with the fixed primary fixture.", call. = FALSE)
    }
  }
  invisible(TRUE)
}

# Purpose: freeze the predeclared manuscript illustration, not a selected rule.
# Input: saved Batch 5 preparation/scenario constants and current engine paths.
# Output: a new sealed outer debug bundle; copies no patient data/RNG states.
# Existing source hashes remain archived verbatim rather than re-stamped.
make_validation_debug_fixture <- function(
    search_path = "results/batch5_debug/20261026_batch5/search_spec.rds",
    engine_source_files = .validation_engine_source_paths(),
    orchestration_source_files = .validation_orchestration_source_paths()) {
  if (!is.character(search_path) || length(search_path) != 1L || is.na(search_path) ||
      !file.exists(search_path)) stop("Supply the saved Batch 5 search specification.", call. = FALSE)
  search <- readRDS(search_path)
  if (!is.list(search) || !identical(search$schema, "tsah_hybrid_calibration_debug_v1") ||
      !identical(search$integrity_signature,
        .simulation_signature(search[setdiff(names(search), "integrity_signature")]))) {
    stop("Saved calibration-debug search integrity is invalid.", call. = FALSE)
  }
  preparation <- search$preparation
  if (!identical(preparation$preparation_signature,
      .target_rule_md5(preparation[setdiff(names(preparation), "preparation_signature")]))) {
    stop("Saved candidate preparation integrity is invalid.", call. = FALSE)
  }
  aliases <- preparation$aliases
  index <- which(aliases$eta == .93 & aliases$theta_U == .35)
  if (length(index) != 1L) stop("The exact prespecified illustration pair is unavailable.", call. = FALSE)
  pair_id <- aliases$pair_id[index]
  raw <- preparation$pair_mappings[[pair_id]]
  .validate_target_map_payload(raw)
  rule <- freeze_target_map(raw, preparation$config$manuscript_commit,
    rule_id = "validation-workflow-fixture-eta093-thetaU035-not-selected")
  design <- search$base_design_spec
  design$planning_config <- rule$config
  scenarios <- search$scenarios[c("H0", "H1")]
  .validate_validation_debug_design(rule, design, scenarios)
  engines <- trial_batch_source_fingerprints(engine_source_files)
  expected_engines <- normalizePath(.validation_engine_source_paths(), winslash = "/", mustWork = TRUE)
  if (!setequal(engines$path, expected_engines)) {
    stop("Every fixed statistical engine source must be included.", call. = FALSE)
  }
  archived <- search$source_fingerprints
  matched <- match(engines$path, archived$path)
  if (anyNA(matched) || !identical(engines$md5, archived$md5[matched])) {
    stop("The statistical engine differs from its archived calibration-debug source; compatibility needs review.", call. = FALSE)
  }
  payload <- list(schema = "tsah_frozen_validation_debug_design_v1", mode = "validation_debug",
    manuscript_commit = rule$manuscript_commit, target_rule = rule, design_spec = design,
    scenario_specs = scenarios, implementation_spec = .validation_implementation_spec(design),
    origin = list(kind = "manuscript_illustration_workflow_fixture", eta = .93,
      theta_U = .35, pair_id = pair_id, original_candidate_id = aliases$candidate_id[index],
      selected = FALSE, calibration_source_status = "debug_only_not_a_selection_source",
      mapping_scope = "all_continuation_paths_from_fixed_five_point_debug_subgrid"),
    provenance = list(calibration_search_path = normalizePath(search_path, winslash = "/"),
      calibration_search_file_md5 = unname(tools::md5sum(search_path)),
      calibration_search_signature = search$search_signature,
      archived_calibration_source_fingerprints = archived,
      engine_source_fingerprints = engines,
      orchestration_source_fingerprints = trial_batch_source_fingerprints(orchestration_source_files)),
    test_only = TRUE, not_selected = TRUE, not_calibrated = TRUE,
    formal_validation_status = "not_performed",
    qualification = "Predeclared unselected and uncalibrated workflow fixture; not a formal calibration winner.")
  payload$frozen_design_id <- paste0("validation-fixture-", substr(.simulation_signature(payload), 1L, 16L))
  payload$bundle_signature <- .simulation_signature(payload)
  validate_frozen_validation_bundle(payload)
  payload
}

# Purpose: reject tampering, changed methods/budgets or source drift before data.
# Input: one sealed outer fixture and explicit mode. Output: TRUE or input error.
validate_frozen_validation_bundle <- function(bundle, mode = "validation_debug", verify_sources = TRUE) {
  if (identical(mode, "formal_validation") &&
      is.list(bundle) && identical(bundle$schema, "tsah_frozen_calibrated_design_v1")) {
    if (!exists(".validate_frozen_calibrated_bundle", mode = "function")) {
      stop("Load the production validation bundle validator.", call. = FALSE)
    }
    return(.validate_frozen_calibrated_bundle(bundle, verify_sources))
  }
  if (!identical(mode, "validation_debug")) {
    stop("A debug fixture cannot enter formal validation.", call. = FALSE)
  }
  required <- c("schema", "mode", "manuscript_commit", "target_rule", "design_spec", "scenario_specs",
    "implementation_spec", "origin", "provenance", "test_only", "not_selected", "not_calibrated",
    "formal_validation_status", "qualification", "frozen_design_id", "bundle_signature")
  if (!is.list(bundle) || !identical(names(bundle), required) ||
      !identical(bundle$schema, "tsah_frozen_validation_debug_design_v1") ||
      !identical(bundle$mode, "validation_debug") || !identical(bundle$test_only, TRUE) ||
      !identical(bundle$not_selected, TRUE) || !identical(bundle$not_calibrated, TRUE) ||
      !identical(bundle$formal_validation_status, "not_performed") ||
      !identical(bundle$bundle_signature,
        .simulation_signature(bundle[setdiff(names(bundle), "bundle_signature")]))) {
    stop("Invalid or changed frozen validation-debug bundle.", call. = FALSE)
  }
  id_payload <- bundle[setdiff(names(bundle), c("frozen_design_id", "bundle_signature"))]
  if (!identical(bundle$frozen_design_id,
      paste0("validation-fixture-", substr(.simulation_signature(id_payload), 1L, 16L))) ||
      !identical(bundle$manuscript_commit, bundle$target_rule$manuscript_commit) ||
      !identical(bundle$manuscript_commit, bundle$design_spec$manuscript_commit)) {
    stop("Frozen design identity/source binding changed.", call. = FALSE)
  }
  origin <- bundle$origin
  if (!identical(origin$kind, "manuscript_illustration_workflow_fixture") ||
      !identical(origin$selected, FALSE) || origin$eta != .93 || origin$theta_U != .35 ||
      !identical(origin$calibration_source_status, "debug_only_not_a_selection_source")) {
    stop("Fixture origin cannot be changed into a selected/calibrated design.", call. = FALSE)
  }
  .validate_validation_debug_design(bundle$target_rule, bundle$design_spec, bundle$scenario_specs)
  if (!identical(bundle$implementation_spec, .validation_implementation_spec(bundle$design_spec))) {
    stop("Frozen implementation, review, inference or computational budget changed.", call. = FALSE)
  }
  if (!is.logical(verify_sources) || length(verify_sources) != 1L || is.na(verify_sources)) {
    stop("verify_sources must be explicit TRUE/FALSE.", call. = FALSE)
  }
  if (verify_sources) {
    for (name in c("engine_source_fingerprints", "orchestration_source_fingerprints")) {
      expected <- bundle$provenance[[name]]
      if (!identical(expected, trial_batch_source_fingerprints(expected$path))) {
        stop("Frozen validation source files changed: ", name, call. = FALSE)
      }
    }
    path <- bundle$provenance$calibration_search_path
    if (!file.exists(path) || !identical(unname(tools::md5sum(path)),
        bundle$provenance$calibration_search_file_md5)) {
      stop("Historical calibration-debug artifact changed; it cannot be restamped.", call. = FALSE)
    }
  }
  invisible(TRUE)
}
