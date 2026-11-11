# Historical n68 installed-package compatibility controller.
# Current source-tree users start in user/aim2_calibration.R / aim2_validation.R.
# Preparing a plan does not generate patients or run any trials.

prepare_aim2 <- function(config, preparation_file = NULL,
                         mode = c("formal", "local_preview")) {
  mode <- match.arg(mode)
  if (mode == "local_preview") {
    if (!is.null(preparation_file)) stop("Local preview builds its own shortlist.")
    return(.prepare_aim2_local(config))
  }
  ns <- asNamespace("tsahec")
  reference <- if ("profile" %in% names(formals(ns$design_reference_parameters))) {
    ns$design_reference_parameters("legacy_20261026")
  } else ns$design_reference_parameters()
  commit <- "386214537f8dac33967dbc7576053ab533f0e262"
  supplied <- list(
    n_S = config$stage1$n_S, r_L = config$stage1$r_L, r_U = config$stage1$r_U,
    p0 = config$reference$p0, p1 = config$reference$p1,
    candidates = config$search$M_range, eta_grid = config$search$eta_grid,
    theta_U_grid = config$search$theta_U_grid
  )
  expected <- list(
    n_S = reference$n_S, r_L = reference$r_L, r_U = reference$r_U,
    p0 = .45, p1 = .60, candidates = reference$candidates,
    eta_grid = reference$eta_range, theta_U_grid = reference$theta_U_range
  )
  for (name in names(expected)) {
    if (!isTRUE(all.equal(supplied[[name]], expected[[name]], tolerance = 1e-12,
                          check.attributes = FALSE))) {
      stop("This formal runner requires the frozen manuscript value for ", name,
           ". Use a separate preflight for a changed design.", call. = FALSE)
    }
  }
  # Use the package's exact grid representation after checking user input.
  search <- ns$.calibration_search_config(c(expected, list(
    experimental_prior = reference$experimental_prior,
    control_prior = reference$control_prior, theta_L = reference$theta_L,
    alpha_star = .05, c0 = .05, c1 = .80, reference_c0 = .10, reference_c1 = .80,
    max_shortlist = 3L, manuscript_commit = commit, grid_scope = "manuscript_grid"
  )))
  budget <- function(R, phase) ns$.production_budget(
    list(R = R, B = config$budget$B, B_boot = config$budget$B_boot),
    formal = TRUE, purpose = phase)
  calibration_budget <- budget(config$budget$R_calibration, "calibration")
  validation_budget <- budget(config$budget$R_validation, "validation")
  calibration_seed <- ns$.simulation_count(config$run$calibration_seed, "calibration seed", 1L)
  validation_seed <- ns$.simulation_count(config$run$validation_seed, "validation seed", 1L)
  if (calibration_seed == validation_seed) stop("Supply two different seeds.")
  x_report <- ns$.simulation_count(config$report$x_for_aim1, "x_for_aim1",
                                  search$r_L + 1L, search$r_U - 1L)
  output <- ns$.complete_audit_directory(config$run$output_dir)
  registry <- config$run$rng_registry_dir
  if (!is.character(registry) || length(registry) != 1L || is.na(registry) ||
      !dir.exists(path.expand(registry))) {
    stop("Supply the existing directory of prior RNG schedules.", call. = FALSE)
  }
  registry <- normalizePath(path.expand(registry), winslash = "/", mustWork = TRUE)
  if (startsWith(paste0(output, "/"), paste0(registry, "/"))) {
    stop("Put this run's output outside the prior RNG registry.", call. = FALSE)
  }
  old_options <- options(tsahec.rng_registry_root = registry)
  on.exit(options(old_options), add = TRUE)
  paths <- ns$.production_prior_rng_paths()
  prior <- ns$.production_prior_states(paths)
  # Check the requested seeds before building candidates. These are states only.
  calibration_rng <- ns$make_production_component_streams(
    calibration_seed, calibration_budget$R, "calibration", prior)
  invisible(ns$make_production_component_streams(validation_seed, validation_budget$R,
    "validation", c(prior, calibration_rng$schedule$rng_state)))

  if (is.null(preparation_file)) {
    message("Building exact PreP maps and the Binomial shortlist on this host...")
    preparation <- tsahec::prepare_calibration_candidates(search)
  } else {
    preparation <- readRDS(preparation_file)
    if (!identical(preparation$config, search)) {
      stop("The saved preparation and requested search configuration differ.", call. = FALSE)
    }
  }
  ns$.production_calibration_profile(preparation, calibration_budget, "formal_calibration")
  plan <- list(output = output, registry = registry,
    registry_fingerprints = ns$trial_batch_source_fingerprints(paths),
    sources = ns$trial_batch_source_fingerprints(ns$tsah_source_files("production")),
    runtime = ns$.batch4_environment(), preparation = preparation,
    calibration_budget = calibration_budget, validation_budget = validation_budget,
    calibration_seed = calibration_seed, validation_seed = validation_seed,
    x_report = x_report)
  plan$signature <- ns$.simulation_signature(plan)
  if (!dir.create(output, recursive = TRUE, showWarnings = FALSE)) {
    stop("Cannot create the new Aim 2 output directory.")
  }
  ns$.batch4_rds(plan, file.path(output, "aim2_plan.rds"))
  shortlist <- preparation$candidate_table[
    match(preparation$shortlist_ids, preparation$candidate_table$candidate_id), , drop = FALSE]
  ns$.batch4_csv(shortlist, file.path(output, "reference_shortlist.csv"))
  overview <- data.frame(shortlisted = nrow(shortlist),
    calibration_trials = nrow(shortlist) * 2L * calibration_budget$R,
    validation_trials_if_winner = if (nrow(shortlist)) 2L * validation_budget$R else 0L,
    formal_trials_executed = 0L)
  ns$.batch4_csv(overview, file.path(output, "plan_summary.csv"))
  print(overview, row.names = FALSE)
  message("Plan saved in ", output)
  invisible(output)
}

run_aim2 <- function(plan_dir, resume = FALSE) {
  ns <- asNamespace("tsahec")
  if (!identical(resume, TRUE) && !identical(resume, FALSE)) stop("Supply a logical resume flag.")
  output <- normalizePath(path.expand(plan_dir), winslash = "/", mustWork = TRUE)
  plan <- readRDS(file.path(output, "aim2_plan.rds"))
  if (!identical(plan$output, output) ||
      !identical(plan$signature, ns$.simulation_signature(plan[setdiff(names(plan), "signature")])) ||
      !identical(plan$runtime, ns$.batch4_environment()) ||
      !identical(plan$sources, ns$trial_batch_source_fingerprints(ns$tsah_source_files("production")))) {
    stop("Aim 2 requires the original plan directory, R runtime and installed source.", call. = FALSE)
  }
  if (identical(plan$mode, "local_preview")) return(.run_aim2_local(plan, resume))
  old_options <- options(tsahec.rng_registry_root = plan$registry)
  on.exit(options(old_options), add = TRUE)
  prior_paths <- ns$.production_prior_rng_paths()
  if (!identical(plan$registry_fingerprints, ns$trial_batch_source_fingerprints(prior_paths))) {
    stop("The prior RNG registry changed after planning.", call. = FALSE)
  }
  finish <- function(status, candidate = NA_character_, M = NA_integer_) {
    result <- data.frame(status = status, candidate_id = candidate,
                         x_for_aim1 = plan$x_report, M_for_aim1 = M)
    ns$.batch4_csv(result, file.path(output, "aim2_status.csv"))
    print(result, row.names = FALSE)
    invisible(result)
  }
  if (!length(plan$preparation$shortlist_ids)) return(finish("no_candidate_advanced"))

  cal_dir <- file.path(output, "calibration")
  val_dir <- file.path(output, "validation")
  table_dir <- file.path(output, "table8")
  cal_resume <- dir.exists(cal_dir)
  val_resume <- dir.exists(val_dir)
  if (!resume && (cal_resume || val_resume || dir.exists(table_dir))) {
    stop("This plan already has execution files. Use resume = TRUE.", call. = FALSE)
  }
  if (cal_resume) {
    search <- readRDS(file.path(cal_dir, "search_spec.rds"))
  } else {
    cfg <- plan$preparation$config
    design <- list(manuscript_commit = cfg$manuscript_commit, kappa = .50,
      rho_min = .10, alpha_star = .05, xi = .50, source_model = "six_main_effects",
      cc_cap_rule = "M", test_only = FALSE)
    scenarios <- list(H0 = tsahec::prepare_simulation_scenario("H0", n_H = 230L, p0 = cfg$p0, p1 = cfg$p1),
                      H1 = tsahec::prepare_simulation_scenario("H1", n_H = 230L, p0 = cfg$p0, p1 = cfg$p1))
    search <- tsahec::prepare_hybrid_calibration(plan$preparation, design, scenarios,
      budget = plan$calibration_budget, master_seed = plan$calibration_seed,
      calibration_id = paste0("aim2-cal-", substr(plan$signature, 1L, 16L)),
      mode = "formal_calibration", prior_rng_schedule_files = prior_paths)
  }
  if (!identical(search$preparation, plan$preparation) ||
      !identical(search$budget, plan$calibration_budget) ||
      !identical(search$master_seed, plan$calibration_seed) ||
      !identical(search$calibration_id, paste0("aim2-cal-", substr(plan$signature, 1L, 16L)))) {
    stop("The calibration checkpoint does not belong to this Aim 2 plan.", call. = FALSE)
  }
  evidence_path <- file.path(cal_dir, "calibration_evidence.rds")
  evidence <- if (file.exists(evidence_path)) readRDS(evidence_path) else NULL
  if (!is.null(evidence) && !identical(evidence$search_spec, search)) {
    stop("Calibration evidence does not belong to this search.", call. = FALSE)
  }
  if (!isTRUE(evidence$search_complete)) {
    evidence <- tsahec::run_hybrid_calibration(search, cal_dir, resume = cal_resume)$evidence
  }
  bundle <- tsahec::freeze_calibration_winner(evidence)
  if (is.null(bundle)) return(finish(evidence$status))
  ns$.batch4_rds(bundle, file.path(output, "frozen_design.rds"))
  ns$.batch4_csv(bundle$target_rule$mapping, file.path(output, "selected_M_map.csv"))

  validation_id <- paste0("aim2-val-", substr(plan$signature, 1L, 16L))
  if (val_resume) {
    validation_plan <- readRDS(file.path(val_dir, "validation_plan.rds"))
  } else {
    validation_plan <- tsahec::make_independent_validation_plan(evidence, bundle,
      R = plan$validation_budget$R, master_seed = plan$validation_seed,
      validation_id = validation_id, output_dir = val_dir,
      prior_rng_schedule_files = prior_paths)
  }
  if (!identical(validation_plan$calibration_evidence, evidence) ||
      !identical(validation_plan$master_seed, plan$validation_seed) ||
      !identical(validation_plan$budget, plan$validation_budget) ||
      !identical(validation_plan$validation_id, validation_id)) {
    stop("The validation checkpoint does not belong to this Aim 2 plan.", call. = FALSE)
  }
  validation <- if (val_resume &&
    all(file.exists(file.path(val_dir, c("classification.json", "validation_status.json"))))) {
    tsahec::read_independent_validation(val_dir)
  } else NULL
  if (identical(validation$batch$manifest$status, "completed")) {
    validation$classification <- ns$.assess_independent_validation(
      validation$records, validation_plan, execution_complete = TRUE)
  } else {
    validation <- tsahec::run_independent_validation(evidence$selection, bundle, evidence,
      output_dir = val_dir, validation_plan = validation_plan, resume = val_resume)
  }
  if (!dir.exists(table_dir)) {
    temporary <- tempfile(".table8_", tmpdir = output)
    on.exit(unlink(temporary, recursive = TRUE), add = TRUE)
    tsahec::export_table8(validation$records, temporary, validation$classification)
    if (!file.rename(temporary, table_dir)) stop("Cannot publish Table 8.", call. = FALSE)
  }
  if (!all(file.exists(file.path(table_dir, c("table8.csv", "table8_rct_pairs.csv"))))) {
    stop("The Table 8 directory is incomplete.", call. = FALSE)
  }
  status <- validation$classification$classification
  M <- NA_integer_
  if (identical(status, "passing")) {
    value <- bundle$target_rule$mapping$M[match(plan$x_report, bundle$target_rule$mapping$x)]
    if (isTRUE(value > 0L)) M <- value
  }
  finish(status, evidence$selected_candidate_id, M)
}

# Reuse the package's exact beta-binomial and posterior kernels. At a given m,
# the PoP vector depends on x and future E responses only through their sum.
# Share it across x and eta, then pass exact PreP values to the normal builder.
.aim2_local_candidates <- function(cfg, engine = asNamespace("tsahec")) {
  ns <- engine
  x <- seq.int(cfg$r_L + 1L, cfg$r_U - 1L)
  etas <- cfg$eta_grid
  prior_E <- cfg$experimental_prior
  prior_C <- cfg$control_prior
  prep <- array(NA_real_, dim = c(length(x), length(cfg$candidates), length(etas)))
  for (j in seq_along(cfg$candidates)) {
    m <- cfg$candidates[j]
    s <- 0:m
    p_C <- ns$beta_binomial_mass(m, prior_C[1L], prior_C[2L])
    pooled <- seq.int(min(x), max(x) + m)
    conditional <- vapply(pooled, function(k) {
      pop <- ns$posterior_superiority(prior_E[1L] + k, prior_E[2L] + cfg$n_S + m - k,
        prior_C[1L] + s, prior_C[2L] + m - s)
      vapply(etas, function(eta) sum(p_C[pop >= eta]), numeric(1))
    }, numeric(length(etas)))
    dim(conditional) <- c(length(etas), length(pooled))
    for (i in seq_along(x)) {
      p_E <- ns$beta_binomial_mass(m, prior_E[1L] + x[i], prior_E[2L] + cfg$n_S - x[i])
      columns <- x[i] + s - min(x) + 1L
      prep[i, j, ] <- vapply(seq_along(etas), function(h) {
        min(1, sum(p_E * conditional[h, columns]))
      }, numeric(1))
    }
  }
  scope <- new.env(parent = ns)
  scope$predictive_probability <- function(n_S, x, m, control_prior, eta, experimental_prior) {
    stopifnot(n_S == cfg$n_S, identical(control_prior, prior_C),
              identical(experimental_prior, prior_E))
    value <- prep[x - cfg$r_L, match(m, cfg$candidates), match(eta, etas)]
    stopifnot(is.finite(value))
    value
  }
  scope$build_design_target_map <- ns$build_design_target_map
  environment(scope$build_design_target_map) <- scope
  builder <- ns$prepare_calibration_candidates
  environment(builder) <- scope
  builder(cfg)
}

.prepare_aim2_local <- function(config) {
  ns <- asNamespace("tsahec")
  output <- ns$.complete_audit_directory(config$run$output_dir)
  ns$.simulation_count(config$budget$R_validation, "R_validation", 0L, 0L)
  budget <- ns$.production_budget(list(R = config$budget$R_calibration,
    B = config$budget$B, B_boot = config$budget$B_boot))
  ns$.simulation_count(budget$R, "local preview R_calibration", 1L, 200L)
  seed <- ns$.simulation_count(config$run$calibration_seed, "preview seed", 1L)
  reference <- if ("profile" %in% names(formals(ns$design_reference_parameters))) {
    ns$design_reference_parameters("legacy_20261026")
  } else ns$design_reference_parameters()
  cfg <- ns$.calibration_search_config(list(
    n_S = config$stage1$n_S, r_L = config$stage1$r_L, r_U = config$stage1$r_U,
    p0 = config$reference$p0, p1 = config$reference$p1, candidates = config$search$M_range,
    eta_grid = config$search$eta_grid, theta_U_grid = config$search$theta_U_grid,
    experimental_prior = reference$experimental_prior, control_prior = reference$control_prior,
    theta_L = reference$theta_L, alpha_star = .05, c0 = .05, c1 = .80,
    reference_c0 = .10, reference_c1 = .80, max_shortlist = 3L,
    manuscript_commit = "386214537f8dac33967dbc7576053ab533f0e262", grid_scope = "debug_subgrid"))
  x_report <- ns$.simulation_count(config$report$x_for_aim1, "x_for_aim1",
                                   cfg$r_L + 1L, cfg$r_U - 1L)
  message("Computing the exact shortlist for the local preview...")
  preparation <- .aim2_local_candidates(cfg)
  ns$validate_calibration_preparation(preparation)
  plan <- list(mode = "local_preview", test_only = TRUE, output = output,
    sources = ns$trial_batch_source_fingerprints(ns$tsah_source_files("production")),
    runtime = ns$.batch4_environment(), preparation = preparation, budget = budget,
    seed = seed, x_report = x_report)
  plan$signature <- ns$.simulation_signature(plan)
  if (!dir.create(output, recursive = TRUE, showWarnings = FALSE)) {
    stop("Cannot create the new local Aim 2 preview directory.")
  }
  ns$.batch4_rds(plan, file.path(output, "aim2_plan.rds"))
  shortlist <- preparation$candidate_table[
    match(preparation$shortlist_ids, preparation$candidate_table$candidate_id), , drop = FALSE]
  ns$.batch4_csv(shortlist, file.path(output, "reference_shortlist.csv"))
  overview <- data.frame(parameter_pairs = preparation$threshold_pair_count,
    shortlisted = nrow(shortlist), preview_trials = nrow(shortlist) * 2L * budget$R,
    validation_trials = 0L, formal_trials_executed = 0L)
  ns$.batch4_csv(overview, file.path(output, "plan_summary.csv"))
  print(overview, row.names = FALSE)
  message("Local preview plan saved in ", output)
  invisible(output)
}

.run_aim2_local <- function(plan, resume) {
  ns <- asNamespace("tsahec")
  ids <- plan$preparation$shortlist_ids
  if (!length(ids)) {
    message("No candidate advanced under the exact reference screen.")
    return(invisible(NULL))
  }
  cfg <- plan$preparation$config
  scenarios <- list(H0 = tsahec::prepare_simulation_scenario("H0", n_H = 230L, p0 = cfg$p0, p1 = cfg$p1),
                    H1 = tsahec::prepare_simulation_scenario("H1", n_H = 230L, p0 = cfg$p0, p1 = cfg$p1))
  dirs <- file.path(plan$output, "preview", ids)
  if (!resume && any(dir.exists(dirs))) stop("Use resume = TRUE for an existing preview.")
  result <- lapply(seq_along(ids), function(i) {
    candidate <- plan$preparation$candidates[[ids[i]]]
    rule <- candidate$target_rule
    design <- list(planning_config = rule$config, manuscript_commit = cfg$manuscript_commit,
      kappa = .50, rho_min = .10, alpha_star = cfg$alpha_star, xi = .50,
      source_model = "six_main_effects", cc_cap_rule = "M", test_only = TRUE)
    batch <- tsahec::prepare_trial_batch(rule, design, scenarios, phase = "workflow",
      profiles = data.frame(profile_id = "aim2_local_preview", R = plan$budget$R,
        B = plan$budget$B, B_boot = plan$budget$B_boot), master_seed = plan$seed)
    message("Local preview candidate ", i, "/", length(ids), ": ", ids[i])
    run <- tsahec::run_trial_batch(batch, dirs[i], resume = resume && dir.exists(dirs[i]),
      progress = function(records, task) message(task$task_id, " completed"))
    s <- tsahec::summarize_trial_records(run$records)$groups
    bounds <- Map(ns$cp_program_bounds, r = s$positive_count,
                  u = s$decisions_unknown, R = s$R_requested)
    data.frame(shortlist_rank = i, candidate_id = ids[i], eta = candidate$eta,
      theta_U = candidate$theta_U, M_at_report_x = rule$mapping$M[match(plan$x_report, rule$mapping$x)],
      scenario = s$scenario_id, R = s$R_requested, stage2_started = s$R_stage2_entered,
      early_positive = s$stage1_positive_count, ate_positive = s$stage2_positive_count,
      unresolved = s$decisions_unknown, pi_plus = s$positive_probability,
      mc_lower = vapply(bounds, function(b) b$L, numeric(1)),
      mc_upper = vapply(bounds, function(b) b$U, numeric(1)),
      mean_new_enrollment = s$expected_total_enrollment,
      validation_status = "not_performed", test_only = TRUE)
  })
  report <- do.call(rbind, result)
  ns$.batch4_csv(report, file.path(plan$output, "preview_candidate_summary.csv"))
  print(report, row.names = FALSE, digits = 4)
  invisible(report)
}
