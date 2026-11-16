# Local Calibration controller. Reuses planning, complete trials and MC arithmetic.
# Sections 7.1/7.3 and Supplement S2. Explicit debug and formal execution modes.

.aim2_calibration_at_root <- function(code) {
  previous <- getwd()
  on.exit(setwd(previous), add = TRUE)
  setwd(.aim2_calibration_root)
  force(code)
}

.aim2_calibration_load <- function(debug = TRUE) {
  source("R/load_calibration.R", local = FALSE)
  if (debug) .tsah_load_sources(c("simulation_pilot.R", "calibration_controller.R"))
}

.aim2_calibration_path <- function(path, existing = FALSE) {
  if (!is.character(path) || length(path) != 1L || is.na(path) || !nzchar(path)) {
    stop("Supply one nonempty local path.", call. = FALSE)
  }
  path <- path.expand(path)
  if (!grepl("^(/|[A-Za-z]:[/\\\\])", path)) path <- file.path(getwd(), path)
  normalizePath(path, winslash = "/", mustWork = existing)
}

# Input scientific and numerical settings explicitly; constructing a list draws no data.
aim2_calibration_config <- function(output_dir, seed = NULL, rng_registry_dir = NULL,
    n_S = 70L, r_L = 20L, r_U = 50L, p0 = .45, p1 = .60,
    experimental_prior = c(1, 1), control_prior = c(4.5, 5.5),
    M_range = 155:200, eta_grid = (90:99) / 100, theta_U_grid = c(.50, .60, .70, .80),
    max_shortlist = 3L, n_H = 300L, lambda = .50, kappa = .50,
    R_calibration = 5L, B = 50L, B_boot = 100L,
    null_max = .05, alternative_min = .80,
    theta_L = .10, rho_min = .10, xi = .50, alpha_star = .05,
    reference_null_max = .10, reference_alternative_min = .80,
    manuscript_commit = "477eec39a34b0099c05dc3c0a0e1c1dd83cebe76",
    beta_X = c(.02, .12, -.15, -.02, .28, -.08), calibration_seed = NULL) {
  if (!is.null(calibration_seed)) {
    if (!is.null(seed)) stop("Supply seed once.", call. = FALSE)
    seed <- calibration_seed
  }
  if (is.null(seed)) stop("Supply a prespecified seed.", call. = FALSE)
  list(n_S = n_S, r_L = r_L, r_U = r_U, p0 = p0, p1 = p1,
    experimental_prior = experimental_prior, control_prior = control_prior,
    M_range = M_range, eta_grid = eta_grid, theta_U_grid = theta_U_grid,
    max_shortlist = max_shortlist, n_H = n_H, lambda = lambda, kappa = kappa,
    R_calibration = R_calibration, B = B, B_boot = B_boot,
    null_max = null_max, alternative_min = alternative_min,
    theta_L = theta_L, rho_min = rho_min, xi = xi, alpha_star = alpha_star,
    reference_null_max = reference_null_max, reference_alternative_min = reference_alternative_min,
    manuscript_commit = manuscript_commit, beta_X = beta_X,
    seed = seed, output_dir = output_dir, rng_registry_dir = rng_registry_dir)
}

# Strict outer schema prevents unused inputs. Lower-level contracts own the formulas.
.aim2_calibration_inputs <- function(input, debug = TRUE) {
  expected <- setdiff(names(formals(aim2_calibration_config)), "calibration_seed")
  if (!is.list(input) || is.null(names(input)) || anyDuplicated(names(input)) ||
      any(!names(input) %in% expected)) stop("Unknown or duplicate Calibration inputs.", call. = FALSE)
  input <- do.call(aim2_calibration_config, input)
  input$output_dir <- .aim2_calibration_path(input$output_dir)
  if (!is.null(input$rng_registry_dir)) {
    input$rng_registry_dir <- .aim2_calibration_path(input$rng_registry_dir, TRUE)
    if (!dir.exists(input$rng_registry_dir)) stop("RNG registry must be a directory.")
  }
  .aim2_calibration_at_root({
    .aim2_calibration_load(debug = debug)
    for (name in c("seed", "n_H", "R_calibration", "B", "B_boot")) {
      input[[name]] <- .simulation_count(input[[name]], name,
        if (name == "n_H") 0L else if (name == "B_boot") 2L else 1L)
    }
    for (name in c("lambda", "kappa", "rho_min", "xi", "alpha_star")) {
      .simulation_probability(input[[name]], name)
    }
    if (input$kappa <= 0 || input$kappa >= 1 || input$rho_min <= 0 ||
        input$alpha_star <= 0 || input$alpha_star >= .5) stop("Invalid Stage 2 settings.")
    if (!is.numeric(input$beta_X) || is.complex(input$beta_X) || length(input$beta_X) != 6L ||
        any(!is.finite(input$beta_X))) stop("Supply six finite beta_X coefficients.")
    .simulation_probability(input$p0, "p0", TRUE)
    .simulation_probability(input$p1, "p1", TRUE)
    if (input$p1 <= input$p0) stop("Require p1 > p0 for the reference alternative.")
    cfg <- .calibration_search_config(list(n_S = input$n_S, r_L = input$r_L, r_U = input$r_U,
      experimental_prior = input$experimental_prior, control_prior = input$control_prior,
      theta_L = input$theta_L, candidates = input$M_range, eta_grid = input$eta_grid,
      theta_U_grid = input$theta_U_grid, p0 = input$p0, p1 = input$p1,
      alpha_star = input$alpha_star, c0 = input$null_max, c1 = input$alternative_min,
      reference_c0 = input$reference_null_max, reference_c1 = input$reference_alternative_min,
      max_shortlist = input$max_shortlist, manuscript_commit = input$manuscript_commit,
      grid_scope = "debug_subgrid"))
    for (name in c("n_S", "r_L", "r_U", "experimental_prior", "control_prior",
                   "eta_grid", "theta_U_grid", "max_shortlist")) input[[name]] <- cfg[[name]]
    input$M_range <- cfg$candidates
    list(input = input, search_config = cfg)
  })
}

.aim2_calibration_sources <- function(debug = TRUE) {
  sort(unique(c(tsah_source_files(if (debug) "calibration" else "production"),
    if (debug) tsah_source_path(c("simulation_pilot.R", "calibration_controller.R")),
    "user/aim2_calibration.R", "R/simulation/aim2_calibration_user.R")))
}

.aim2_calibration_configuration <- function(input) {
  data.frame(parameter = names(input), value = vapply(input, function(x) {
    if (is.null(x)) "NULL" else paste(x, collapse = ",")
  }, character(1)), row.names = NULL)
}

# Check the known local schedules; zero-row schedules reserve no RNG states.
.aim2_calibration_prior_files <- function(input) {
  paths <- list.files("results", pattern = "^(rng_schedule|rng_streams)[.]csv$",
                      recursive = TRUE, full.names = TRUE)
  if (!is.null(input$rng_registry_dir)) {
    paths <- c(paths, list.files(input$rng_registry_dir,
      pattern = "^(rng_schedule|rng_streams)[.]csv$", recursive = TRUE, full.names = TRUE))
  }
  paths <- sort(unique(normalizePath(paths, mustWork = TRUE)))
  own <- paste0(normalizePath(input$output_dir, mustWork = FALSE), "/")
  paths <- paths[!startsWith(paths, own)]
  paths[vapply(paths, function(path) nrow(utils::read.csv(path)) > 0L, logical(1))]
}

# Review explicit inputs without planning, stream allocation or patient generation.
review_aim2_calibration <- function(config) {
  checked <- .aim2_calibration_inputs(config)
  input <- checked$input
  readiness <- data.frame(check = c("inputs", "execution", "formal_calibration"),
    status = c("valid", "not_started", "requires_explicit_formal_mode_and_budget"))
  out <- input$output_dir
  if (file.exists(out) || !dir.create(out, recursive = TRUE)) stop("Use a new review directory.")
  utils::write.csv(.aim2_calibration_configuration(input), file.path(out, "configuration.csv"), row.names = FALSE)
  utils::write.csv(readiness, file.path(out, "readiness.csv"), row.names = FALSE)
  list(output_dir = out, readiness = readiness, ready_for_formal_calibration = FALSE,
       calibration_trials = 0L, validation_trials = 0L)
}

.aim2_calibration_maps <- function(preparation) {
  do.call(rbind, lapply(preparation$candidates, function(candidate) {
    map <- candidate$target_rule$mapping
    paths <- preparation$pair_mappings[[candidate$aliases$pair_id[1L]]]$path_results
    map$PreP_at_M <- vapply(seq_len(nrow(map)), function(i) {
      if (map$M[i] == 0L) NA_real_ else paths[[i]]$grid$PreP[match(map$M[i], paths[[i]]$grid$m)]
    }, numeric(1))
    data.frame(candidate_id = candidate$candidate_id, eta = candidate$eta,
               theta_U = candidate$theta_U, map, row.names = NULL)
  }))
}

# Prepare one fixed M grid and its complete candidate maps. This generates no patients.
prepare_aim2_calibration <- function(config, mode = "local_debug") {
  if (!is.character(mode) || length(mode) != 1L || is.na(mode) ||
      !mode %in% c("local_debug", "formal_calibration")) stop("Use local_debug or formal_calibration mode.")
  formal <- identical(mode, "formal_calibration")
  checked <- .aim2_calibration_inputs(config, debug = !formal)
  input <- checked$input
  if (formal) {
    checked$search_config$grid_scope <- "manuscript_grid"
    .production_formal_search_config(checked$search_config,
      list(R = input$R_calibration, B = input$B, B_boot = input$B_boot))
    if (!identical(input$manuscript_commit, design_reference_parameters()$manuscript_commit)) {
      stop("The local user entry requires the current manuscript profile for a new formal run.")
    }
    ref <- design_reference_parameters()
    for (name in c("n_H", "lambda", "kappa", "rho_min", "xi", "alpha_star", "beta_X")) {
      if (!isTRUE(all.equal(input[[name]], ref[[name]], tolerance = 0,
          check.attributes = FALSE))) stop("Formal primary input disagrees: ", name)
    }
  } else if (input$R_calibration > 20L || input$B > 50L || input$B_boot > 100L) {
    stop("local_debug requires R_calibration<=20, B<=50 and B_boot<=100.")
  }
  if (file.exists(input$output_dir)) stop("Use a new output directory, or resume the saved plan.")
  .aim2_calibration_at_root({
    packages <- c("brglm2", "detectseparation", "jsonlite")
    missing <- packages[!vapply(packages, requireNamespace, logical(1), quietly = TRUE)]
    if (length(missing)) stop("Install the required R packages before preparation: ", paste(missing, collapse = ", "))
    prior <- .aim2_calibration_prior_files(input)
    .production_prior_states(prior)
    preparation <- .prepare_calibration_candidates_cached(checked$search_config)
    scenarios <- setNames(lapply(c("H0", "H1"), function(id) {
      prepare_simulation_scenario(id, n_H = input$n_H, lambda = input$lambda,
        p0 = input$p0, p1 = input$p1, beta_X = input$beta_X)
    }), c("H0", "H1"))
    if (formal) {
      .production_calibration_profile(preparation,
        list(R = input$R_calibration, B = input$B, B_boot = input$B_boot), mode)
      .production_primary_downstream_profile(list(manuscript_commit = input$manuscript_commit,
        kappa = input$kappa, rho_min = input$rho_min, alpha_star = input$alpha_star,
        xi = input$xi, source_model = "six_main_effects", cc_cap_rule = "M"), scenarios)
    }
    out <- input$output_dir
    if (!dir.create(out, recursive = TRUE)) stop("Cannot create Calibration output directory.")
    out <- normalizePath(out, winslash = "/", mustWork = TRUE)
    input$output_dir <- out
    payload <- list(schema = "tsah_local_calibration_plan_v1", input = input, mode = mode,
      preparation = preparation, scenarios = scenarios,
      candidate_mappings = .aim2_calibration_maps(preparation),
      source_fingerprints = trial_batch_source_fingerprints(.aim2_calibration_sources(debug = !formal)),
      runtime = .batch4_environment(), prior_rng_sources = if (length(prior)) {
        trial_batch_source_fingerprints(prior)
      } else data.frame(path = character(), md5 = character()),
      test_only = !formal, calibration_status = "not_calibrated", validation_status = "not_performed")
    payload$plan_signature <- .simulation_signature(payload)
    .batch4_rds(payload, file.path(out, "calibration_plan.rds"))
    .batch4_csv(.aim2_calibration_configuration(input), file.path(out, "configuration.csv"))
    .batch4_csv(payload$candidate_mappings, file.path(out, "candidate_mappings.csv"))
    .batch4_csv(preparation$candidate_table, file.path(out, "reference_summary.csv"))
    .batch4_csv(preparation$aliases, file.path(out, "candidate_aliases.csv"))
    message("Prepared ", length(preparation$candidates), " unique maps; ",
      length(preparation$shortlist_ids), " shortlisted; ",
      2L * input$R_calibration * length(preparation$shortlist_ids), " requested ", mode, " trials.")
    out
  })
}

.aim2_calibration_plan <- function(path) {
  plan <- readRDS(file.path(path, "calibration_plan.rds"))
  if (!identical(plan$schema, "tsah_local_calibration_plan_v1") ||
      !identical(plan$plan_signature, .simulation_signature(plan[setdiff(names(plan), "plan_signature")])) ||
      !identical(plan$input$output_dir, path) ||
      !identical(plan$source_fingerprints, trial_batch_source_fingerprints(plan$source_fingerprints$path)) ||
      !identical(plan$runtime, .batch4_environment())) stop("Calibration plan, sources or runtime changed.")
  if (!plan$mode %in% c("local_debug", "formal_calibration") ||
      !identical(plan$test_only, plan$mode != "formal_calibration")) stop("Calibration execution mode changed.")
  if (nrow(plan$prior_rng_sources) && !identical(plan$prior_rng_sources,
      trial_batch_source_fingerprints(plan$prior_rng_sources$path))) stop("Prior RNG schedules changed.")
  if (!identical(plan$prior_rng_sources$path, .aim2_calibration_prior_files(plan$input))) {
    stop("Registered RNG schedules changed after preparation; prepare a new plan.")
  }
  validate_calibration_preparation(plan$preparation)
  if (identical(plan$mode, "formal_calibration")) .production_calibration_profile(
    plan$preparation, list(R = plan$input$R_calibration, B = plan$input$B,
      B_boot = plan$input$B_boot), plan$mode)
  plan
}

.aim2_calibration_output <- function(plan, raw) {
  formal <- identical(plan$mode, "formal_calibration")
  evidence <- if (formal) raw$evidence else NULL
  if (formal) {
    if (!identical(raw$search$mode, "formal_calibration") ||
        !identical(raw$search$test_only, FALSE) || !identical(raw$search$unit_test, FALSE) ||
        !identical(evidence$test_only, FALSE) ||
        !identical(evidence$search_spec, raw$search)) {
      stop("Formal user output requires its original production search and evidence.")
    }
    raw$assessment <- evidence$candidate_assessments
    raw$summary <- if (nrow(raw$records)) summarize_trial_records(raw$records) else list()
    raw$status <- list(execution_complete = isTRUE(evidence$search_complete),
      completed_trials = sum(raw$records$status == "completed"))
  }
  selection <- raw$selection
  assessment <- raw$assessment
  groups <- if (length(raw$summary)) raw$summary$groups else data.frame()
  if (nrow(groups)) {
    meta <- plan$preparation$candidate_table
    index <- match(groups$rule_id, assessment$rule_id)
    candidate <- match(groups$rule_id, meta$rule_id)
    is_h0 <- groups$scenario_id == "H0"
    groups <- data.frame(candidate_id = meta$candidate_id[candidate], eta = meta$eta[candidate],
      theta_U = meta$theta_U[candidate], scenario_id = groups$scenario_id,
      R_requested = groups$R_requested, R_completed = groups$R_completed,
      early_positive = groups$stage1_positive_count, ate_positive = groups$stage2_positive_count,
      early_contribution = groups$stage1_positive_probability,
      ate_contribution = groups$stage2_positive_probability, pi_plus = groups$positive_probability,
      mcse = groups$positive_mcse, mc_lower = ifelse(is_h0, assessment$L0[index], assessment$L1[index]),
      mc_upper = ifelse(is_h0, assessment$U0[index], assessment$U1[index]),
      mean_new_enrollment = groups$expected_total_enrollment,
      enrollment_unknown = groups$enrollment_unknown, unresolved = groups$decisions_unknown,
      test_only = !formal)
  }
  selected <- selection$selected_candidate_id
  status <- if (!isTRUE(raw$status$execution_complete)) "incomplete_execution" else if (
    !length(plan$preparation$shortlist_ids)) "no_candidate_advanced" else if (
    is.null(selected)) "no_admissible_design" else "completed_with_winner"
  out <- list(input = plan$input, candidate_mappings = plan$candidate_mappings,
    reference_summary = plan$preparation$candidate_table, calibration_summary = groups,
    candidate_assessments = assessment, ranking = selection$ranking,
    selected_candidate_id = selected, selected_mapping = if (is.null(selected)) NULL else {
      plan$candidate_mappings[plan$candidate_mappings$candidate_id == selected, , drop = FALSE]
    }, frozen_design = if (formal) freeze_calibration_winner(evidence) else NULL,
    calibration_evidence = evidence, status = status, output_dir = plan$input$output_dir,
    test_only = !formal, mode = if (formal) "formal_calibration" else "local_debug",
    calibration_status = if (formal) evidence$calibration_status else "not_calibrated",
    validation_status = "not_performed", formal_calibration_trials = if (formal) {
      sum(raw$records$status %in% c("completed", "failed"))
    } else 0L,
    formal_validation_trials = 0L, debug_trials = if (formal) 0L else raw$status$completed_trials,
    interpretation = if (formal) "Prespecified hybrid calibration evidence; validation is a separate fixed-rule task." else
      "Local workflow assessment under the debug budget; no formal winner or validation handoff.")
  if (!is.null(out$frozen_design)) .batch4_rds(out$frozen_design,
    file.path(out$output_dir, "frozen_design.rds"))
  for (name in c("calibration_summary", "candidate_assessments", "ranking")) {
    .batch4_csv(out[[name]], file.path(out$output_dir, paste0(name, ".csv")))
  }
  .batch4_rds(out, file.path(out$output_dir, "calibration_output.rds"))
  .batch4_atomic(file.path(out$output_dir, "calibration_status.json"), function(path) {
    jsonlite::write_json(out[c("status", "selected_candidate_id", "test_only", "mode",
      "calibration_status", "validation_status", "debug_trials", "formal_calibration_trials",
      "formal_validation_trials", "interpretation")], path,
      auto_unbox = TRUE, pretty = TRUE, null = "null", na = "null")
  })
  out
}

# Execute/resume the frozen task through its explicitly selected controller.
run_aim2_calibration <- function(plan_dir, resume = FALSE, progress = NULL) {
  path <- .aim2_calibration_path(plan_dir, TRUE)
  .aim2_calibration_at_root({
    .aim2_calibration_load(debug = FALSE)
    plan <- .aim2_calibration_plan(path)
    if (isTRUE(plan$test_only)) .aim2_calibration_load(debug = TRUE)
    cfg <- plan$input
    workflow <- file.path(path, "workflow")
    saved <- file.path(workflow, "search_spec.rds")
    if (!is.logical(resume) || length(resume) != 1L || is.na(resume) ||
        (!is.null(progress) && !is.function(progress))) stop("Invalid resume/progress controls.")
    if (file.exists(workflow) && !resume) stop("Use resume=TRUE for an existing workflow.")
    design <- list(manuscript_commit = cfg$manuscript_commit, kappa = cfg$kappa,
      rho_min = cfg$rho_min, alpha_star = cfg$alpha_star, xi = cfg$xi,
      source_model = "six_main_effects", cc_cap_rule = "M", test_only = plan$test_only)
    if (file.exists(saved)) {
      existing <- readRDS(saved)
      expected <- list(preparation = plan$preparation, scenarios = plan$scenarios, base_design_spec = design,
        budget = list(R = cfg$R_calibration, B = cfg$B, B_boot = cfg$B_boot),
        master_seed = cfg$seed, source_fingerprints = plan$source_fingerprints,
        prior_rng_sources = plan$prior_rng_sources)
      expected[[if (identical(plan$mode, "formal_calibration")) "calibration_id" else "search_id"]] <-
        paste0("local-", substr(plan$plan_signature, 1L, 16L))
      if (!identical(existing[names(expected)], expected)) stop("Workflow belongs to a different Calibration plan.")
    }
    tryCatch({
      search <- if (file.exists(saved)) readRDS(saved) else {
        if (identical(plan$mode, "formal_calibration")) {
          prepare_hybrid_calibration(plan$preparation, design, plan$scenarios,
            budget = list(R = cfg$R_calibration, B = cfg$B, B_boot = cfg$B_boot),
            master_seed = cfg$seed,
            calibration_id = paste0("local-", substr(plan$plan_signature, 1L, 16L)),
            mode = "formal_calibration", source_files = plan$source_fingerprints$path,
            prior_rng_schedule_files = plan$prior_rng_sources$path)
        } else prepare_hybrid_calibration_debug(plan$preparation, design, plan$scenarios,
          R = cfg$R_calibration, B = cfg$B, B_boot = cfg$B_boot, master_seed = cfg$seed,
          search_id = paste0("local-", substr(plan$plan_signature, 1L, 16L)),
          source_files = plan$source_fingerprints$path,
          prior_rng_schedule_files = plan$prior_rng_sources$path)
      }
      raw <- if (identical(plan$mode, "formal_calibration")) {
        run_hybrid_calibration(search, workflow,
          resume = resume && file.exists(saved), progress = progress)
      } else run_hybrid_calibration_debug(search, workflow,
          resume = resume && file.exists(saved), progress = progress)
      .aim2_calibration_output(plan, raw)
    }, error = function(error) {
      if (file.exists(saved)) {
        tryCatch({
          partial <- if (identical(plan$mode, "formal_calibration")) {
            .calibration_handoff_write(readRDS(saved), workflow, complete = FALSE)
          } else .hybrid_debug_outputs(readRDS(saved), workflow, complete = FALSE)
          .aim2_calibration_output(plan, partial)
        }, error = function(partial_error) NULL)
      }
      .batch4_rds(list(message = conditionMessage(error), plan_signature = plan$plan_signature,
        status = "incomplete_execution", statistical_decision_assigned = FALSE),
        file.path(path, paste0("failure_", format(Sys.time(), "%Y%m%dT%H%M%OS6"), ".rds")))
      stop(error)
    })
  })
}

# Read the saved user-facing output without generating data or changing files.
read_aim2_calibration <- function(output_dir) {
  path <- .aim2_calibration_path(output_dir, TRUE)
  readRDS(file.path(path, "calibration_output.rds"))
}
