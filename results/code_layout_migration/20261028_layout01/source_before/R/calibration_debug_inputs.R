# Fixed finite Batch 5 profile: not the manuscript's formal calibration budget.
# Source: Overleaf 3862145 Section 7 and Supplement S2; subgrid/budgets explicitly
# authorized for this implementation debug. No grid expansion or adaptive R.

# Purpose: prepare the authorized six pairs and separated fixed generating inputs.
# Input: none. Output: sealed debug search, no generated trial outcomes/selection.
build_calibration_debug_inputs <- function() {
  config <- list(n_S = 68L, r_L = 28L, r_U = 45L,
    experimental_prior = c(1, 1), control_prior = c(9, 11), theta_L = .10,
    eta_grid = c(.92, .93, .95), theta_U_grid = c(.35, .45),
    candidates = c(140L, 160L, 180L, 189L, 200L), p0 = .45, p1 = .60,
    alpha_star = .05, c0 = .05, c1 = .80, reference_c0 = .10,
    reference_c1 = .80, max_shortlist = 3L, grid_scope = "debug_subgrid",
    manuscript_commit = "386214537f8dac33967dbc7576053ab533f0e262")
  preparation <- prepare_calibration_candidates(config)
  design <- list(manuscript_commit = config$manuscript_commit,
    kappa = .50, rho_min = .10, alpha_star = .05, xi = .50,
    cc_cap_rule = "M", source_model = "six_main_effects", test_only = TRUE,
    not_calibrated = TRUE)
  scenarios <- list(H0 = prepare_simulation_scenario("H0"),
                    H1 = prepare_simulation_scenario("H1"))
  source_files <- sort(unique(c(list.files("R", pattern = "\\.R$", full.names = TRUE),
    "examples/run_hybrid_calibration_debug.R", "scripts/run_batch5_debug.R")))
  prepare_hybrid_calibration_debug(preparation, design, scenarios,
    R = 20L, B = 50L, B_boot = 100L, master_seed = 20261027L,
    search_id = "batch5_debug_20261026", source_files = source_files)
}
