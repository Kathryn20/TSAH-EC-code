# Stage 2 simulation adapters. Synthetic review assumptions belong to the DGP.
# Uses pre-generated candidate sequences; design rules are called without changes.

# Historical prototype compatibility helper only. The common D5 engine uses an
# explicit operational record/provider and never calls this synthetic approval.
# Purpose: apply synthetic-data provenance/harmonization review before EC credit.
# Input: screened baseline IDs and an explicit test-only review rejection flag.
# Output: eligibility and a recorded reason; covariate balance is descriptive.
prototype_ec_review <- function(screened, stage, audit = NULL,
                                reject_for_test = FALSE) {
  passed <- nrow(screened) > 0L && !reject_for_test
  reason <- if (!nrow(screened)) "empty_screened_pool" else if (reject_for_test) {
    "test_injected_usability_rejection"
  } else "synthetic_sources_harmonized_by_DGP"
  audit_event(audit, stage, "ec_usability_review",
              list(screened_ids = screened$id, eligible = passed, reason = reason,
                   outcome_information_used = FALSE))
  list(eligible = passed, reason = reason)
}

# Purpose: adapt a baseline simulation fixture to common D4-D5 design rules.
# Inputs: pre-generated baseline candidates/history, initial plan and RNG streams.
# Output: the legacy trajectory/lock/allocation shape. Candidate generation is
# outside the common design layer. This adapter explicitly supplies a synthetic
# harmonization assumption; reassess_lock_topup() itself never auto-approves ECs.
implement_stage2 <- function(data, plan, config, streams, audit = NULL,
                            faults = list()) {
  if (!is.list(data) || !all(c("historical", "trial_candidates") %in% names(data))) {
    stop("Stage 2 implementation needs historical and trial candidate baselines.",
         call. = FALSE)
  }
  historical <- prototype_baseline_view(data$historical, config)
  candidates <- prototype_baseline_view(data$trial_candidates, config)
  n_cc_plan <- plan$n_cc_plan
  .validate_design_recruitment_inputs(config$M, n_cc_plan, config$kappa,
                                       config$n_cc_cap)
  if (nrow(candidates) < config$M + config$n_cc_cap) {
    stop("The simulation adapter needs enough candidate baseline rows for its cap.",
         call. = FALSE)
  }
  initial <- design_initial_allocation(config$M, n_cc_plan,
                                       streams$allocation_initial)
  trigger <- design_checkpoint_index(initial, config$M, n_cc_plan, config$kappa)
  if (is.na(trigger)) stop("No valid operational trigger in initial quotas.", call. = FALSE)
  used <- initial[seq_len(trigger)]
  state <- design_recruitment_state(used, config$M, n_cc_plan, config$kappa,
                                    n_cc_cap = config$n_cc_cap)
  accrued <- candidates[seq_len(trigger), , drop = FALSE]
  accrued$arm <- used
  audit_event(audit, "implementation", "initial_allocation_created",
              list(n_e_target = config$M, n_cc_plan = n_cc_plan,
                   labels = initial, allocation_visibility = "internal_audit_only"))
  audit_event(audit, "operational", "trigger_reached",
              list(trigger_index = trigger, threshold_e = state$threshold_e,
                   threshold_cc = state$threshold_cc, n_e = state$n_e,
                   n_cc = state$n_cc, ids = accrued$id,
                   outcome_information_used = FALSE))
  synthetic_review <- function(screened) {
    list(eligible = TRUE, reason = "synthetic_sources_harmonized_by_DGP",
         provenance = "legacy_prototype_DGP_assumption_not_clinical_review",
         reviewed_ids = screened$id, review_stage = "operational",
         outcome_blind = TRUE)
  }
  reassessed <- reassess_lock_topup(accrued, historical, n_cc_plan, config,
    audit = audit, faults = faults, review_record = synthetic_review)
  resumed <- design_remaining_allocation(state,
    reassessed$operation$n_cc_final, streams$allocation_remaining)
  final_labels <- resumed$assignments
  trial <- candidates[seq_along(final_labels), , drop = FALSE]
  trial$arm <- final_labels
  if (sum(trial$arm == "E") != config$M ||
      sum(trial$arm == "CC") != reassessed$operation$n_cc_final ||
      !identical(head(final_labels, trigger), used)) {
    stop("Final allocation does not preserve exact quotas/assignments.", call. = FALSE)
  }
  audit_event(audit, "implementation", "enrollment_completed",
              list(n_e = config$M, n_cc = reassessed$operation$n_cc_final,
                   n_randomized = nrow(trial), labels = final_labels,
                   ids = trial$id, outcomes_available = FALSE,
                   locked_ids = reassessed$locked_ec$id))
  list(trial = trial, locked_ec = reassessed$locked_ec,
       ec_eligible = reassessed$ec_eligible, operation = reassessed$operation,
       allocation = list(initial = initial, initial_used = used,
                         initial_unused = if (trigger < length(initial)) {
                           initial[seq.int(trigger + 1L, length(initial))]
                         } else character(),
                         resumed = resumed$labels, full = final_labels,
                         trigger_index = trigger,
                         threshold_e = state$threshold_e,
                         threshold_cc = state$threshold_cc))
}
