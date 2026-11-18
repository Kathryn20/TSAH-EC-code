# Current-profile fixed-input debug only. Sourcing defines functions; no run.
# Uses an isolated adapter and the unchanged installed b5ae76e engine.
.aim1_debug_entry <- local({
  file <- NULL
  for (frame in rev(sys.frames())) for (key in c("ofile", "file")) {
    candidate <- frame[[key]]
    if (is.character(candidate) && length(candidate) == 1L && !is.na(candidate) &&
        basename(candidate) == "aim1_debug.R" && file.exists(candidate)) {
      file <- normalizePath(candidate, mustWork = TRUE)
      break
    }
  }
  if (is.null(file)) stop("Source user/aim1_debug.R from its checkout.")
  file
})
.aim1_debug_root <- dirname(dirname(.aim1_debug_entry))
.aim1_debug_adapter <- file.path(.aim1_debug_root, "development/debug/aim1_current/engine.R")
sys.source(.aim1_debug_adapter, envir = environment())
.aim1_debug_verifier <- file.path(.aim1_debug_root, "development/debug/aim1_current/verify.R")
sys.source(.aim1_debug_verifier, envir = environment())

# Purpose: declare exactly the requested two-packet engineering test.
# Inputs: new output directory, prespecified seed and existing RNG schedules.
# Output: supplied_debug spec; no patients, prediction or bootstrap generated.
aim1_debug_config <- function(output_dir, master_seed, prior_rng_schedule_files) {
  ref <- get("design_reference_parameters", asNamespace("tsahec"))()
  list(n_S = 70L, x = 42L, M = 155L, n_H = 300L,
    scenario_ids = c("H0", "H1"),
    settings = list(moderate = list(lambda = .50, baseline_profile = "stable")),
    methods = c("support", "matching", "planning_only", "rct_only"),
    R = 1L, B = 1000L, B_boot = 1000L, master_seed = master_seed,
    manuscript_commit = ref$manuscript_commit, output_dir = path.expand(output_dir),
    M_source = "supplied_debug", kappa = .50, rho_min = .10, xi = .50,
    alpha_star = .05, p0 = .45, p1 = .60,
    prior_rng_schedule_files = prior_rng_schedule_files, plan_name = "aim1_current_debug")
}

aim1_debug_engine <- function(extra_source_files = character()) {
  load_aim1_debug_engine(unique(c(.aim1_debug_adapter, .aim1_debug_entry, .aim1_debug_verifier, extra_source_files)))
}

# Purpose: execute the declared H0/H1 packets once, with complete original audits.
# Inputs: supplied_debug config and optional extra controller source files.
# Outputs: original method records, full packet audits, invariant/pairing checks.
run_aim1_debug <- function(config, extra_source_files = character()) {
  engine <- aim1_debug_engine(extra_source_files)
  plan <- engine$prepare_aim1_plan(config)
  root <- plan$spec$output_dir
  if (!dir.exists(root) && !dir.create(root, recursive = TRUE)) stop("Cannot create debug output.")
  if (file.exists(file.path(root, "user_plan.rds"))) stop("A debug plan already exists; preserve it.")
  ns <- asNamespace("tsahec")
  ns$.aim1_write_rds(plan, file.path(root, "user_plan.rds"))
  utils::write.csv(plan$rng_schedule, file.path(root, "rng_schedule.csv"), row.names = FALSE)
  status <- plan$tasks
  status$status <- "not_started"
  status$test_only <- TRUE
  records <- list(); checks <- list(); pairings <- list()
  started <- proc.time()[["elapsed"]]
  for (i in seq_len(nrow(status))) {
    status$status[[i]] <- "running"
    utils::write.csv(status, file.path(root, "task_status.csv"), row.names = FALSE)
    task <- status[i, , drop = FALSE]
    message("Running ", task$task_id, " with four paired methods...")
    value <- tryCatch(engine$run_aim1_replicate(plan, task$setting_id, task$scenario_id, task$replicate_id),
      error = function(error) {
        status$status[[i]] <- "execution_error"
        utils::write.csv(status, file.path(root, "task_status.csv"), row.names = FALSE)
        ns$.aim1_write_rds(list(error = conditionMessage(error), task = task,
          statistical_decision_assigned = FALSE), file.path(root, "driver_failure.rds"))
        stop(error)
      })
    checked <- verify_aim1_debug_packet(value, plan)
    checked$checks$scenario_id <- task$scenario_id
    checked$pairing$scenario_id <- task$scenario_id
    checks[[i]] <- checked$checks; pairings[[i]] <- checked$pairing
    records[[i]] <- value$method_records
    status$status[[i]] <- "completed"
    utils::write.csv(status, file.path(root, "task_status.csv"), row.names = FALSE)
  }
  records <- do.call(rbind, records); rownames(records) <- NULL
  checks <- do.call(rbind, checks); rownames(checks) <- NULL
  utils::write.csv(records, file.path(root, "method_records.csv"), row.names = FALSE)
  utils::write.csv(checks, file.path(root, "invariant_checks.csv"), row.names = FALSE)
  utils::write.csv(do.call(rbind, pairings), file.path(root, "outcome_pairing_checks.csv"), row.names = FALSE)
  summary <- list(status = if (all(checks$passed)) "completed_checked" else "completed_checks_failed",
    packets = 2L, method_stage2_executions = 8L, B = 1000L, B_boot = 1000L,
    stage1_outcomes_generated = FALSE, formal_simulation_executions = 0L,
    formal_calibration_executions = 0L, formal_validation_executions = 0L,
    test_only = TRUE, M_source = "supplied_debug", validation_status = "not_performed",
    elapsed_seconds = proc.time()[["elapsed"]] - started, runtime = plan$runtime)
  ns$.aim1_json(summary, file.path(root, "debug_status.json"))
  if (!all(checks$passed)) stop("Completed debug data retained; inspect invariant_checks.csv.")
  list(output_dir = root, method_records = records, checks = checks, status = summary)
}
