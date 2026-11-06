# Deterministic orchestration fixtures, not random-trial operating characteristics.
source("R/load_simulation.R", local = FALSE)
source("R/simulation/simulation_replicates.R", local = FALSE)

run_simulation_replicate_tests <- function() {
  n_checks <- 0L
  check <- function(value, label) {
    n_checks <<- n_checks + 1L
    if (!isTRUE(value)) stop("Batch replicate check failed: ", label, call. = FALSE)
  }
  fails <- function(expr) inherits(tryCatch({ force(expr); NULL }, error = identity), "error")
  root <- tempfile("tsah-batch4-unit-")
  dir.create(root)
  on.exit(unlink(root, recursive = TRUE), add = TRUE)
  source_fixture <- file.path(root, "source_fixture.R")
  writeLines("# unit source v1", source_fixture)
  inputs <- build_complete_trial_debug_inputs(B = 2L, B_boot = 2L)
  scenarios <- list(H0 = prepare_simulation_scenario("H0"), H1 = inputs$scenario_spec)
  profiles <- data.frame(profile_id = "unit_test_workflow", R = 4L, B = 2L, B_boot = 2L)
  prepare <- function(phase = "workflow", controls = profiles) prepare_trial_batch(
    inputs$target_rule, inputs$design_spec, scenarios, phase, controls,
    20261026L, source_files = source_fixture)

  set.seed(9182)
  old <- .Random.seed; kind <- RNGkind()
  schedules <- lapply(c("workflow", "runtime"), function(phase) {
    lapply(c("H0", "H1"), function(scenario) make_trial_batch_streams(20261026L, phase, scenario, 4L))
  })
  check(identical(old, .Random.seed) && identical(kind, RNGkind()), "scheduler isolates caller RNG")
  states <- unlist(lapply(schedules, function(group) lapply(group, function(x) x$schedule$rng_state)))
  check(length(states) == 4L * 4L * 11L && !anyDuplicated(states),
        "all phases/scenarios/replicates/components reserve unique stream states")
  short <- make_trial_batch_streams(20261026L, "workflow", "H0", 2L)
  check(identical(short$streams, schedules[[1L]][[1L]]$streams[1:2]), "R extension preserves stream prefix")
  check(all(vapply(short$streams, function(streams) {
    identical(names(streams), names(make_complete_trial_streams(1L))) &&
      all(vapply(streams, length, integer(1)) == 7L)
  }, logical(1))), "every replicate retains eleven valid named states")
  check(fails(make_trial_batch_streams(1L, "calibration", "H0", 2L)), "calibration phase rejected")
  check(fails(make_trial_batch_streams(1L, "runtime", "other", 2L)), "unsupported scenario rejected")
  batch <- prepare()
  check(nrow(batch$tasks) == 8L && !anyDuplicated(batch$tasks$task_id), "one unique task per requested trial")
  check(isTRUE(.batch4_validate(batch)), "prepared batch integrity and source binding")
  changed <- batch; changed$profiles$B <- 5L
  check(fails(.batch4_validate(changed)), "mutated sealed batch rejected")

  calls <- new.env(parent = emptyenv()); calls$ids <- character(); calls$fail_id <- NULL
  fake <- function(target_rule, design_spec, scenario_spec, run_spec,
                     failure_dir, component_streams) {
    calls$ids <- c(calls$ids, run_spec$task_id)
    if (identical(run_spec$task_id, calls$fail_id)) stop("Unit-test engineering failure.")
    r <- run_spec$replicate_id
    path <- c("stage1_futility", "stage1_early_positive", "continuation_M0", "stage2_completed")[(r - 1L) %% 4L + 1L]
    s2 <- path == "stage2_completed"; s1pos <- as.integer(path == "stage1_early_positive")
    record <- list(scenario_id = scenario_spec$scenario_id, rule_id = target_rule$rule_id,
      seed = run_spec$seed, path = path, x = c(28,45,30,40)[(r - 1L) %% 4L + 1L],
      M = if (s2) 140L else if (path == "continuation_M0") 0L else NA_integer_,
      stage2_started = s2, n_s = 68L, n_e = if (s2) 140L else 0L,
      n_cc = if (s2) 140L else 0L, n_cc_plan = if (s2) 140L else NA_integer_,
      n_cc_final = if (s2) 140L else 0L, n_new = if (s2) 348L else 68L,
      n_locked_ec = 0L, ess_plan = if (s2) 0 else NA_real_,
      ess_op = if (s2) 0 else NA_real_, ess_final = if (s2) 0 else NA_real_,
      phi_pos = s1pos, phi2 = if (s2) 0L else NA_integer_,
      stage1_positive = s1pos, stage2_positive = 0L,
      decision_status = "known", true_ate = scenario_spec$truth$tau,
      estimate = if (s2) 0 else NA_real_, se = NA_real_, ci_lower = NA_real_,
      ci_upper = NA_real_, ci_available = FALSE,
      analysis_status = if (s2) "cc_only_inference_failure" else "not_run",
      fallback_reason = if (s2) "unit_terminal_fallback" else NA_character_,
      manuscript_commit = design_spec$manuscript_commit,
      stage1_generation = "synthetic_unit_fixture", test_mode = TRUE)
    list(run_status = "completed", record = record, streams = component_streams,
      audit = list(events = list()), data = list(stage1 = data.frame(id = paste0("u", r), Y = s1pos)),
      gate = list(path = path), target = list(M = record$M), plan = NULL,
      implementation = NULL, outcomes = NULL, analysis = NULL,
      timings = c(stage1_joint_generation = .01, stage1_gate = .001))
  }
  path <- file.path(root, "complete")
  completed <- run_trial_batch(batch, path, test_runner = fake)
  check(length(calls$ids) == 8L && all(completed$records$status == "completed"), "serial runner completes exactly R tasks")
  check(all(completed$records$decision_status == "known") &&
        all(is.na(completed$records$phi2[!completed$records$stage2_started])),
        "known early-stop decisions retain not-run phi2 NA")
  check(all(table(completed$records$path) == 2L), "all four control-flow paths preserved")
  check(all(completed$records$phi2[completed$records$stage2_started] == 0L),
        "terminal statistical fallback is a known zero decision")
  check(all(completed$records$ess_plan[completed$records$stage2_started] == 0) &&
          all(is.na(completed$records$ess_plan[!completed$records$stage2_started])),
        "true empty ESS zero differs from not-run ESS")
  check(nrow(completed$timings) == 8L * 5L &&
          all(completed$timings$elapsed_sec >= 0), "trial/stage/audit/checkpoint timings recorded")
  check(length(list.files(file.path(path, "trials"))) == 8L, "one compact checkpoint per task")
  check(length(list.files(file.path(path, "representative_audits"))) == 0L, "unrequested full audits not created")
  check(fails(run_trial_batch(batch, path, test_runner = fake)), "implicit overwrite rejected")
  before_calls <- length(calls$ids)
  resumed <- run_trial_batch(batch, path, resume = TRUE, test_runner = fake)
  check(length(calls$ids) == before_calls && identical(completed$records, resumed$records),
        "completed resume does not rerun or double-count tasks")
  tables <- write_trial_batch_tables(resumed)
  check(all(file.exists(tables)), "compact table exports written")
  read_back <- read_trial_batch(path)
  check(identical(read_back$records, resumed$records), "read-only inspection preserves records")

  # A written task checkpoint can survive a crash before its manifest update.
  checkpoint_path <- file.path(path, "checkpoint.rds")
  manifest <- readRDS(checkpoint_path)
  manifest$records$status[1L] <- "not_started"; manifest$records$phi_pos[1L] <- NA_real_
  manifest$checkpoint_hashes[[1L]] <- NA_character_
  .batch4_rds(manifest, checkpoint_path)
  recovered <- run_trial_batch(batch, path, resume = TRUE, test_runner = fake)
  check(length(calls$ids) == before_calls && identical(recovered$records, completed$records),
        "orphan checkpoint recovered without rerunning its trial")

  failure_path <- file.path(root, "interrupted")
  calls$fail_id <- batch$tasks$task_id[2L]
  error <- tryCatch(run_trial_batch(batch, failure_path, test_runner = fake), error = identity)
  check(inherits(error, "tsah_pilot_execution_error") && inherits(error$parent, "error"),
        "engineering error is rethrown with original condition")
  partial <- read_trial_batch(failure_path)
  check(identical(partial$records$status, c("completed", "failed", rep("not_started", 6L))),
        "failed and pending requested tasks remain in manifest")
  check(is.na(partial$records$phi_pos[2L]) &&
          all(is.na(partial$records$phi_pos[3:8])), "engineering failure is not recoded negative")
  failed_times <- partial$timings[partial$timings$stage == "trial_failed_attempt", , drop = FALSE]
  check(nrow(failed_times) == 1L && failed_times$task_id == batch$tasks$task_id[2L] &&
          failed_times$attempt_id == 1L && is.finite(failed_times$elapsed_sec),
        "failed attempt runtime is retained with its attempt identity")
  failure_file <- list.files(file.path(failure_path, "failures"), pattern = "\\.rds$", full.names = TRUE)
  check(length(failure_file) == 1L && identical(readRDS(failure_file)$streams,
    batch$streams$H0[["2"]]), "failure audit saves exact same-seed component states")
  calls$fail_id <- NULL
  repaired <- run_trial_batch(batch, failure_path, resume = TRUE, test_runner = fake)
  check(identical(repaired$records, completed$records), "failed same-state retry matches uninterrupted scientific results")
  check(repaired$manifest$attempts[[batch$tasks$task_id[1L]]] == 1L &&
          repaired$manifest$attempts[[batch$tasks$task_id[2L]]] == 2L,
        "completed tasks skipped and failed task retried once")
  check(sum(repaired$timings$stage == "trial_failed_attempt") == 1L,
        "successful retry does not erase expensive failed-attempt timing")
  old_failure <- readRDS(failure_file)
  check(identical(old_failure$streams,
    readRDS(file.path(failure_path, "trials", paste0(batch$tasks$task_id[2L], ".rds")))$streams),
    "resumed task keeps its original stream, not a replacement seed")

  # Deliberately run in reversed task order under a newly sealed schedule.
  reverse <- batch; reverse$tasks <- reverse$tasks[nrow(reverse$tasks):1L, , drop = FALSE]
  rownames(reverse$tasks) <- NULL
  reverse$batch_signature <- .simulation_signature(reverse[setdiff(names(reverse), "batch_signature")])
  reversed <- run_trial_batch(reverse, file.path(root, "reordered"), test_runner = fake)
  canonical <- function(records) { records <- records[order(records$task_id), ]; rownames(records) <- NULL; records }
  check(identical(canonical(reversed$records), canonical(completed$records)),
        "execution reordering does not change task scientific results")
  check(fails(run_trial_batch(reverse, path, resume = TRUE, test_runner = fake)),
        "different batch identity cannot resume existing directory")

  runtime_profiles <- data.frame(profile_id = c("unit_test_low", "unit_test_high"),
    R = c(2L, 2L), B = c(2L, 3L), B_boot = c(2L, 3L))
  runtime_batch <- prepare("runtime", runtime_profiles)
  check(identical(runtime_batch$streams$H0[["1"]],
        make_trial_batch_streams(20261026L, "runtime", "H0", 2L)$streams[[1L]]),
        "profile pairing uses common scenario/replicate component states")
  check(!identical(runtime_batch$streams$H0[["1"]], batch$streams$H0[["1"]]),
        "workflow and runtime streams remain distinct")
  unsafe <- batch; unsafe$tasks$profile_id <- "ordinary_profile"
  unsafe$batch_signature <- .simulation_signature(unsafe[setdiff(names(unsafe), "batch_signature")])
  check(fails(run_trial_batch(unsafe, file.path(root, "unsafe"), test_runner = fake)),
        "fake runner cannot masquerade as an ordinary pilot")
  environment_change <- batch
  environment_change$runtime_environment$R_version <- "0.0.0"
  environment_change$batch_signature <- .simulation_signature(
    environment_change[setdiff(names(environment_change), "batch_signature")])
  check(fails(run_trial_batch(environment_change, file.path(root, "wrong_runtime"), test_runner = fake)),
        "R/platform/package environment mismatch blocks run or resume")
  writeLines("# unit source changed", source_fixture)
  check(fails(run_trial_batch(batch, path, resume = TRUE, test_runner = fake)),
        "source mutation prevents resume")
  check(identical(read_trial_batch(path)$records, recovered$records),
        "historical results stay readable after source changes")
  cat(n_checks, "batch replicate checks passed; synthetic orchestration fixtures only.\n")
  invisible(n_checks)
}

if (sys.nframe() == 0L) run_simulation_replicate_tests()
