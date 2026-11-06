# Finite orchestration tests with a fake runner, not validation observations.
source("R/load_simulation_pilots.R", local = FALSE)
source("R/calibration/calibration_selection.R", local = FALSE)
source("R/validation/validation_frozen.R", local = FALSE)
source("R/validation/validation_assessment.R", local = FALSE)
source("development/debug/validation_controller.R", local = FALSE)

run_validation_controller_tests <- function() {
  checks <- 0L
  check <- function(value, label) {
    checks <<- checks + 1L
    if (!isTRUE(value)) stop("Validation-controller test failed: ", label, call. = FALSE)
  }
  fails <- function(expr) inherits(tryCatch({force(expr); NULL}, error = identity), "error")
  root <- tempfile("tsah-validation-controller-unit-")
  dir.create(root)
  on.exit(unlink(root, recursive = TRUE), add = TRUE)
  fixture_source <- file.path(root, "unit_source.R")
  writeLines("# immutable validation unit source", fixture_source)
  set.seed(910273L); caller <- .Random.seed; kind <- RNGkind()
  rng <- make_validation_debug_streams(20261028L, 3L)
  check(identical(caller, .Random.seed) && identical(kind, RNGkind()), "scheduler restores caller state")
  check(nrow(rng$schedule) == 66L && !anyDuplicated(rng$schedule$rng_state),
        "all scenario/replicate/components distinct")
  shorter <- make_validation_debug_streams(20261028L, 2L)
  check(identical(shorter$streams$H0, rng$streams$H0[1:2]) &&
        identical(shorter$streams$H1, rng$streams$H1[1:2]), "R extension preserves prefix")
  check(fails(make_validation_debug_streams(20261028L, 2L, rng$schedule$rng_state)),
        "registered overlap fails before data generation")
  files <- c("results/batch4_pilots/20261026_batch4/workflow/rng_schedule.csv",
    "results/batch4_pilots/20261026_batch4/runtime/rng_schedule.csv",
    "results/batch5_debug/20261026_batch5/rng_schedule.csv")
  prior <- .validation_prior_states(files)
  check(length(prior) == 990L && !any(rng$schedule$rng_state %in% prior),
        "new components do not reuse the990 registered earlier states")
  check(fails(make_validation_debug_streams(20261028L, 0L)), "invalid R rejected")

  bundle <- make_validation_debug_fixture()
  prepare <- function(...) prepare_validation_debug(bundle, R = 2L,
    validation_id = "unit_validation", source_files = fixture_source,
    prior_rng_schedule_files = files, unit_test = TRUE, ...)
  plan <- prepare()
  check(isTRUE(.validate_validation_debug_plan(plan)), "entire frozen plan validates")
  check(plan$budget$B == 50L && plan$budget$B_boot == 100L,
        "prediction/bootstrap budgets come from frozen implementation")
  check(nrow(plan$batch$tasks) == 4L && !anyDuplicated(plan$batch$tasks$task_id),
        "one unique task per requested validation replicate")
  check(all(plan$batch$tasks$frozen_design_id == bundle$frozen_design_id) &&
        all(plan$batch$tasks$validation_id == "unit_validation") &&
        identical(plan$batch$phase, "validation_debug"), "tasks bind validation and frozen identities")
  check(all(vapply(names(plan$scenarios), function(id) {
    all(vapply(names(plan$streams[[id]]), function(rep) {
      isTRUE(validate_stage2_reservoir(plan$shared_reservoirs[[id]][[rep]],
        plan$scenarios[[id]], plan$streams[[id]][[rep]]))
    }, logical(1)))
  }, logical(1))), "each fresh reservoir binds to the new scenario/component states")
  old_search <- readRDS("results/batch5_debug/20261026_batch5/search_spec.rds")
  check(!identical(plan$shared_reservoirs$H0[[1L]]$historical,
                   old_search$shared_reservoirs$H0[[1L]]$historical) &&
        !identical(plan$shared_reservoirs$H1[[1L]]$trial_candidates,
                   old_search$shared_reservoirs$H1[[1L]]$trial_candidates),
        "new samples are not prior-calibration reservoirs")
  changed <- plan; changed$budget$R <- 3L
  check(fails(.validate_validation_debug_plan(changed)), "plan mutation rejected")
  changed_scenarios <- bundle$scenario_specs; changed_scenarios$H0 <- changed_scenarios$H1
  check(fails(prepare_validation_debug(bundle, changed_scenarios, R = 2L,
    source_files = fixture_source)), "scenario replacement rejected")
  check(fails(prepare_validation_debug(bundle, R = 21L, source_files = fixture_source)),
        "production-sized debug run rejected")

  calls <- new.env(parent = emptyenv()); calls$ids <- character(); calls$fail_id <- NULL
  fake <- function(target_rule, design_spec, scenario_spec, run_spec,
                     failure_dir, component_streams, stage2_reservoir) {
    calls$ids <- c(calls$ids, run_spec$task_id)
    if (identical(run_spec$task_id, calls$fail_id)) stop("Injected validation engineering failure.")
    s2 <- run_spec$replicate_id == 2L
    record <- list(scenario_id = scenario_spec$scenario_id, rule_id = target_rule$rule_id,
      seed = run_spec$seed, path = if (s2) "stage2_completed" else "stage1_futility",
      x = if (s2) 40L else 28L, M = if (s2) 140L else NA_integer_, stage2_started = s2,
      n_s = 68L, n_e = if (s2) 140L else 0L, n_cc = if (s2) 140L else 0L,
      n_cc_plan = if (s2) 140L else NA_integer_, n_cc_final = if (s2) 140L else 0L,
      n_new = if (s2) 348L else 68L, n_locked_ec = 0L, ec_eligible = if (s2) FALSE else NA,
      ess_plan = if (s2) 0 else NA_real_, ess_op = if (s2) 0 else NA_real_, ess_final = NA_real_,
      estimate = if (s2) scenario_spec$truth$tau else NA_real_, se = NA_real_,
      ci_lower = NA_real_, ci_upper = NA_real_, ci_available = FALSE,
      phi2 = if (s2) 0L else NA_integer_, phi_pos = 0L, stage1_positive = 0L, stage2_positive = 0L,
      decision_status = "known", analysis_status = if (s2) "cc_only_inference_failure" else "not_run",
      fallback_reason = if (s2) "unit_terminal_fallback" else NA_character_,
      true_ate = scenario_spec$truth$tau, manuscript_commit = design_spec$manuscript_commit,
      test_mode = TRUE, stage1_generation = "unit_fixture_not_random_trial")
    list(run_status = "completed", record = record, streams = component_streams,
      audit = list(events = list()), data = list(stage1 = data.frame(id = "unit"),
        historical = if (s2) stage2_reservoir$historical else NULL,
        trial_candidates = if (s2) stage2_reservoir$trial_candidates[1:280, ] else NULL),
      gate = list(is_continuation = s2), target = if (s2) list(M = 140L) else NULL,
      plan = NULL, implementation = NULL, outcomes = NULL, analysis = NULL,
      timings = c(stage1_joint_generation = .001, stage1_gate = .001))
  }
  path <- file.path(root, "complete")
  completed <- run_validation_debug(plan, path, test_runner = fake)
  check(length(calls$ids) == 4L && nrow(completed$records) == 4L &&
        all(completed$records$status == "completed"), "all requested fixture slots completed once")
  check(completed$status$execution_complete && completed$status$formal_trial_executions == 0L &&
        completed$status$formal_validation_status == "not_validated", "debug never upgrades formal status")
  check(completed$classification$debug_classification == "inconclusive", "debug uses exact three-way arithmetic")
  check(all(vapply(c("validation_plan.rds", "frozen_design.rds", "validation_plan.json",
    "rng_schedule.csv", "scenario_truth.json", "trial_records.csv", "classification.json",
    "validation_status.json", "runtime_summary.csv"), function(f) file.exists(file.path(path, f)), logical(1))),
        "plan/classification/audit tables saved")
  check(fails(run_validation_debug(plan, path, test_runner = fake)), "implicit overwrite rejected")
  before <- length(calls$ids)
  resumed <- run_validation_debug(plan, path, resume = TRUE, test_runner = fake)
  check(length(calls$ids) == before && identical(resumed$records, completed$records),
        "completed resume does not call runner or double count")
  check(identical(read_validation_debug(path)$records, completed$records), "read-only inspection preserves records")

  failed_path <- file.path(root, "interrupted")
  calls$fail_id <- plan$batch$tasks$task_id[2L]
  error <- tryCatch(run_validation_debug(plan, failed_path, test_runner = fake), error = identity)
  check(inherits(error, "tsah_validation_debug_error") && inherits(error$parent, "error"),
        "engineering error stops validation with original condition")
  partial <- read_validation_debug(failed_path)
  check(identical(partial$records$status, c("completed", "failed", "not_started", "not_started")),
        "partial output retains every requested slot")
  check(partial$classification$debug_classification == "incomplete_execution" &&
        partial$status$formal_validation_status == "not_validated", "execution error is not statistical failing")
  check(all(is.na(partial$records$phi_pos[partial$records$status != "completed"])),
        "engineering failures remain unknown rather than zero")
  calls$fail_id <- NULL
  repaired <- run_validation_debug(plan, failed_path, resume = TRUE, test_runner = fake)
  check(identical(repaired$records, completed$records), "same-state retry restores uninterrupted scientific records")
  check(sum(repaired$batch$manifest$attempts) == 5L, "only the failed slot reruns")

  reverse <- plan
  reverse$batch$tasks <- reverse$batch$tasks[4:1, ]; rownames(reverse$batch$tasks) <- NULL
  reverse$batch$batch_signature <- .simulation_signature(reverse$batch[setdiff(names(reverse$batch), "batch_signature")])
  reverse$integrity_signature <- .simulation_signature(reverse[setdiff(names(reverse), "integrity_signature")])
  reversed <- run_validation_debug(reverse, file.path(root, "reordered"), test_runner = fake)
  canonical <- function(x) { x <- x[order(x$task_id), ]; rownames(x) <- NULL; x }
  check(identical(canonical(reversed$records), canonical(completed$records)),
        "execution order does not change task-level scientific records")
  check(fails(run_validation_debug(reverse, path, resume = TRUE, test_runner = fake)),
        "different plan cannot resume the original validation directory")
  writeLines("# source changed", fixture_source)
  check(fails(run_validation_debug(plan, path, resume = TRUE, test_runner = fake)), "changed sources reject resume")
  check(nrow(read_validation_debug(path)$records) == 4L, "prior artifacts remain readable after source changes")
  cat("Validation-controller checks passed:", checks, "; fake orchestration fixtures only.\n")
  invisible(checks)
}
if (sys.nframe() == 0L) run_validation_controller_tests()
