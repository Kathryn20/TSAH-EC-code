# Batch12: deterministic search/RNG/resource preparation only. No patient data,
# reservoir, model fit, predictive cohort, bootstrap or trial is constructed.
# Basis: Overleaf 3862145 Sections 3--6, Section4.2 and Supplements S2/S3.

# Purpose: write ordinary preflight values with genuine JSON nulls. Input: plain
# list/data frame and path. Output: atomic JSON file. The historical audit helper
# is intentionally not changed (it formats NULL as a language/pairlist object).
.preflight12_json <- function(value, path) {
  .batch4_atomic(path, function(tmp) jsonlite::write_json(value, tmp,
    pretty = TRUE, auto_unbox = TRUE, null = "null", na = "null", digits = 16))
}

# Purpose: expose the complete explicit search and numeric budget authorized for
# this preflight. Input:none. Output: specifications, never a calibrated rule.
preflight12_specification <- function() {
  commit <- "386214537f8dac33967dbc7576053ab533f0e262"
  list(schema = "tsah_ec_calibration_preflight12_spec_v1",
    preflight_id = "batch12_preflight_20261027", calibration_id = "formal_calibration_reserved_20261027",
    mode = "preflight_only", launch_authorized = FALSE,
    search_config = .calibration_search_config(list(n_S = 68L, r_L = 28L, r_U = 45L,
      experimental_prior = c(1, 1), control_prior = c(9, 11), theta_L = .10,
      candidates = 140:200, eta_grid = (90:99)/100,
      theta_U_grid = seq.int(35L, 60L, by = 5L)/100,
      p0 = .45, p1 = .60, alpha_star = .05, c0 = .05, c1 = .80,
      reference_c0 = .10, reference_c1 = .80, max_shortlist = 3L,
      manuscript_commit = commit, grid_scope = "manuscript_grid")),
    budget = list(R = 2000L, B = 1000L, B_boot = 1000L),
    master_seed = 20261106L,
    methods = list(source_ps = "working_six_main_effects_MLE_Firth_retry",
      prediction = "original_Normal_reference_prior_shared_mu_sigma2",
      sensitivity_BB = "excluded_from_formal_primary_search",
      empirical = "benchmark_only_excluded", oracle = "excluded"),
    downstream = list(manuscript_commit = commit, kappa = .5, rho_min = .1,
      alpha_star = .05, xi = .5, cc_cap_rule = "M", source_model = "six_main_effects",
      test_only = FALSE, not_calibrated = TRUE),
    mc = list(confidence = .95, endpoint_one_sided_confidence = .975,
      null_upper_max = .05, alternative_lower_min = .80,
      denominator = "all 2000 requested slots in each candidate/scenario, including early/M=0",
      unknown = "L uses r; U uses r+u; incomplete execution cannot produce winner",
      bounds = "exact Clopper-Pearson, not Wald",
      adaptive_R_seed_threshold_or_grid_changes = FALSE,
      multiplicity_adjustment = "none; candidate-specific MC constraints, then separate independent validation"),
    selection = c("min expected H1 actual new enrollment", "max unrounded conservative H1 positive proportion r1/R",
      "min max M over all continuation paths", "min mean M including zeros", "min eta", "min theta_U"),
    scientific_interpretation = "pi0+/pi1+ include benchmark-based Stage1 early positives; not uniform ATE-null control or comparative power",
    validation = list(status = "not_planned_or_executed", requires_real_winner = TRUE,
      new_independent_streams = TRUE, streams_reserved_this_batch = FALSE))
}

# Purpose: fail before any stochastic draw or execution call in this operation.
# Input: expression. Output: value plus zero-attempt audit; caller RNG restored.
# Only deterministic L'Ecuyer state initialization/advance is permitted.
with_preflight12_no_data <- function(expr) {
  before <- if (exists(".Random.seed", .GlobalEnv, inherits = FALSE)) get(".Random.seed", .GlobalEnv) else NULL
  kind <- RNGkind(); attempts <- new.env(parent = emptyenv()); attempts$calls <- character()
  old_port <- Sys.getenv("R_PARALLEL_PORT", unset = NA_character_)
  old <- list(); guarded <- character(); traced <- character()
  globals <- c("prepare_hybrid_calibration", "make_stage2_reservoir", "consume_stage2_reservoir",
    "generate_stage1_cohort", "generate_stage2_baselines", "generate_prototype_data",
    ".prototype_draw_baselines", "draw_prototype_outcomes", "simulate_complete_trial",
    "simulate_production_trial", "run_trial_batch", "run_hybrid_calibration",
    "bootstrap_prototype_ate", "plan_ec_information", "run_fixed_input_replicate",
    "analyze_stage2", "run_independent_validation", "run_validation_debug")
  cleanup <- function() {
    for (name in guarded) assign(name, old[[name]], .GlobalEnv)
    for (name in traced) suppressMessages(untrace(name, where = if (name == "sample.int") baseenv() else asNamespace("stats")))
    if (is.na(old_port)) Sys.unsetenv("R_PARALLEL_PORT") else Sys.setenv(R_PARALLEL_PORT = old_port)
    do.call(RNGkind, as.list(kind))
    if (is.null(before)) { if (exists(".Random.seed", .GlobalEnv, inherits = FALSE)) rm(".Random.seed", envir = .GlobalEnv) }
    else assign(".Random.seed", before, .GlobalEnv)
  }
  on.exit(cleanup(), add = TRUE)
  for (name in globals) if (exists(name, .GlobalEnv, inherits = FALSE)) {
    old[[name]] <- get(name, .GlobalEnv)
    assign(name, local({ key <- name; function(...) {
      attempts$calls <- c(attempts$calls, key); stop("No-data preflight blocked: ", key, call. = FALSE)
    }}), .GlobalEnv)
    guarded <- c(guarded, name)
  }
  draws <- c("rnorm", "rbinom", "runif", "rgamma", "rchisq", "rbeta", "rexp", "rpois",
    "rhyper", "rmultinom", "rgeom", "rnbinom", "rlnorm", "rt", "rf", "rweibull", "rcauchy", "rlogis", "sample.int")
  for (name in draws) {
    where <- if (name == "sample.int") baseenv() else asNamespace("stats")
    if (inherits(get(name, where), "functionWithTrace")) stop("Preflight refuses an already-traced random primitive.")
    tracer <- local({ key <- name; function() {
      attempts$calls <- c(attempts$calls, key); stop("No-data preflight blocked random primitive: ", key, call. = FALSE)
    }})
    suppressMessages(trace(name, tracer = as.call(list(tracer)), print = FALSE, where = where))
    traced <- c(traced, name)
  }
  # parallel's ordinary namespace startup samples a socket port. Explicitly
  # setting an unused default avoids that incidental draw; no cluster is made.
  Sys.setenv(R_PARALLEL_PORT = "11000")
  invisible(loadNamespace("parallel"))
  value <- eval(substitute(expr), parent.frame())
  if (length(attempts$calls)) stop("A forbidden call was attempted, even if caught internally.")
  list(value = value, guard = list(status = "passed", attempted_forbidden_calls = as.list(attempts$calls),
    stochastic_primitives_guarded = as.list(draws), execution_functions_guarded = as.list(guarded),
    random_variates_generated = 0L, patients_generated = 0L, reservoir_generations = 0L,
    bootstrap_draws = 0L, complete_trial_executions = 0L,
    formal_calibration_executions = 0L, formal_validation_executions = 0L,
    RNG_state_reservation_only = TRUE, caller_RNG_restored_on_exit = TRUE))
}

# Purpose: include every registered batch4--11 stream, not only the old4--7
# production default. Input:none. Output: existing ledger paths; no draws.
preflight12_prior_paths <- function() {
  roots <- c("results/batch4_pilots", "results/batch5_debug", "results/batch6_debug",
    "results/batch7_debug", "results/batch8_pilot", "results/batch9_pilot",
    "results/batch10_pilot", "results/batch11_pilot", "results/calibration", "results/validation")
  paths <- unlist(lapply(roots[dir.exists(roots)], list.files, pattern = "^rng_schedule\\.csv$",
    recursive = TRUE, full.names = TRUE), use.names = FALSE)
  sort(unique(paths))
}

# Purpose: freeze requested slots only, without pretending trials exist.
# Input: exact preparation and specification. Output: unexecuted task ledger.
preflight12_requested_tasks <- function(preparation, specification) {
  .production_calibration_profile(preparation, specification$budget, "formal_calibration")
  rows <- list()
  for (id in preparation$shortlist_ids) for (scenario in c("H0", "H1")) {
    reps <- seq_len(specification$budget$R)
    namespace <- paste(specification$calibration_id, id, sep = "__")
    rows[[length(rows) + 1L]] <- data.frame(
      task_id = paste(namespace, "calibration", scenario, "formal_calibration", sprintf("%05d", reps), sep = "__"),
      candidate_id = id, rule_id = id, scenario_id = scenario, replicate_id = reps,
      R = specification$budget$R, B = specification$budget$B, B_boot = specification$budget$B_boot,
      status = "reserved_not_started", result_available = FALSE,
      rng_binding = paste(scenario, reps, sep = ":"), stringsAsFactors = FALSE)
  }
  if (length(rows)) do.call(rbind, rows) else data.frame()
}

# Purpose: check a saved preflight against its exact input/source context.
# Input: manifest, current spec and fingerprints. Output: stop or invisible TRUE.
# This is a preparation integrity lock, never a calibration qualification.
validate_preflight12_manifest <- function(manifest, specification, fingerprints) {
  if (!is.list(manifest) || !identical(manifest$schema, "tsah_ec_preflight12_manifest_v1") ||
      !identical(manifest$specification, specification) ||
      !identical(manifest$source_fingerprints, fingerprints) ||
      !identical(manifest$launch_authorized, FALSE) ||
      !is.null(manifest$selected_candidate_id) ||
      !identical(manifest$integrity_signature, .simulation_signature(
        manifest[setdiff(names(manifest), "integrity_signature")]))) stop("Changed/foreign preflight: resume refused.", call. = FALSE)
  invisible(TRUE)
}
