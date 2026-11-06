# A new prespecified comparison contract, approved 2026-11-05. This is separate
# from the package's immutable manuscript-primary search qualification. All
# statistical arithmetic and fresh production trial execution use tsahec 0.1.0.
# No function unlocks or replaces the package's primary production validator.

comparison_spec <- function() {
  list(specification_id = "range_comparison_121_180_eta090_095_R2000_v1",
    role = "prespecified_comparison_calibration", version = 1L,
    search_config = cmp_kernel(".calibration_search_config")(list(
      n_S = 68L, r_L = 28L, r_U = 45L, experimental_prior = c(1, 1),
      control_prior = c(9, 11), theta_L = .10, candidates = 121:180,
      eta_grid = (90:95)/100, theta_U_grid = (7:12)/20, p0 = .45, p1 = .60,
      alpha_star = .05, c0 = .05, c1 = .80, reference_c0 = .10,
      reference_c1 = .80, max_shortlist = 3L,
      manuscript_commit = "386214537f8dac33967dbc7576053ab533f0e262",
      # Legacy map-builder enum means non-primary grid. Full comparison scope
      # is defined above; this field alone never confers search qualification.
      grid_scope = "debug_subgrid")),
    budget = list(R = 2000L, B = 1000L, B_boot = 1000L), confidence = .95,
    validation_R = 0L, report_x = 41L,
    reserved_unexecuted_pilot = list(seed = 2026110552L, R = 50L),
    selection_rule = "H1_enrollment_then_minus_pi1_then_maxM_meanM_eta_thetaU_unrounded")
}

# Purpose: qualify only this complete prespecified comparison, before data/RNG.
# Input: complete preparation, downstream rules/scenarios and fixed budget.
# Output: validation only; no mapping generation or statistical modification.
comparison_profile <- function(preparation, design, scenarios, budget) {
  spec <- comparison_spec()
  cmp_kernel("validate_calibration_preparation")(preparation)
  if (!identical(preparation$config, spec$search_config) ||
      preparation$threshold_pair_count != 36L || !identical(budget, spec$budget)) {
    stop("Comparison requires the entire frozen 36-pair M121:180 search and R2000/B1000/bootstrap1000.")
  }
  cmp_kernel(".production_budget")(budget, formal = TRUE, purpose = "calibration")
  cmp_kernel(".production_kernel_design")(design, FALSE)
  if (!identical(design$manuscript_commit, spec$search_config$manuscript_commit)) stop("Comparison manuscript basis differs.")
  cmp_kernel(".production_primary_downstream_profile")(design, scenarios)
  for (id in names(scenarios)) if (scenarios[[id]]$p0 != .45 || scenarios[[id]]$p1 != .60 ||
      !identical(scenarios[[id]]$scenario_id, id)) stop("Comparison reference scenario differs.")
  invisible(TRUE)
}

comparison_validate_search <- function(search, verify_sources = TRUE) {
  if (!is.list(search) || !identical(search$schema, "tsahec_comparison_calibration_search_v1") ||
      !identical(search$role, comparison_spec()$role) ||
      !identical(search$specification, comparison_spec()) ||
      !identical(search$mode, "formal_calibration") || !identical(search$test_only, FALSE) ||
      !identical(search$unit_test, FALSE) ||
      !identical(search$integrity_signature, cmp_kernel(".simulation_signature")(
        search[setdiff(names(search), "integrity_signature")]))) stop("Comparison search identity/qualification changed.")
  payload <- search[setdiff(names(search), c("search_signature", "batches", "integrity_signature"))]
  if (!identical(search$search_signature, cmp_kernel(".simulation_signature")(payload))) stop("Comparison search payload changed.")
  comparison_profile(search$preparation, search$base_design_spec, search$scenarios, search$budget)
  cmp_kernel(".production_require_source_coverage")(search$source_fingerprints)
  if (!identical(names(search$batches), search$preparation$shortlist_ids)) stop("Comparison omits shortlisted candidates.")
  if (verify_sources && (!identical(search$source_fingerprints, server_fingerprint(search$source_fingerprints$path)) ||
      !identical(search$runtime_environment, cmp_kernel(".batch4_environment")()))) stop("Comparison code/runtime drift.")
  for (id in names(search$batches)) {
    batch <- search$batches[[id]]; cmp_kernel(".batch4_validate")(batch, verify_sources)
    candidate <- search$preparation$candidates[[id]]
    design <- search$base_design_spec; design$planning_config <- candidate$target_rule$config
    context <- batch$production_context
    cmp_kernel(".production_validate_context")(context, "calibration", candidate$target_rule)
    actual_schedule <- batch$rng_schedule; rownames(actual_schedule) <- NULL
    expected_schedule <- search$rng_schedule; rownames(expected_schedule) <- NULL
    if (!identical(batch$target_rule, candidate$target_rule) || !identical(batch$design_spec, design) ||
        !identical(batch$scenarios, search$scenarios) || !identical(batch$phase, "calibration") ||
        !identical(batch$test_only, FALSE) || !is.null(batch$calibration_context) ||
        !identical(batch$profiles, data.frame(profile_id = "comparison_calibration", R = 2000L, B = 1000L, B_boot = 1000L)) ||
        !identical(batch$source_fingerprints, search$source_fingerprints) ||
        !identical(batch$runtime_environment, search$runtime_environment) ||
        !identical(batch$master_seed, search$master_seed) ||
        !identical(context$purpose, "calibration") || !identical(context$mode, "formal_calibration") ||
        !identical(context$test_only, FALSE) || !identical(context$calibration_role, search$role) ||
        !identical(context$comparison_specification, search$specification$specification_id) ||
        !identical(context$calibration_id, search$calibration_id) ||
        !identical(context$candidate_id, id) || !identical(context$search_signature, search$search_signature) ||
        !identical(context$budget, search$budget) || !identical(context$source_fingerprints, search$source_fingerprints) ||
        !identical(batch$streams, search$streams) || !identical(context$streams, search$streams) ||
        !identical(actual_schedule, expected_schedule) || !identical(context$rng_schedule, search$rng_schedule) ||
        !identical(context$shared_reservoirs, search$shared_reservoirs) || nrow(batch$tasks) != 4000L ||
        any(batch$tasks$B != 1000L | batch$tasks$B_boot != 1000L) ||
        any(batch$tasks$profile_id != "comparison_calibration")) stop("Comparison batch/context differs from its complete frozen search.")
  }
  invisible(TRUE)
}

# Pure arithmetic only. The package's original unqualified calculation object
# is retained unchanged. Search qualification comes from NEW fresh execution
# evidence and the comparison profile, never from relabeling old debug output.
comparison_recompute <- function(search, records, execution_complete) {
  cmp_kernel(".validate_handoff_records")(search, records)
  metadata <- cmp_kernel(".handoff_metadata")(search)
  core <- cmp_kernel(".calibration_handoff_selection_core")(records, metadata,
    execution_complete, search$preparation$config$c0, search$preparation$config$c1, .95)
  complete <- isTRUE(execution_complete) && (!nrow(records) || all(records$status == "completed"))
  selected <- if (complete) core$selection$selected_candidate_id else NULL
  list(status = if (!complete) "incomplete_execution" else if (is.null(selected)) "no_admissible_design" else "completed_with_winner",
    selected_candidate_id = selected, search_complete = complete,
    arithmetic = core, role = "prespecified_comparison_calibration", validation_status = "not_performed")
}

comparison_summary <- function(search, records) {
  if (!nrow(records)) return(data.frame())
  groups <- tsahec::summarize_trial_records(records)$groups
  do.call(rbind, lapply(seq_len(nrow(groups)), function(i) {
    g <- groups[i, , drop = FALSE]
    candidate <- search$preparation$candidates[[g$rule_id]]
    if (is.null(candidate)) stop("Unknown comparison candidate in summary.")
    map <- candidate$target_rule$mapping
    bound <- cmp_kernel("cp_program_bounds")(g$positive_count, g$decisions_unknown, g$R_requested)
    data.frame(candidate_id = g$rule_id, eta = candidate$eta, theta_U = candidate$theta_U,
      M_at_x41 = map$M[match(41L, map$x)], scenario_id = g$scenario_id,
      R_requested = g$R_requested, R_completed = g$R_completed,
      stage2_started = g$R_stage2_entered, early_positive = g$stage1_positive_count,
      ate_positive = g$stage2_positive_count, early_contribution = g$stage1_positive_probability,
      ate_contribution = g$stage2_positive_probability, positive_count = g$positive_count,
      pi_plus = bound$point, mcse = g$positive_mcse, mc_lower = bound$L, mc_upper = bound$U,
      decisions_unknown = g$decisions_unknown, mean_new_enrollment = g$expected_total_enrollment,
      role = search$role, test_only = FALSE, validation_status = "not_performed")
  }))
}

# Deliberately a distinct schema: primary validation cannot silently accept a
# comparison-grid winner. A later validation task must explicitly support it.
comparison_freeze_winner <- function(search, decision, evidence_signature) {
  comparison_validate_search(search)
  id <- decision$selected_candidate_id
  if (is.null(id)) return(NULL)
  if (!identical(decision$status, "completed_with_winner") || !isTRUE(decision$search_complete) ||
      !id %in% search$preparation$shortlist_ids || !is.character(evidence_signature) ||
      length(evidence_signature) != 1L || is.na(evidence_signature) ||
      !grepl("^[0-9a-f]{32}$", evidence_signature)) stop("Comparison freeze requires a complete verified selection and evidence signature.")
  rule <- search$preparation$candidates[[id]]$target_rule
  design <- search$base_design_spec; design$planning_config <- rule$config
  implementation <- cmp_kernel(".validation_implementation_spec")(design)
  implementation$B <- search$budget$B; implementation$B_boot <- search$budget$B_boot
  payload <- list(schema = "tsahec_frozen_comparison_winner_v1", role = search$role,
    specification = search$specification, calibration_id = search$calibration_id,
    selected_candidate_id = id, target_rule = rule, design_spec = design,
    scenario_specs = search$scenarios, budget = search$budget, implementation_spec = implementation,
    source_fingerprints = search$source_fingerprints,
    runtime_environment = search$runtime_environment, search_signature = search$search_signature,
    evidence_signature = evidence_signature, validation_status = "not_performed",
    primary_validation_compatible = FALSE)
  payload$signature <- cmp_kernel(".simulation_signature")(payload)
  payload
}
