# Source this file in RStudio with the installed tsahec package.
local({
  R_per_scenario <- getOption("tsahec.section42.R", 50L)
  upper_M <- getOption("tsahec.section42.upper_M", 180L)
  stopifnot(length(R_per_scenario) == 1L, R_per_scenario %in% c(50L, 100L, 200L),
            length(upper_M) == 1L, upper_M %in% c(180L, 200L))
  candidates <- seq.int(120L, upper_M)
  profile_id <- sprintf("grid120_%d", upper_M)
  .libPaths(c(path.expand("~/Library/R/tsahec-library"), .libPaths()))
  ns <- asNamespace("tsahec")
  commit <- "386214537f8dac33967dbc7576053ab533f0e262"

  message("Building exploratory M(x) with eta=.93, theta_U=.45, grid 120:", upper_M, "...")
  planning_seconds <- system.time({
    target_map <- tsahec::build_design_target_map(
      n_S = 68L, r_L = 28L, r_U = 45L,
      experimental_prior = c(1, 1), control_prior = c(9, 11),
      eta = 0.93, theta_L = 0.10, theta_U = 0.45, candidates = candidates
    )
    rule <- tsahec::freeze_target_map(
      target_map, commit, rule_id = sprintf("workflow-grid120-%d-eta093-thetaU045", upper_M)
    )
  })[["elapsed"]]
  print(rule$mapping[c("x", "M")], row.names = FALSE)

  design <- list(
    planning_config = rule$config, manuscript_commit = commit,
    kappa = 0.50, rho_min = 0.10, alpha_star = 0.05, xi = 0.50,
    source_model = "six_main_effects", cc_cap_rule = "M", test_only = TRUE
  )
  scenarios <- list(
    H0 = tsahec::prepare_simulation_scenario("H0"),
    H1 = tsahec::prepare_simulation_scenario("H1")
  )
  batch <- tsahec::prepare_trial_batch(
    rule, design, scenarios, phase = "workflow", master_seed = 2026110462L,
    profiles = data.frame(profile_id = profile_id, R = R_per_scenario,
                          B = 50L, B_boot = 100L)
  )

  root <- path.expand("~/tsahec_runs/section42_grid_preview")
  dir.create(root, recursive = TRUE, showWarnings = FALSE)
  out <- tempfile(sprintf("M120_%d_R%d_", upper_M, R_per_scenario), tmpdir = root)
  cat("Output directory:", out, "\n")
  batch_seconds <- system.time({
    result <- tsahec::run_trial_batch(
      batch, output_dir = out,
      progress = function(records, task) {
        done <- sum(records$status == "completed")
        if (done %% 10L == 0L) cat("Completed", done, "of", nrow(records), "\n")
      }
    )
  })[["elapsed"]]

  s <- tsahec::summarize_trial_records(result$records)$groups
  stopifnot(nrow(s) == 2L, all(s$R_requested == R_per_scenario),
            all(s$R_completed == R_per_scenario),
            all(s$positive_count == s$stage1_positive_count + s$stage2_positive_count))
  bounds <- Map(ns$cp_program_bounds, r = s$positive_count,
                u = s$decisions_unknown, R = s$R_requested)
  report <- data.frame(
    scenario = s$scenario_id, R = s$R_requested, stage2_started = s$R_stage2_entered,
    early_positive = s$stage1_positive_count, ate_positive = s$stage2_positive_count,
    early_contribution = s$stage1_positive_probability,
    ate_contribution = s$stage2_positive_probability,
    total_positive = s$positive_count, unresolved = s$decisions_unknown,
    pi_plus = s$positive_probability,
    mc_lower = vapply(bounds, function(b) b$L, numeric(1)),
    mc_upper = vapply(bounds, function(b) b$U, numeric(1)),
    ate_rejection_among_stage2 = s$stage2_rejection_probability,
    test_only = TRUE
  )
  runtime <- data.frame(
    planning_seconds, batch_seconds, total_trials = sum(s$R_requested),
    stage2_started = sum(s$R_stage2_entered),
    batch_seconds_per_requested_trial = batch_seconds / sum(s$R_requested)
  )
  write.csv(rule$mapping, file.path(out, "candidate_M_map.csv"), row.names = FALSE)
  write.csv(report, file.path(out, "section42_summary.csv"), row.names = FALSE)
  write.csv(runtime, file.path(out, "runtime_summary.csv"), row.names = FALSE)
  print(report, row.names = FALSE, digits = 4)
  print(runtime, row.names = FALSE, digits = 4)
})
