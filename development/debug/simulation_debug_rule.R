# Complete-trial debug inputs only. This builder does not generate Stage 1,
# observe x, query a realized path, compare rules, or certify calibration.

# Purpose: prepare one version-bound, genuine-PreP planning rule and separated
# design/scenario/run inputs for a single complete-trial debugging run.
# Inputs: seed, small debug prediction/bootstrap budgets, and H0/H1 scenario ID.
# Output: target_rule/design_spec/scenario_spec/run_spec plus an explicit
# test_only_single_candidate_not_calibrated qualification. The rule covers all
# sixteen n_S=68 continuation counts, but searches only candidate m=140 from
# the manuscript's larger 140:200 grid. Actual M must later be queried from the
# frozen mapping after jointly generated Stage 1 outcomes determine x.
build_complete_trial_debug_inputs <- function(seed = 20261026L, B = 50L,
                                               B_boot = 100L,
                                               scenario_id = "H1") {
  prototype_count(seed, "seed", 1L)
  prototype_count(B, "B", 1L)
  prototype_count(B_boot, "B_boot", 2L)
  if (!is.character(scenario_id) || length(scenario_id) != 1L ||
      is.na(scenario_id) || !scenario_id %in% c("H0", "H1")) {
    stop("The complete-trial debug example requires scenario_id H0 or H1.",
         call. = FALSE)
  }
  for (name in c("build_design_target_map", "freeze_target_map",
                  "prepare_simulation_scenario")) {
    if (!exists(name, mode = "function", inherits = TRUE)) {
      stop("Load the simulation/design modules before building debug inputs: ",
           name, call. = FALSE)
    }
  }
  manuscript_commit <- "386214537f8dac33967dbc7576053ab533f0e262"
  mapping <- build_design_target_map(
    n_S = 68L, r_L = 28L, r_U = 45L,
    experimental_prior = c(1, 1), control_prior = c(9, 11),
    eta = .93, theta_L = .10, theta_U = .35, candidates = 140L)
  target_rule <- freeze_target_map(mapping, manuscript_commit,
    rule_id = "test-only-single-candidate-M140-not-calibrated-386214537f8d")
  # The strict frozen-rule schema deliberately is not extended with ad-hoc
  # flags. Its supported rule_id and not_calibrated status carry this warning;
  # the outer design/run specifications contain explicit test_only markers.
  design_spec <- list(planning_config = target_rule$config,
    manuscript_commit = manuscript_commit, kappa = .50, rho_min = .10,
    alpha_star = .05, xi = .50, cc_cap_rule = "M",
    source_model = "six_main_effects", test_only = TRUE,
    not_calibrated = TRUE,
    debug_rule_scope = "one_candidate_m140_from_formal_140_to_200_grid")
  scenario_spec <- prepare_simulation_scenario(scenario_id, n_H = 230L)
  run_spec <- list(seed = seed, B = B, B_boot = B_boot,
    mode = "single_complete_trial_debug", test_only = TRUE,
    not_calibrated = TRUE)
  list(target_rule = target_rule, design_spec = design_spec,
       scenario_spec = scenario_spec, run_spec = run_spec,
       qualification = "test_only_single_candidate_not_calibrated")
}
