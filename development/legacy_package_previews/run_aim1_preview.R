# Local workflow preview using the installed tsahec 0.1.0 package.
# Usage: Rscript --vanilla run_aim1_preview.R [stage1_binary_responses.csv]

run_aim1_preview <- function(stage1_csv = NULL) {
  ns <- asNamespace("tsahec")
  kernel <- function(name) get(name, envir = ns, inherits = FALSE)
  kernel("require_prototype_dependencies")()
  planning <- list(n_S = 68L, r_L = 28L, r_U = 45L, eta = .93,
    theta_L = .10, theta_U = .35, experimental_prior = c(1, 1),
    control_prior = c(9, 11), candidates = 140:200, M_cap = 200L)
  manuscript_commit <- "386214537f8dac33967dbc7576053ab533f0e262"
  scenario <- tsahec::prepare_simulation_scenario("H1")
  stage1_seed <- 20261026L
  run <- list(mode = "single_complete_trial_debug", test_only = TRUE,
    seed = 2026110411L, B = 50L, B_boot = 100L)

  root <- path.expand(Sys.getenv("TSAHEC_PREVIEW_DIR",
    "~/tsahec_runs/aim1_preview"))
  dir.create(root, recursive = TRUE, showWarnings = FALSE)
  out <- tempfile("aim1_preview_", tmpdir = normalizePath(root, mustWork = TRUE))
  if (!dir.create(out)) stop("Cannot create a new preview output directory.")
  cat("Output directory: ", out, "\n", sep = "")
  write_csv <- function(data, name) {
    utils::write.csv(data, file.path(out, name), row.names = FALSE)
  }
  snapshot <- list(purpose = "aim1_fixed_input_preview", test_only = TRUE,
    calibration_status = "not_performed", manuscript_commit = manuscript_commit,
    session = utils::sessionInfo(), package_path = getNamespaceInfo(ns, "path"),
    planning = planning, scenario = scenario, run = run)
  audit <- NULL

  tryCatch({
    if (is.null(stage1_csv)) {
      streams <- kernel("make_complete_trial_streams")(stage1_seed)
      snapshot$stage1_seed <- stage1_seed
      snapshot$stage1_streams <- streams[c("stage1_baselines", "stage1_outcomes")]
      stage1 <- kernel("generate_stage1_cohort")(planning$n_S, scenario, streams)
      source <- "synthetic_H1"
    } else {
      supplied <- utils::read.csv(stage1_csv)
      if (sum(names(supplied) == "Y") != 1L || nrow(supplied) != planning$n_S ||
          !is.numeric(supplied$Y) || anyNA(supplied$Y) ||
          any(!supplied$Y %in% c(0L, 1L))) {
        stop("The Stage 1 CSV must have 68 rows and one Y column with numeric 0/1 values.")
      }
      stage1 <- supplied["Y"]
      source <- "supplied_binary_responses"
    }
    write_csv(stage1, "stage1_data.csv")
    x <- sum(stage1$Y)
    gate <- tsahec::stage1_gate(x, planning$n_S, planning$r_L, planning$r_U)
    snapshot$stage1 <- stage1
    snapshot$gate <- gate
    target <- NULL
    if (gate$is_continuation) {
      target <- kernel("select_target_size")(n_S = planning$n_S, x = x,
        experimental_prior = planning$experimental_prior,
        control_prior = planning$control_prior, eta = planning$eta,
        theta_L = planning$theta_L, theta_U = planning$theta_U,
        candidates = planning$candidates, M_cap = planning$M_cap)
      snapshot$target <- target
      write_csv(target$grid, "prep_grid.csv")
    }
    M <- if (is.null(target)) NA_integer_ else target$M
    selected_prep <- if (isTRUE(M > 0)) {
      target$grid$PreP[match(M, target$grid$m)]
    } else NA_real_
    stage1_summary <- data.frame(source = source, n_S = planning$n_S, x = x,
      response_rate = x / planning$n_S, gate = gate$decision, M = M,
      PreP_at_M = selected_prep,
      target_status = if (is.null(target)) "not_applicable" else target$status,
      calibration_status = "not_performed")
    write_csv(stage1_summary, "stage1_target.csv")
    print(stage1_summary, row.names = FALSE)
    if (isTRUE(M > 0)) {
      design <- list(planning_config = planning, manuscript_commit = manuscript_commit,
        kappa = .50, rho_min = .10, alpha_star = .05, xi = .50,
        source_model = "six_main_effects", cc_cap_rule = "M")
      config <- kernel("make_stage2_compat_config")(design, scenario, run, x, M)
      config$run_type <- "aim1_fixed_input_preview"
      config$input_interpretation <- paste("Fixed x and provisional M from a separate",
        "Stage 1 example; fresh unconditional planning baselines and no Stage 1 outcomes.")
      streams <- kernel("make_prototype_streams")(run$seed)
      snapshot$config <- config
      snapshot$streams <- streams
      audit <- kernel("new_prototype_audit")(config)
      data <- kernel("generate_prototype_data")(config, streams, audit)
      snapshot$data <- data
      plan <- kernel("plan_ec_information")(data$stage1, data$historical, config,
        streams$planning_prediction, audit)
      snapshot$plan <- plan
      implemented <- kernel("implement_stage2")(data, plan, config, streams, audit)
      snapshot$implementation <- implemented
      outcomes <- kernel("draw_prototype_outcomes")(implemented, data$historical,
        data$truth, config, streams, audit)
      snapshot$outcomes <- outcomes
      ids <- implemented$locked_ec$id
      locked <- outcomes$historical[match(ids, outcomes$historical$id), , drop = FALSE]
      stopifnot(identical(ids, locked$id))
      review <- list(eligible = isTRUE(implemented$ec_eligible),
        reason = "synthetic_primary_sources_harmonized_by_scenario",
        provenance = "simulation_DGP_assumption_not_clinical_review",
        reviewed_ids = ids, review_stage = "final", outcome_blind = TRUE)
      result <- kernel("analyze_locked_stage2")(outcomes$trial, locked, ids, M,
        config, streams, n_cc_final = implemented$operation$n_cc_final,
        operational_eligible = implemented$ec_eligible, final_review = review,
        audit = audit)
      snapshot$analysis <- result
      summary <- data.frame(scenario = config$scenario, method = "support_screening",
        x = x, M = M, B = config$B, B_boot = config$B_boot,
        planning_ess = plan$planning_ess, n_cc_plan = plan$n_cc_plan,
        checkpoint = implemented$allocation$trigger_index, n_locked_ec = length(ids),
        operational_ess = implemented$operation$ess, final_ess = result$ess_final,
        n_e = sum(outcomes$trial$arm == "E"), n_cc = sum(outcomes$trial$arm == "CC"),
        true_ate = data$truth$tau, ate = result$estimate, se = result$se,
        ci_lower = result$ci_lower, ci_upper = result$ci_upper,
        ci_level = 1 - 2 * config$alpha_star, phi2 = result$phi2,
        analysis_status = result$analysis_status, test_only = TRUE)
      write_csv(summary, "aim1_preview.csv")
      snapshot$events <- audit$events
      print(summary, row.names = FALSE)
    } else {
      cat("No Stage 2 preview: Stage 1 stopped or the provisional M is zero.\n")
    }
    saveRDS(snapshot, file.path(out, "preview_audit.rds"))
  }, error = function(e) {
    snapshot$error <- conditionMessage(e)
    if (!is.null(audit)) snapshot$events <- audit$events
    saveRDS(snapshot, file.path(out, "preview_failure.rds"))
    stop(e)
  })
  invisible(out)
}

args <- commandArgs(trailingOnly = TRUE)
if (length(args) > 1L) stop("Expected at most one Stage 1 CSV path.")
run_aim1_preview(if (length(args)) args[[1L]] else NULL)
