# Finite workflow check only. No candidate search/formal calibration/validation.
# Usage: Rscript scripts/run_small_trial_verification.R ROOT prepare|fixtures|first_pair|complete|replay
source("R/load_simulation_pilots.R")
args <- commandArgs(trailingOnly = TRUE)
if (length(args) != 2L || !args[2L] %in% c("prepare", "fixtures", "first_pair", "complete", "replay")) {
  stop("Use ROOT prepare|fixtures|first_pair|complete|replay.")
}
root <- .complete_audit_directory(args[1L], must_be_new = args[2L] == "prepare")
operation <- args[2L]
json <- function(value, path) .batch4_atomic(path, function(tmp) jsonlite::write_json(
  value, tmp, auto_unbox = TRUE, pretty = TRUE, null = "null", na = "null", digits = 16))
require_prototype_dependencies()
source_files <- sort(unique(c(list.files("R", pattern = "\\.R$", full.names = TRUE),
  "scripts/run_small_trial_verification.R", "tests/test_simulation_replay_contract.R",
  "tests/test_trial_audit_semantics.R", "tests/test_stage1_fixture_shape.R",
  "tests/test_simulation_audit.R")))
fingerprints <- trial_batch_source_fingerprints(source_files)
runtime_environment <- .batch4_environment()
now <- function() format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")

if (operation == "prepare") {
  dir.create(root, recursive = TRUE)
  preparation_path <- "results/batch12_preflight/20261027_batch12/preparation.rds"
  scenario_path <- "results/batch12_preflight/20261027_batch12/reference_scenario_specifications.rds"
  fixture_path <- "results/batch8_pilot/20261027_batch8/packets/packet01_baseline.rds"
  preparation <- readRDS(preparation_path)
  stopifnot(identical(preparation$preparation_signature,
    .target_rule_md5(preparation[setdiff(names(preparation), "preparation_signature")])))
  id <- "candidate-d41571aa845b9bc1"
  stopifnot(identical(preparation$shortlist_ids[[1L]], id))
  rule <- preparation$candidates[[id]]$target_rule
  cfg <- rule$config
  stopifnot(cfg$n_S == 68L, cfg$r_L == 28L, cfg$r_U == 45L,
    cfg$eta == .93, cfg$theta_U == .45, identical(cfg$candidates, 140:200),
    identical(rule$mapping$x, 29:44), identical(rule$mapping$M, c(rep(0L, 6L), rep(140L, 10L))))
  validate_frozen_target_map(rule, cfg, "386214537f8dac33967dbc7576053ab533f0e262")
  scenarios <- readRDS(scenario_path)
  lapply(scenarios, validate_simulation_scenario)
  design <- list(planning_config = cfg, manuscript_commit = rule$manuscript_commit,
    kappa = .5, rho_min = .1, alpha_star = .05, xi = .5,
    cc_cap_rule = "M", source_model = "six_main_effects", test_only = TRUE,
    not_calibrated = TRUE, qualification = "unselected_reference_candidate_workflow_only")
  master_seed <- 20261107L
  profile <- "small_trial_B1000_boot1000"
  batch <- prepare_trial_batch(rule, design, scenarios, phase = "workflow",
    profiles = data.frame(profile_id = profile, R = 5L, B = 1000L, B_boot = 1000L),
    master_seed = master_seed, source_files = source_files)
  # Predeclared first H0/H1 pair, then replicate2..5; streams/IDs stay unchanged.
  batch$tasks <- batch$tasks[order(batch$tasks$replicate_id, batch$tasks$scenario_id), , drop = FALSE]
  rownames(batch$tasks) <- NULL
  batch$representative_tasks <- batch$tasks$task_id
  batch$batch_signature <- .simulation_signature(batch[setdiff(names(batch), "batch_signature")])
  .batch4_validate(batch)
  fixture_factory <- make_trial_batch_streams(master_seed, "workflow", "H1", 9L)
  fixture_streams <- fixture_factory$streams[as.character(6:9)]
  fixture_ids <- c("futility_x28", "early_positive_x45", "continuation_M0_x34", "stage2_x41")
  names(fixture_streams) <- fixture_ids
  fixture_table <- data.frame(task_id = fixture_ids, x = c(28L, 45L, 34L, 41L),
    expected_path = c("stage1_futility", "stage1_early_positive", "continuation_M0", "stage2_completed"),
    scenario_id = "H1", generator_replicate = 6:9, B = 1000L, B_boot = 1000L)
  random_schedule <- batch$rng_schedule
  random_schedule$purpose <- "random_trial"
  random_schedule$task_id <- vapply(seq_len(nrow(random_schedule)), function(i) {
    batch$tasks$task_id[batch$tasks$scenario_id == random_schedule$scenario_id[i] &
      batch$tasks$replicate_id == random_schedule$replicate_id[i]]
  }, character(1))
  fs <- fixture_factory$schedule[fixture_factory$schedule$replicate_id %in% 6:9, , drop = FALSE]
  fs$phase <- "branch_fixture"; fs$purpose <- "forced_branch_fixture"
  fs$task_id <- fixture_ids[match(fs$replicate_id, 6:9)]
  schedule <- rbind(random_schedule, fs[names(random_schedule)])
  prior_roots <- c("results/batch4_pilots", "results/batch5_debug", "results/batch6_debug",
    "results/batch7_debug", "results/batch8_pilot", "results/batch9_pilot", "results/batch10_pilot",
    "results/batch11_pilot", "results/batch12_preflight", "results/calibration", "results/validation",
    "results/small_trial_verification")
  prior_paths <- sort(unique(unlist(lapply(prior_roots[dir.exists(prior_roots)], list.files,
    pattern = "^rng_schedule\\.csv$", recursive = TRUE, full.names = TRUE), use.names = FALSE)))
  prior_paths <- prior_paths[!startsWith(normalizePath(prior_paths, mustWork = TRUE), paste0(root, "/"))]
  prior_states <- unique(unlist(lapply(prior_paths, function(path) read.csv(path,
    stringsAsFactors = FALSE)$rng_state), use.names = FALSE))
  stopifnot(nrow(schedule) == 154L, !anyDuplicated(schedule$rng_state),
    !any(schedule$rng_state %in% prior_states), nrow(batch$tasks) == 10L)
  baseline <- readRDS(fixture_path)$value$data$stage1
  stopifnot(nrow(baseline) == 68L, !"Y" %in% names(baseline))
  inputs <- c(preparation_path, scenario_path, fixture_path)
  plan <- list(schema = "tsah_small_trial_verification_20261028_v1", root = root,
    manuscript_commit = rule$manuscript_commit, candidate_id = id, candidate_is_winner = FALSE,
    target_rule = rule, design_spec = design, scenarios = scenarios, batch = batch,
    fixture_table = fixture_table, fixture_streams = fixture_streams, fixture_baseline = baseline,
    source_fingerprints = fingerprints, runtime_environment = runtime_environment,
    input_files = data.frame(path = normalizePath(inputs), md5 = unname(tools::md5sum(inputs))),
    prior_registry = if (length(prior_paths)) trial_batch_source_fingerprints(prior_paths) else NULL,
    prior_unique_states = length(prior_states), rng_schedule = schedule,
    master_seed = master_seed, random_trial_cap = 10L, fixture_cap = 4L,
    B = 1000L, B_boot = 1000L, selected_candidate_id = NULL,
    formal_calibration = FALSE, formal_validation = FALSE,
    instruction = "No additional seed, trials, candidate search or formal execution. Fixtures excluded from random summary.")
  plan$signature <- .simulation_signature(plan)
  .batch4_rds(plan, file.path(root, "plan.rds"))
  .batch4_csv(schedule, file.path(root, "rng_schedule.csv"))
  .batch4_csv(fixture_table, file.path(root, "fixture_tasks.csv"))
  .batch4_csv(batch$tasks, file.path(root, "random_tasks.csv"))
  json(list(status = "prepared_no_patients_generated", candidate_id = id,
    candidate_is_winner = FALSE, R_per_scenario = 5L, random_trial_tasks = 10L,
    fixture_tasks = 4L, B = 1000L, B_boot = 1000L, master_seed = master_seed,
    new_component_states = 154L, prior_unique_states = length(prior_states),
    source_changes = "issues2_to4_and_finite_debug_driver; frozen_historical_artifacts_unchanged",
    formal_P1 = "unfixed_formal_interface_blocker", formal_calibration = 0L, formal_validation = 0L,
    prepared_at = now()), file.path(root, "plan_summary.json"))
  cat("Prepared: four branch fixtures, ten random tasks; no patients generated.\n")
  quit(status = 0L)
}

plan <- readRDS(file.path(root, "plan.rds"))
stopifnot(identical(plan$signature, .simulation_signature(plan[setdiff(names(plan), "signature")])),
  identical(plan$root, root), identical(plan$source_fingerprints, fingerprints),
  identical(plan$runtime_environment, runtime_environment),
  identical(unname(tools::md5sum(plan$input_files$path)), plan$input_files$md5))
execution_error <- function(e) {
  .batch4_rds(list(status = "execution_error", operation = operation, plan_signature = plan$signature,
    message = conditionMessage(e), condition = e, no_statistical_decision_assigned = TRUE,
    time = now()), tempfile(paste0("driver_failure_", operation, "_"), tmpdir = root, fileext = ".rds"))
  stop(e)
}
tryCatch({
  if (operation == "fixtures") {
    dir.create(file.path(root, "fixtures"), showWarnings = FALSE)
    rows <- list()
    for (i in seq_len(nrow(plan$fixture_table))) {
      task <- plan$fixture_table[i, ]; path <- file.path(root, "fixtures", task$task_id)
      if (dir.exists(path)) {
        result <- readRDS(file.path(path, "replicate.rds"))
        .validate_complete_audit_result(result)
      } else {
        fixture <- plan$fixture_baseline
        fixture$Y <- c(rep(1L, task$x), rep(0L, 68L - task$x))
        run <- list(seed = plan$master_seed, B = 1000L, B_boot = 1000L,
          mode = "single_complete_trial_debug", test_only = TRUE, not_calibrated = TRUE,
          task_id = task$task_id, execution_source_fingerprints = fingerprints,
          execution_runtime_environment = runtime_environment)
        result <- simulate_complete_trial(plan$target_rule, plan$design_spec, plan$scenarios$H1,
          run, failure_dir = file.path(root, "fixture_failures", task$task_id),
          test_mode = TRUE, stage1_fixture = fixture,
          component_streams = plan$fixture_streams[[task$task_id]], stage2_reservoir = NULL)
        write_complete_trial_audit(result, path)
      }
      stopifnot(result$record$x == task$x, identical(result$record$path, task$expected_path),
        isTRUE(result$record$test_mode), result$record$stage1_generation == "test_fixture_not_a_random_trial")
      rows[[i]] <- data.frame(task_id = task$task_id, x = result$record$x, path = result$record$path,
        M = result$record$M, phi_pos = result$record$phi_pos,
        n_new = result$record$n_new, included_in_random_summary = FALSE)
      cat("Fixture completed:", task$task_id, result$record$path, "\n"); flush.console()
    }
    .batch4_csv(do.call(rbind, rows), file.path(root, "fixture_results.csv"))
    json(list(status = "passed", fixture_tasks = 4L, new_independent_random_trials = 0L,
      B = 1000L, B_boot = 1000L), file.path(root, "fixture_completion.json"))
  } else if (operation %in% c("first_pair", "complete")) {
    stopifnot(file.exists(file.path(root, "fixture_completion.json")))
    path <- file.path(root, "random_trials")
    pause <- function(records, task) {
      cat("Random trial:", sum(records$status == "completed"), "/10", task$task_id, "\n"); flush.console()
      if (operation == "first_pair" && sum(records$status == "completed") == 2L) {
        stop(structure(list(message = "Prespecified pause after first H0/H1 pair; no failed trial.", call = NULL),
          class = c("small_trial_prespecified_pause", "error", "condition")))
      }
    }
    result <- tryCatch(run_trial_batch(plan$batch, path, resume = dir.exists(path), progress = pause),
      small_trial_prespecified_pause = function(e) read_trial_batch(path))
    write_trial_batch_tables(result)
    tables <- summarize_trial_records(result$records)
    for (name in names(tables)) .batch4_csv(tables[[name]], file.path(root, paste0("random_summary_", name, ".csv")))
    status <- list(status = if (all(result$records$status == "completed")) "completed" else "prespecified_pause",
      requested_random_trials = 10L, completed_random_trials = sum(result$records$status == "completed"),
      failed_random_trials = sum(result$records$status == "failed"), fixture_tasks_excluded = 4L,
      all_task_attempts = unname(result$manifest$attempts),
      formal_calibration = 0L, formal_validation = 0L, selected_candidate_id = NULL,
      interpretation = "Workflow/resource check only; no admissibility/error-rate/power/coverage conclusion.")
    json(status, file.path(root, paste0(operation, "_completion.json")))
  } else if (operation == "replay") {
    batch <- read_trial_batch(file.path(root, "random_trials"))
    stopifnot(all(batch$records$status == "completed"))
    # One predeclared task, not a result-selected Stage2 path or new independent trial.
    task <- plan$batch$tasks$task_id[[1L]]
    packet <- file.path(root, "random_trials", "representative_audits", task)
    original <- readRDS(file.path(packet, "replicate.rds"))
    replayed <- replay_complete_trial(original, failure_dir = file.path(root, "same_sample_replay_failures"))
    # Fits contain formula environments: strict scalar/data/indices comparisons are explicit below.
    same <- c(streams = identical(original$streams, replayed$streams),
      data = identical(original$data, replayed$data), gate = identical(original$gate, replayed$gate),
      target = identical(original$target, replayed$target), record = identical(original$record, replayed$record),
      outcomes = identical(original$outcomes, replayed$outcomes),
      planning_draws = identical(original$plan$draws, replayed$plan$draws),
      allocation = identical(original$implementation$allocation, replayed$implementation$allocation),
      locked_ids = identical(original$implementation$locked_ec$id, replayed$implementation$locked_ec$id),
      analysis_values = identical(original$analysis[c("estimate", "se", "phi2", "analysis_status", "bootstrap", "bootstrap_indices")],
        replayed$analysis[c("estimate", "se", "phi2", "analysis_status", "bootstrap", "bootstrap_indices")]))
    stopifnot(all(same))
    json(list(status = "passed", task_id = task, path = original$record$path,
      same_sample_reexecutions = 1L, additional_independent_random_trials = 0L,
      checks = as.list(same)), file.path(root, "same_sample_replay.json"))
  }
}, error = execution_error)
