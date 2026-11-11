# Single complete-trial DGP support. No outer loop, calibration or sensitivity
# runner. Existing fixed-input data/streams remain unchanged.
# Source: Overleaf template.tex at 3862145, Section 7 lines 993-1036, 1085;
# Supplement S2 lines 1237-1239 (joint Stage 1 baselines and responses).

.simulation_fields <- function(x, required, name) {
  if (!is.list(x) || is.data.frame(x) || is.null(names(x)) ||
      anyNA(names(x)) || any(!nzchar(names(x))) || anyDuplicated(names(x)) ||
      !all(required %in% names(x))) {
    stop(name, " must provide every explicitly named required field.", call. = FALSE)
  }
  invisible(TRUE)
}

.simulation_count <- function(x, name, lower = 0L, upper = .Machine$integer.max) {
  if (!is.numeric(x) || is.complex(x) || length(x) != 1L || !is.finite(x) ||
      x != floor(x) || x < lower || x > upper) {
    stop(name, " must be one finite integer in [", lower, ",", upper, "].", call. = FALSE)
  }
  as.integer(x)
}

.simulation_probability <- function(x, name, open = FALSE) {
  if (!is.numeric(x) || is.complex(x) || length(x) != 1L || !is.finite(x) ||
      x < 0 || x > 1 || (open && (x == 0 || x == 1))) {
    stop(name, " must be one finite ", if (open) "open " else "", "probability.", call. = FALSE)
  }
  as.numeric(x)
}

.simulation_signature <- function(payload) {
  path <- tempfile("simulation-scenario-", fileext = ".bin")
  on.exit(unlink(path), add = TRUE)
  writeBin(serialize(payload, NULL, version = 3L), path)
  result <- unname(tools::md5sum(path))
  if (length(result) != 1L || is.na(result)) {
    stop("Cannot calculate the simulation-scenario integrity signature.", call. = FALSE)
  }
  result
}

.simulation_streams <- function(streams, required) {
  .simulation_fields(streams, required, "streams")
  for (name in required) {
    stream <- streams[[name]]
    if (!is.numeric(stream) || is.complex(stream) || length(stream) != 7L ||
        any(!is.finite(stream)) || any(stream != floor(stream)) ||
        any(abs(stream) > .Machine$integer.max) || stream[1L] != 10407L ||
        all(stream[2:4] == 0) || all(stream[5:7] == 0)) {
      stop("Invalid complete-trial RNG stream: ", name, call. = FALSE)
    }
  }
  invisible(TRUE)
}

# Purpose: append a Stage 1 outcome stream without changing the ten old streams.
# Input: one seed accepted by the existing prototype stream factory.
# Output: its identical ten named streams, followed by stage1_outcomes.
# Source: Section 7 joint Stage 1 generation, template.tex lines 1085/1237.
make_complete_trial_streams <- function(seed) {
  .simulation_count(seed, "seed", 1L)
  streams <- make_prototype_streams(seed)
  original_names <- c("stage1_baselines", "historical_baselines", "trial_baselines",
    "planning_prediction", "allocation_initial", "allocation_remaining",
    "trial_outcomes", "historical_outcomes", "bootstrap_hybrid", "bootstrap_cc")
  if (!identical(names(streams), original_names)) {
    stop("The legacy stream factory changed; review complete-trial stream compatibility.", call. = FALSE)
  }
  streams[["stage1_outcomes"]] <- parallel::nextRNGStream(streams[["bootstrap_cc"]])
  streams
}

# Purpose: prepare a stable-baseline primary DGP with fixed scenario-level truth.
# Input: H0/H1, historical pool/mixing parameters, marginal reference risks and
# six prognostic coefficients; no planning prior or realized Stage 1 response.
# Output: ordinary list with explicit parameters, fixed truth and integrity ID.
# p1 is the reference alternative target; under H0 truth$p1 is p0 instead.
# Source: template.tex lines 993-1036, especially fixed coefficients at 1035.
prepare_simulation_scenario <- function(scenario = "H1", n_H = 300L,
                                        lambda = .50, p0 = .45, p1 = .60,
                                        beta_X = c(.02, .12, -.15, -.02, .28, -.08)) {
  if (!is.character(scenario) || length(scenario) != 1L || is.na(scenario) ||
      !scenario %in% c("H0", "H1")) stop("scenario must be H0 or H1.", call. = FALSE)
  n_H <- .simulation_count(n_H, "n_H")
  lambda <- .simulation_probability(lambda, "lambda")
  p0 <- .simulation_probability(p0, "p0", TRUE)
  p1 <- .simulation_probability(p1, "p1", TRUE)
  if (!is.numeric(beta_X) || is.complex(beta_X) || length(beta_X) != 6L ||
      any(!is.finite(beta_X))) stop("beta_X must contain six finite coefficients.", call. = FALSE)
  beta_X <- as.numeric(beta_X)
  truth <- calibrate_prototype_truth(list(scenario = scenario, beta_X = beta_X,
                                         p0 = p0, p1 = p1))
  payload <- list(scenario_id = scenario, scenario = scenario, n_H = n_H,
    lambda = lambda, p0 = p0, p1 = p1, beta_X = beta_X,
    baseline_profile = "manuscript_stable_primary_six_covariates_v1",
    truth = truth, status = "prepared_data_generating_scenario",
    design_calibration_status = "not_performed")
  out <- c(payload, list(scenario_signature = .simulation_signature(payload)))
  validate_simulation_scenario(out)
  out
}

# Purpose: reject changed, malformed or unsupported scenario specifications.
# Input: the ordinary scenario list returned above.
# Output: invisible TRUE; does not solve coefficients or draw random data.
# Source: fixed per-scenario coefficients, template.tex line 1035.
validate_simulation_scenario <- function(scenario) {
  required <- c("scenario_id", "scenario", "n_H", "lambda", "p0", "p1", "beta_X",
    "baseline_profile", "truth", "status", "design_calibration_status", "scenario_signature")
  .simulation_fields(scenario, required, "scenario")
  if (!identical(names(scenario), required) ||
      !is.character(scenario[["scenario"]]) || length(scenario[["scenario"]]) != 1L ||
      is.na(scenario[["scenario"]]) || !scenario[["scenario"]] %in% c("H0", "H1") ||
      !identical(scenario[["scenario_id"]], scenario[["scenario"]]) ||
      !identical(scenario[["baseline_profile"]], "manuscript_stable_primary_six_covariates_v1") ||
      !identical(scenario[["status"]], "prepared_data_generating_scenario") ||
      !identical(scenario[["design_calibration_status"]], "not_performed")) {
    stop("Unsupported simulation scenario: only the stable primary DGP is implemented.", call. = FALSE)
  }
  .simulation_count(scenario[["n_H"]], "scenario n_H")
  .simulation_probability(scenario[["lambda"]], "scenario lambda")
  .simulation_probability(scenario[["p0"]], "scenario p0", TRUE)
  .simulation_probability(scenario[["p1"]], "scenario p1", TRUE)
  beta <- scenario[["beta_X"]]
  if (!is.numeric(beta) || is.complex(beta) || length(beta) != 6L || any(!is.finite(beta))) {
    stop("Invalid scenario beta_X.", call. = FALSE)
  }
  truth <- scenario[["truth"]]
  .simulation_fields(truth, c("beta0", "betaT", "beta_X", "p0", "p1", "tau", "achieved", "calibration"),
                     "scenario truth")
  scalars <- c(truth[["beta0"]], truth[["betaT"]], truth[["p0"]], truth[["p1"]], truth[["tau"]])
  if (any(!vapply(truth[c("beta0", "betaT", "p0", "p1", "tau")],
      function(x) is.numeric(x) && !is.complex(x) && length(x) == 1L && is.finite(x), logical(1))) ||
      length(scalars) != 5L || !identical(truth[["beta_X"]], beta)) {
    stop("Scenario truth contains invalid or inconsistent coefficients.", call. = FALSE)
  }
  actual_e <- if (identical(scenario[["scenario"]], "H0")) scenario[["p0"]] else scenario[["p1"]]
  achieved <- truth[["achieved"]]
  if (truth[["p0"]] != scenario[["p0"]] || truth[["p1"]] != actual_e ||
      abs(truth[["tau"]] - (actual_e - scenario[["p0"]])) > 1e-12 ||
      (identical(scenario[["scenario"]], "H0") && truth[["betaT"]] != 0) ||
      !is.numeric(achieved) || is.complex(achieved) || length(achieved) != 2L ||
      any(!is.finite(achieved)) || max(abs(achieved - c(scenario[["p0"]], actual_e))) > 1e-9) {
    stop("Scenario truth does not match its declared marginal risks.", call. = FALSE)
  }
  signature <- scenario[["scenario_signature"]]
  payload <- scenario[setdiff(names(scenario), "scenario_signature")]
  if (!is.character(signature) || length(signature) != 1L || is.na(signature) ||
      !identical(signature, .simulation_signature(payload))) {
    stop("Simulation scenario changed after preparation; prepare a new explicit scenario.", call. = FALSE)
  }
  invisible(TRUE)
}

# Purpose: jointly generate Stage 1 baselines and individual treated responses.
# Input: explicit n_S, prepared scenario and complete-trial named streams.
# Output: id/X1..X6/response_probability/Y data.frame; caller computes x=sum(Y).
# Source: template.tex lines 1034-1036, 1085 and 1237-1239.
generate_stage1_cohort <- function(n_S, scenario, streams, audit = NULL) {
  n_S <- .simulation_count(n_S, "n_S", 1L)
  validate_simulation_scenario(scenario)
  .simulation_streams(streams, c("stage1_baselines", "stage1_outcomes"))
  cohort <- with_prototype_rng(streams[["stage1_baselines"]],
    .prototype_draw_baselines(n_S, "S1"))
  truth <- scenario[["truth"]]
  linear <- drop(as.matrix(cohort[paste0("X", 1:6)]) %*% truth[["beta_X"]])
  eta <- truth[["beta0"]] + truth[["betaT"]] + linear
  probability <- stats::plogis(eta)
  if (any(!is.finite(eta)) || any(!is.finite(probability))) {
    stop("Generating Stage 1 response probabilities are unavailable.", call. = FALSE)
  }
  cohort[["response_probability"]] <- probability
  cohort[["Y"]] <- with_prototype_rng(streams[["stage1_outcomes"]],
    stats::rbinom(n_S, 1L, probability))
  validate_prototype_baselines(cohort, list(covariates = paste0("X", 1:6)))
  audit_event(audit, "stage1_generation", "joint_stage1_cohort_generated", list(
    n_S = n_S, scenario_id = scenario[["scenario_id"]],
    joint_baselines_and_outcomes = TRUE, treatment = "E",
    coefficients_fixed_at_scenario_level = TRUE))
  cohort
}

# Purpose: generate historical candidates and Stage 2 baseline capacity only.
# Input: explicit M, prepared stable scenario and existing historical/trial streams.
# Output: historical baselines (fixed n_H) and 2*M candidate baseline rows;
# neither frame contains outcomes or implies actual randomized enrollment.
# Source: template.tex lines 994-1000, 1040, 1085.
generate_stage2_baselines <- function(M, scenario, streams, audit = NULL) {
  M <- .simulation_count(M, "M", 1L, floor(.Machine$integer.max / 2))
  validate_simulation_scenario(scenario)
  .simulation_streams(streams, c("historical_baselines", "trial_baselines"))
  historical <- with_prototype_rng(streams[["historical_baselines"]], {
    shifted <- stats::rbinom(scenario[["n_H"]], 1L, 1 - scenario[["lambda"]]) == 1L
    rows <- .prototype_draw_baselines(scenario[["n_H"]], "H", shifted)
    rows[["hist_component"]] <- ifelse(shifted, "shifted", "trial_aligned")
    rows
  })
  trial_candidates <- with_prototype_rng(streams[["trial_baselines"]],
    .prototype_draw_baselines(2L * M, "T"))
  for (frame in list(historical, trial_candidates)) {
    validate_prototype_baselines(frame, list(covariates = paste0("X", 1:6)))
  }
  audit_event(audit, "stage2_generation", "baseline_capacity_generated", list(
    M = M, n_historical = nrow(historical), n_trial_candidates = nrow(trial_candidates),
    candidate_capacity_not_actual_enrollment = TRUE,
    scenario_id = scenario[["scenario_id"]], outcomes_generated = FALSE))
  list(historical = historical, trial_candidates = trial_candidates)
}

# Purpose: adapt explicit complete-trial inputs to existing Stage 2 interfaces.
# Input: fixed design/rule metadata, prepared scenario, debug run controls, x/M.
# Output: validated flat compatibility config with ALL scientific inputs replaced;
# no DGP draws, Stage 1 regeneration, mapping selection or calibration is done.
# Source: Sections 3-6 and Section 7 lines 979, 1035, 1071-1089.
make_stage2_compat_config <- function(design_spec, scenario, run_spec, x, M) {
  .simulation_fields(design_spec, c("planning_config", "manuscript_commit", "kappa",
    "rho_min", "alpha_star", "xi", "source_model", "cc_cap_rule"), "design_spec")
  .simulation_fields(run_spec, c("seed", "B", "B_boot", "mode"), "run_spec")
  validate_simulation_scenario(scenario)
  planning <- .target_planning_config(design_spec[["planning_config"]])
  commit <- .target_rule_commit(design_spec[["manuscript_commit"]])
  if (!identical(design_spec[["source_model"]], "six_main_effects") ||
      !identical(design_spec[["cc_cap_rule"]], "M")) {
    stop("The compatibility interface retains six main effects and CC cap=M.", call. = FALSE)
  }
  if (!identical(run_spec[["mode"]], "single_complete_trial_debug")) {
    stop("Only single_complete_trial_debug mode is implemented here.", call. = FALSE)
  }
  if (!is.null(run_spec[["test_only"]]) && !identical(run_spec[["test_only"]], TRUE)) {
    stop("The complete-trial compatibility interface is test-only.", call. = FALSE)
  }
  .simulation_count(run_spec[["seed"]], "seed", 1L)
  .simulation_count(run_spec[["B"]], "B", 1L)
  .simulation_count(run_spec[["B_boot"]], "B_boot", 2L)
  M <- .simulation_count(M, "M", 1L, floor(.Machine$integer.max / 2))
  gate <- stage1_gate(x, planning[["n_S"]], planning[["r_L"]], planning[["r_U"]])
  if (!gate[["is_continuation"]] || !M %in% planning[["candidates"]]) {
    stop("Stage 2 compatibility requires continuation x and M in the declared grid.", call. = FALSE)
  }
  # Copy legacy numerical defaults, then explicitly replace every scientific
  # setting. In particular n_S/r_L/r_U never come from historical n_S=49 defaults.
  config <- prototype_config()
  replacements <- list(scenario = scenario[["scenario"]],
    n_S = planning[["n_S"]], r_L = planning[["r_L"]], r_U = planning[["r_U"]],
    x = gate[["x"]], M = M, p0 = scenario[["p0"]], p1 = scenario[["p1"]],
    n_H = scenario[["n_H"]], lambda = scenario[["lambda"]], beta_X = scenario[["beta_X"]],
    covariates = paste0("X", 1:6), kappa = design_spec[["kappa"]],
    rho_min = design_spec[["rho_min"]], alpha_star = design_spec[["alpha_star"]],
    xi = design_spec[["xi"]], n_cc_cap = M, B = as.integer(run_spec[["B"]]),
    B_boot = as.integer(run_spec[["B_boot"]]), seed = as.integer(run_spec[["seed"]]),
    manuscript_commit = commit, run_type = run_spec[["mode"]],
    target_status = "not_calibrated", test_only = TRUE,
    input_interpretation = paste("Stage 1 baselines and responses were jointly generated;",
      "the realized response count determines the gate and explicit mapping lookup."),
    budget_interpretation = "Single-trial debug controls only; not production budgets.",
    planning_config = planning, source_model = design_spec[["source_model"]],
    cc_cap_rule = design_spec[["cc_cap_rule"]],
    simulation_scenario_id = scenario[["scenario_id"]],
    simulation_scenario_signature = scenario[["scenario_signature"]])
  for (name in names(replacements)) config[[name]] <- replacements[[name]]
  validate_prototype_config(config)
  config
}
