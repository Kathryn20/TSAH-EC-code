# Finite orchestration fixtures only. No random complete trial is generated.
source("R/load_simulation_pilots.R", local = FALSE)
source("R/calibration/calibration_candidates.R", local = FALSE)
source("R/calibration/calibration_selection.R", local = FALSE)
source("development/debug/calibration_controller.R", local = FALSE)

run_calibration_controller_tests <- function() {
  checks <- 0L
  check <- function(value, label) {
    checks <<- checks + 1L
    if (!isTRUE(value)) stop("Calibration controller check failed: ", label, call. = FALSE)
  }
  fails <- function(expr) inherits(tryCatch({ force(expr); NULL }, error = identity), "error")
  root <- tempfile("tsah-calibration-controller-unit-")
  dir.create(root); on.exit(unlink(root, recursive = TRUE), add = TRUE)
  fixture_source <- file.path(root, "source.R")
  writeLines("# immutable unit fixture", fixture_source)
  set.seed(81271); caller_seed <- .Random.seed; caller_kind <- RNGkind()
  rng <- make_calibration_debug_streams(20261027L, 3L)
  check(identical(caller_seed, .Random.seed) && identical(caller_kind, RNGkind()), "scheduler preserves caller RNG")
  check(nrow(rng$schedule) == 66L && !anyDuplicated(rng$schedule$rng_state), "distinct scenario/replicate/component states")
  shorter <- make_calibration_debug_streams(20261027L, 2L)
  check(identical(shorter$streams$H0, rng$streams$H0[1:2]) &&
      identical(shorter$streams$H1, rng$streams$H1[1:2]), "extending R preserves original prefix")
  check(fails(make_calibration_debug_streams(20261027L, 2L, rng$schedule$rng_state)), "registered stream overlap rejected")
  prior <- unique(c(make_trial_batch_streams(20261026L, "workflow", "H0", 20L)$schedule$rng_state,
    make_trial_batch_streams(20261026L, "workflow", "H1", 20L)$schedule$rng_state,
    make_trial_batch_streams(20261026L, "runtime", "H0", 5L)$schedule$rng_state,
    make_trial_batch_streams(20261026L, "runtime", "H1", 5L)$schedule$rng_state))
  check(length(prior) == 550L && !any(rng$schedule$rng_state %in% prior), "no overlap with all550 Batch4 states")
  check(fails(make_calibration_debug_streams(1L, 0L)), "zero R rejected")

  # Reference thresholds are deliberately permissive UNIT FIXTURES, not defaults
  # used by the real six-pair debug search. This preserves two candidate batches
  # for testing failure/resume even when their scientific screen would differ.
  cfg <- list(n_S = 68L, r_L = 28L, r_U = 45L,
    experimental_prior = c(1, 1), control_prior = c(9, 11), theta_L = .1,
    eta_grid = c(.92, .95), theta_U_grid = .35, candidates = 140L,
    p0 = .45, p1 = .60, alpha_star = .05,
    manuscript_commit = "386214537f8dac33967dbc7576053ab533f0e262",
    grid_scope = "debug_subgrid", reference_c0 = 1, reference_c1 = 0)
  preparation <- prepare_calibration_candidates(cfg)
  check(length(preparation$shortlist_ids) == 2L, "two genuine planning maps used for orchestration fixture")
  design <- list(manuscript_commit = cfg$manuscript_commit, kappa = .5, rho_min = .1,
    alpha_star = .05, xi = .5, cc_cap_rule = "M", source_model = "six_main_effects",
    test_only = TRUE, not_calibrated = TRUE)
  scenarios <- list(H0 = prepare_simulation_scenario("H0"), H1 = prepare_simulation_scenario("H1"))
  prepare <- function(p = preparation, ...) prepare_hybrid_calibration_debug(p,
    design, scenarios, R = 2L, B = 2L, B_boot = 3L, search_id = "unit_search",
    source_files = fixture_source, prior_rng_schedule_files = character(), unit_test = TRUE, ...)
  search <- prepare()
  check(isTRUE(.validate_hybrid_calibration_debug(search)), "whole-search identity validates")
  check(length(search$batches) == 2L && all(vapply(search$batches,
    function(b) identical(b$phase, "calibration_debug"), logical(1))), "dedicated calibration_debug phase")
  tasks <- do.call(rbind, lapply(search$batches, `[[`, "tasks"))
  check(nrow(tasks) == 8L && !anyDuplicated(tasks$task_id) &&
      all(startsWith(tasks$task_id, "unit_search__candidate-")), "task IDs bind search and candidate")
  ids <- names(search$batches)
  check(identical(search$batches[[ids[1L]]]$streams, search$batches[[ids[2L]]]$streams), "candidate streams intentionally paired")
  check(identical(search$batches[[ids[1L]]]$calibration_context$shared_reservoirs,
    search$batches[[ids[2L]]]$calibration_context$shared_reservoirs), "candidate batches share exact reservoir objects")
  mutated <- search; mutated$budget$R <- 3L
  check(fails(.validate_hybrid_calibration_debug(mutated)), "changed search budget invalidates seal")
  check(fails(prepare_hybrid_calibration_debug(preparation, design, scenarios, R = 21L,
    source_files = fixture_source, prior_rng_schedule_files = character())), "production-sized debug run rejected")

  calls <- new.env(parent = emptyenv()); calls$ids <- character(); calls$fail_id <- NULL
  fake <- function(target_rule, design_spec, scenario_spec, run_spec,
                   failure_dir, component_streams, stage2_reservoir) {
    calls$ids <- c(calls$ids, run_spec$task_id)
    if (identical(run_spec$task_id, calls$fail_id)) stop("Injected unit engineering failure.")
    r <- run_spec$replicate_id; s2 <- r == 2L
    record <- list(scenario_id = scenario_spec$scenario_id, rule_id = target_rule$rule_id,
      seed = run_spec$seed, path = if (s2) "stage2_completed" else "stage1_futility",
      x = if (s2) 40L else 28L, M = if (s2) 140L else NA_integer_,
      stage2_started = s2, n_s = 68L, n_e = if (s2) 140L else 0L,
      n_cc = if (s2) 140L else 0L, n_cc_plan = if (s2) 140L else NA_integer_,
      n_cc_final = if (s2) 140L else 0L, n_new = if (s2) 348L else 68L,
      n_locked_ec = 0L, ec_eligible = if (s2) FALSE else NA,
      ess_plan = if (s2) 0 else NA_real_, ess_op = if (s2) 0 else NA_real_,
      ess_final = NA_real_, estimate = if (s2) .15 else NA_real_, se = NA_real_,
      ci_lower = NA_real_, ci_upper = NA_real_, ci_available = FALSE,
      phi2 = if (s2) 0L else NA_integer_, phi_pos = 0L,
      stage1_positive = 0L, stage2_positive = 0L, decision_status = "known",
      analysis_status = if (s2) "cc_only_inference_failure" else "not_run",
      fallback_reason = if (s2) "unit_terminal_fallback" else NA_character_,
      true_ate = scenario_spec$truth$tau, manuscript_commit = design_spec$manuscript_commit,
      test_mode = TRUE, stage1_generation = "unit_fixture_not_random_trial")
    list(run_status = "completed", record = record, streams = component_streams,
      audit = list(events = list()), data = list(stage1 = data.frame(id = paste0("unit", r)),
        historical = if (s2) stage2_reservoir$historical else NULL,
        trial_candidates = if (s2) stage2_reservoir$trial_candidates else NULL),
      gate = list(is_continuation = s2), target = if (s2) list(M = 140L) else NULL,
      plan = NULL, implementation = NULL, outcomes = NULL, analysis = NULL,
      timings = c(stage1_joint_generation = .001, stage1_gate = .001))
  }
  path <- file.path(root, "complete")
  completed <- run_hybrid_calibration_debug(search, path, test_runner = fake)
  check(length(calls$ids) == 8L && nrow(completed$records) == 8L &&
      all(completed$records$status == "completed"), "all requested fixture tasks executed once")
  check(completed$status$execution_complete && completed$status$completed_trials == 8L &&
      completed$status$failed_trials == 0L, "whole-search status counts")
  check(completed$selection$status == "no_candidate_met_debug_MC_criterion" &&
      is.null(completed$selection$selected_candidate_id), "small debug counts yield honest empty choice")
  check(all(completed$assessment$U0 > .05) && all(completed$assessment$R0 == 2L), "CP assessment uses requested denominators")
  check(all(vapply(c("search_spec.rds", "search_config.json", "threshold_aliases.csv",
    "reference_screen.csv", "reference_probabilities.csv", "shortlist.json", "trial_records.csv",
    "hybrid_assessment.csv", "selection.json", "search_status.json"), function(file) {
      file.exists(file.path(path, file))
    }, logical(1))), "search and selection audit files saved")
  check(fails(run_hybrid_calibration_debug(search, path, test_runner = fake)), "implicit overwrite rejected")
  before <- length(calls$ids)
  resumed <- run_hybrid_calibration_debug(search, path, resume = TRUE, test_runner = fake)
  check(length(calls$ids) == before && identical(resumed$records, completed$records), "completed resume never reruns or duplicates trials")
  check(identical(read_hybrid_calibration_debug(path)$records, completed$records), "read-only inspection matches requested records")

  failed_path <- file.path(root, "interrupted")
  calls$fail_id <- search$batches[[1L]]$tasks$task_id[2L]
  error <- tryCatch(run_hybrid_calibration_debug(search, failed_path, test_runner = fake), error = identity)
  check(inherits(error, "tsah_calibration_debug_error") && inherits(error$parent, "error"), "engineering error rethrown at whole-search boundary")
  partial <- read_hybrid_calibration_debug(failed_path)
  check(nrow(partial$records) == 8L && sum(partial$records$status == "completed") == 1L &&
      sum(partial$records$status == "failed") == 1L && sum(partial$records$status == "not_started") == 6L,
      "failed search preserves every requested candidate task")
  check(partial$selection$status == "incomplete_debug_search" &&
      is.null(partial$selection$selected_candidate_id), "partial search cannot output winner")
  check(all(is.na(partial$records$phi_pos[partial$records$status != "completed"])), "engineering errors are unknown, never zero decisions")
  check(length(list.files(failed_path, pattern = "^controller_failure_")) == 1L, "controller error context saved")
  calls$fail_id <- NULL
  repaired <- run_hybrid_calibration_debug(search, failed_path, resume = TRUE, test_runner = fake)
  check(identical(repaired$records, completed$records), "same-state failure resume restores scientific records")
  check(sum(vapply(repaired$batches, function(b) sum(b$manifest$attempts), integer(1))) == 9L,
      "completed tasks skipped and only one failed task retried")

  empty_cfg <- cfg; empty_cfg$c1 <- 1
  empty_preparation <- prepare_calibration_candidates(empty_cfg)
  check(!length(empty_preparation$shortlist_ids), "deterministic feasibility rejection yields empty shortlist")
  empty <- prepare(empty_preparation)
  before <- length(calls$ids)
  empty_result <- run_hybrid_calibration_debug(empty, file.path(root, "empty"), test_runner = fake)
  check(length(calls$ids) == before && empty_result$status$requested_trials == 0L &&
      empty_result$selection$status == "no_candidate_advanced_under_debug_screen", "empty reference screen stops without trial generation")
  foreign <- search; foreign$search_id <- "foreign"
  check(fails(run_hybrid_calibration_debug(foreign, path, resume = TRUE, test_runner = fake)), "foreign search identity rejected")
  writeLines("# source changed", fixture_source)
  check(fails(run_hybrid_calibration_debug(search, path, resume = TRUE, test_runner = fake)), "source change rejects run/resume")
  check(nrow(read_hybrid_calibration_debug(path)$records) == 8L, "old audit remains readable after source change")
  cat("Calibration-controller checks passed:", checks, "; orchestration fixtures only.\n")
  invisible(checks)
}
if (sys.nframe() == 0L) run_calibration_controller_tests()
