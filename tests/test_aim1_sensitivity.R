# Local fixtures for the prespecified factors. No formal plan or search is run.
source("R/load_aim1.R")

catalog <- aim1_sensitivity_settings()
stopifnot(identical(names(catalog), c("kappa_030", "kappa_070", "no_truncation",
  "omit_x5", "historical_minus_020", "historical_plus_020", "rho_min_025",
  "mild_baseline_shift")))
controls <- c("kappa", "rho_min", "weight_truncation", "source_covariates",
  "historical_logit_shift", "stage2_x5_mean")
primary <- .aim1_sensitivity_profile(NULL)
for (id in names(catalog)) {
  profile <- .aim1_sensitivity_profile(id)
  changed <- controls[!vapply(controls, function(key) {
    identical(profile[[key]], primary[[key]])
  }, logical(1))]
  stopifnot(length(changed) == 1L,
    identical(profile$methods, if (id == "mild_baseline_shift") c("support", "planning_only") else "support"))
}
stopifnot(inherits(tryCatch(.aim1_sensitivity_profile(c("omit_x5", "no_truncation")),
  error = identity), "error"))

cfg <- prototype_config(n_S = 70L, x = 42L, M = 80L, n_H = 300L,
  B = 3L, B_boot = 3L, seed = 29597L)
streams <- make_prototype_streams(cfg$seed)
data <- generate_prototype_data(cfg, streams)
truth <- data$truth
caller_rng <- if (exists(".Random.seed", inherits = FALSE)) .Random.seed else NULL

# Test the same packet builder used at execution with synthetic task identity.
# All baseline, outcome and statistical functions below are real.
build <- .aim1_build_packet
scope <- new.env(parent = .GlobalEnv)
environment(build) <- scope
make_packet <- function(id) {
  scope$.aim1_config <- function(plan, task) .aim1_apply_sensitivity_config(cfg, id)
  methods <- .aim1_sensitivity_profile(id)$methods
  build(list(spec = list(methods = methods), streams = list(fixture = list(shared = streams))),
    list(task_id = "fixture", truth = .aim1_apply_sensitivity_truth(truth, id)))
}
shift <- make_packet("mild_baseline_shift")
stopifnot(identical(shift$data$stage1, data$stage1),
  identical(shift$data$historical, data$historical),
  identical(shift$data$trial_candidates[setdiff(names(data$trial_candidates), "X5")],
            data$trial_candidates[setdiff(names(data$trial_candidates), "X5")]),
  identical(shift$data$trial_candidates$X5, data$trial_candidates$X5 + .10),
  identical(shift$data$truth[names(truth)], truth),
  abs(shift$data$truth$stage2_ate - .15) > 1e-6,
  abs(shift$data$truth$stage2_ate -
        diff(c(shift$data$truth$stage2_p_c, shift$data$truth$stage2_p_e))) < 1e-14,
  is.null(shift$matching_plan), !any(c("Y", "arm") %in% names(shift$data$trial_candidates)))
stable_plan <- plan_ec_information(data$stage1, data$historical, cfg, streams$planning_prediction)
stopifnot(identical(shift$support_plan$draws, stable_plan$draws),
          identical(shift$support_plan$n_cc_plan, stable_plan$n_cc_plan))
shift_methods <- .aim1_sensitivity_profile("mild_baseline_shift")$methods
shift_conduct <- .aim1_conduct_all(shift, list(spec = list(methods = shift_methods)),
  list(packet_id = "fixture"))$implementations
stopifnot(identical(names(shift_conduct), shift_methods),
  identical(shift_conduct$support$allocation$initial,
    shift_conduct$planning_only$allocation$initial),
  !is.na(shift_conduct$support$allocation$trigger_index),
  is.na(shift_conduct$planning_only$allocation$trigger_index),
  nrow(shift_conduct$planning_only$trial) == cfg$M + shift$support_plan$n_cc_plan)
null <- calibrate_prototype_truth(list(scenario = "H0", beta_X = cfg$beta_X))
stopifnot(.aim1_apply_sensitivity_truth(null, "mild_baseline_shift")$stage2_ate == 0)

stable_bank <- aim1_make_outcome_bank(data, truth, cfg, streams)
for (id in c("historical_minus_020", "historical_plus_020")) {
  altered <- .aim1_apply_sensitivity_config(cfg, id)
  bank <- aim1_make_outcome_bank(data, truth, altered, streams)
  stopifnot(identical(bank$trial, stable_bank$trial),
    identical(bank$historical$u, stable_bank$historical$u),
    max(abs(qlogis(bank$historical$p) - qlogis(stable_bank$historical$p) -
      altered$historical_logit_shift)) < 1e-12)
}

# The two shared fitting controls propagate through planning, operational lock,
# and the same final estimator used for hybrid bootstrap refits.
for (id in c("no_truncation", "omit_x5")) {
  packet <- make_packet(id)
  alter <- packet$config
  audit <- new_prototype_audit(alter)
  conduct <- implement_stage2(packet$data, packet$support_plan, alter, streams, audit)
  bank <- aim1_make_outcome_bank(packet$data, truth, alter, streams)
  outcomes <- aim1_apply_outcomes(conduct, bank, alter)
  ids <- conduct$locked_ec$id
  locked <- outcomes$historical[match(ids, outcomes$historical$id), , drop = FALSE]
  analysis <- analyze_locked_stage2(outcomes$trial, locked, ids, alter$M, alter, streams,
    n_cc_final = conduct$operation$n_cc_final, operational_eligible = conduct$ec_eligible,
    final_review = list(eligible = TRUE, outcome_blind = TRUE, reason = "synthetic",
      provenance = "sensitivity_local_fixture", reviewed_ids = ids, review_stage = "final"),
    audit = audit)
  stopifnot(conduct$ec_eligible, analysis$analysis_branch == "hybrid",
    identical(alter$covariates, cfg$covariates), identical(alter$beta_X, cfg$beta_X))
  if (id == "omit_x5") {
    for (fit in list(packet$support_plan$fit, conduct$operation$fit, analysis$fit)) {
      stopifnot(identical(fit$covariates, setdiff(cfg$covariates, "X5")))
    }
    fit_attempts <- Filter(function(event) event$event == "source_fit_attempt", audit$events)
    stopifnot(length(fit_attempts) >= 2L + alter$B_boot,
      all(vapply(fit_attempts, function(event) !"X5" %in% names(event$details$center), logical(1))))
  } else {
    stopifnot(identical(conduct$operation$weights$weights, conduct$operation$weights$raw),
      identical(analysis$weights$weight, analysis$weights$raw_weight))
    weight_events <- Filter(function(event) event$event == "source_weights",
      c(packet$shared_audit_events, audit$events))
    stopifnot("planning" %in% vapply(weight_events, `[[`, "", "stage"),
      length(weight_events) >= 3L, all(vapply(weight_events, function(event) {
        is.na(event$details$truncation_lower) && is.na(event$details$truncation_upper)
      }, logical(1))))
  }
}

for (id in c("kappa_030", "kappa_070")) {
  alter <- .aim1_apply_sensitivity_config(cfg, id)
  labels <- design_initial_allocation(cfg$M, stable_plan$n_cc_plan, streams$allocation_initial)
  index <- design_checkpoint_index(labels, cfg$M, stable_plan$n_cc_plan, alter$kappa)
  if (id == "kappa_030") earlier <- index else stopifnot(index > earlier)
}
rho <- .aim1_apply_sensitivity_config(cfg, "rho_min_025")$rho_min
stopifnot(prototype_cc_requirement(cfg$M, rho, cfg$M) == ceiling(.25 * cfg$M),
  mix_prototype_ate(1L, 0L, rep(0L, 4L), rep(1, 4L), rho)$omega_ec == .75,
  identical(if (exists(".Random.seed", inherits = FALSE)) .Random.seed else NULL, caller_rng))
cat("PASS: Aim 1 one-factor sensitivities, outcome pairing, and shared analysis controls\n")
