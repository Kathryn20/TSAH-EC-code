# From the project root, source this file to configure and review Aim 2.
# Section 7.1, Section 7.3 and Supplement S2. No trial runner is loaded.

# Return the reviewed settings and the three inputs for a future deployment.
aim2_n70_calibration_config <- function(output_dir, calibration_seed, rng_registry_dir) {
  reference_file <- "user/aim2_reference_n70.R"
  if (!file.exists(reference_file)) stop("Run from the TSAH-EC project root.", call. = FALSE)
  reference <- new.env(parent = baseenv())
  sys.source(reference_file, envir = reference)
  ref <- reference$aim2_n70_reference_config()

  if (!is.numeric(calibration_seed) || is.complex(calibration_seed) ||
      length(calibration_seed) != 1L || !is.finite(calibration_seed) ||
      calibration_seed < 1 || calibration_seed > .Machine$integer.max ||
      calibration_seed != floor(calibration_seed)) {
    stop("Supply a prespecified positive integer calibration seed.", call. = FALSE)
  }
  if (!is.character(output_dir) || length(output_dir) != 1L || is.na(output_dir) ||
      !nzchar(output_dir) || !is.character(rng_registry_dir) ||
      length(rng_registry_dir) != 1L || is.na(rng_registry_dir) || !nzchar(rng_registry_dir)) {
    stop("Supply one review output directory and one prior RNG registry directory.", call. = FALSE)
  }
  rng_registry_dir <- path.expand(rng_registry_dir)
  if (!dir.exists(rng_registry_dir)) stop("Prior RNG registry directory must exist.", call. = FALSE)

  list(
    source = list(reviewed_manuscript = "1ee44925f8d6cf410d804836fca58b1fac3d81d8",
                  reference_search_manuscript = ref$manuscript_commit,
                  supported_formal_profile = "386214537f8dac33967dbc7576053ab533f0e262"),
    stage1 = ref[c("n_S", "r_L", "r_U")],
    scenarios = list(p_E_H0 = ref$p0, p_E_H1 = ref$p1, p_C = ref$p0,
                     n_H = ref$n_H, lambda = .50, stable_trial_baselines = TRUE,
                     historical_outcome_shift = 0, beta_X = c(.02, .12, -.15, -.02, .28, -.08)),
    planning = ref[c("experimental_prior", "control_prior", "eta_grid", "theta_U_grid", "theta_L")],
    exploratory_reference = list(floor_grid = ref$floor_grid, M_max = max(ref$M_range),
                                 null_max = ref$c0, alternative_min = ref$c1),
    formal_reference_screen = list(null_max = .10, alternative_min = .80, shortlist_max = 3L,
                                   candidate_universe = "pending_formal_freeze"),
    stage2 = list(screening = "support", source_ps = "six_main_effects", prediction = "Normal",
                  kappa = .50, rho_min = .10, xi = .50, cc_cap_rule = "M", alpha_star = ref$alpha_star),
    calibration = list(R_per_rule_per_scenario = 2000L, B = 1000L, B_boot = 1000L,
                       mc_method = "Clopper-Pearson", one_sided_confidence = .975,
                       U0_max = .05, L1_min = .80),
    independent_validation = list(R_per_scenario = 5000L, B = 1000L, B_boot = 1000L,
                                  separate_seed_required = TRUE),
    report = list(x_for_aim1 = ref$x_report),
    run = list(output_dir = path.expand(output_dir), calibration_seed = as.integer(calibration_seed),
               rng_registry_dir = normalizePath(rng_registry_dir, winslash = "/", mustWork = TRUE))
  )
}

# Save a readable specification and readiness report in a new review directory.
# This does not create a formal plan, allocate streams or start a trial.
review_aim2_n70_calibration <- function(config) {
  if (!is.list(config) || !is.list(config$run) ||
      !identical(config, do.call(aim2_n70_calibration_config, config$run))) {
    stop("Use the unmodified settings returned by aim2_n70_calibration_config().", call. = FALSE)
  }
  readiness <- data.frame(
    check = c("manuscript_settings", "formal_candidate_universe", "formal_profile",
              "rng_overlap", "independent_validation"),
    status = c("reviewed", "pending_formal_freeze", "blocked_legacy_profile",
               "not_checked", "no_qualified_n70_winner"),
    detail = c("Sections 7.1 and 7.3, Supplement S2",
               "Freeze the formal candidate universe and preparation before hybrid evaluation.",
               "Current production qualification binds n_S=68, n_H=230 and a single M grid.",
               "Seed and registry path recorded for future stream allocation.",
               "Requires a winner supported by matching formal calibration evidence.")
  )
  values <- unlist(lapply(config, lapply, paste, collapse = ","))
  configuration <- data.frame(parameter = names(values), value = unname(values))
  out <- config$run$output_dir
  if (file.exists(out) || !dir.create(out, recursive = TRUE, showWarnings = FALSE)) {
    stop("Use a new writable review output directory: ", out, call. = FALSE)
  }
  utils::write.csv(configuration, file.path(out, "configuration.csv"), row.names = FALSE)
  utils::write.csv(readiness, file.path(out, "readiness.csv"), row.names = FALSE)
  invisible(list(output_dir = normalizePath(out, winslash = "/", mustWork = TRUE),
                 readiness = readiness, ready_for_formal_calibration = FALSE,
                 calibration_trials = 0L, validation_trials = 0L))
}
