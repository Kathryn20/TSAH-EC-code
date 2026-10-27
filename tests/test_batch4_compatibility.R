# Purpose: verify the optional scheduled-stream interface without generating a
# new population replicate. Inputs: historical batch3 packet and explicit states.
# Output: finite checks plus one same-sample replay, never calibration evidence.
run_batch4_compatibility_tests <- function() {
  checks <- 0L
  check <- function(ok, label) {
    checks <<- checks + 1L
    if (!isTRUE(ok)) stop("Batch4 compatibility check failed: ", label, call. = FALSE)
  }
  rejects <- function(expr) {
    error <- suppressMessages(tryCatch({ force(expr); NULL }, error = identity))
    inherits(error, "error") && !inherits(error, "tsah_numerical_failure")
  }
  original_kind <- RNGkind()
  had_seed <- exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)
  if (had_seed) original_seed <- get(".Random.seed", envir = .GlobalEnv)
  on.exit({
    do.call(RNGkind, as.list(original_kind))
    if (had_seed) assign(".Random.seed", original_seed, envir = .GlobalEnv)
    else if (exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)) {
      rm(".Random.seed", envir = .GlobalEnv)
    }
  }, add = TRUE)
  RNGkind("Mersenne-Twister", "Inversion", "Rejection")
  set.seed(104326L)
  caller_kind <- RNGkind()
  caller_seed <- .Random.seed
  streams <- make_complete_trial_streams(20261026L)
  legacy <- make_prototype_streams(20261026L)
  check(identical(streams[names(legacy)], legacy),
        "legacy ten component states and ordering remain unchanged")
  check(length(streams) == 11L &&
        identical(streams[[11L]], parallel::nextRNGStream(legacy[[10L]])),
        "Stage 1 outcome state remains precisely the original eleventh stream")
  check(isTRUE(.validate_complete_trial_component_streams(streams)),
        "the original complete component list validates")
  check(identical(.Random.seed, caller_seed) && identical(RNGkind(), caller_kind),
        "factory and explicit validation leave caller RNG untouched")
  old_formals <- c("target_rule", "design_spec", "scenario_spec", "run_spec",
    "failure_dir", "test_mode", "stage1_fixture", "fault_controls", "component_streams")
  check(identical(head(names(formals(simulate_complete_trial)), length(old_formals)), old_formals) &&
        is.null(formals(simulate_complete_trial)$component_streams) &&
        identical(tail(names(formals(simulate_complete_trial)), 1L), "stage2_reservoir") &&
        is.null(formals(simulate_complete_trial)$stage2_reservoir),
        "old positional arguments/default streams preserved; optional reservoir appended")
  check(rejects(.validate_complete_trial_component_streams(NULL)),
        "NULL is not an explicit component list")
  check(rejects(.validate_complete_trial_component_streams(streams[-11L])),
        "missing component is rejected")
  changed <- streams; changed$unexpected_component <- streams[[1L]]
  check(rejects(.validate_complete_trial_component_streams(changed)),
        "extra component is rejected")
  changed <- streams[rev(seq_along(streams))]
  check(rejects(.validate_complete_trial_component_streams(changed)),
        "reordered names are rejected rather than silently reassigned")
  changed <- streams; names(changed)[[11L]] <- names(changed)[[10L]]
  check(rejects(.validate_complete_trial_component_streams(changed)),
        "duplicate component names are rejected")
  changed <- streams; changed[[11L]] <- changed[[10L]]
  check(rejects(.validate_complete_trial_component_streams(changed)),
        "duplicate states under different component names are rejected")
  changed <- streams; names(changed)[[11L]] <- "stage1_outcomes_note"
  check(rejects(.validate_complete_trial_component_streams(changed)),
        "a partial-match component name is rejected")
  for (bad in list(c(407L, streams[[1L]][-1L]),
                   c(streams[[1L]][1:6], NA_integer_),
                   c(streams[[1L]][1:6], Inf),
                   c(streams[[1L]][1:6], .25),
                   streams[[1L]][1:6], as.character(streams[[1L]]),
                   c(10407L, rep(0L, 3L), streams[[1L]][5:7]),
                   c(10407L, streams[[1L]][2:4], rep(0L, 3L)),
                   c(streams[[1L]][1:6], .Machine$integer.max + 1))) {
    changed <- streams; changed[[1L]] <- bad
    check(rejects(.validate_complete_trial_component_streams(changed)),
          "malformed explicit RNG state is an ordinary input error")
  }

  packet <- "results/complete_trial_debug/seed_20261026/replicate.rds"
  if (!file.exists(packet)) {
    stop("Restore the saved batch3 RDS before this same-sample compatibility test.", call. = FALSE)
  }
  saved <- readRDS(packet)
  check(identical(saved$streams, streams), "saved batch3 uses unchanged component factory")
  # Deliberately alter the seed metadata: supplied states, not this seed, must
  # drive every draw. This remains a replay of the SAME saved patient sample.
  run <- saved$run_spec
  run$seed <- as.integer(run$seed + 1L)
  failure_dir <- tempfile("batch4-compatibility-failures-")
  on.exit(unlink(failure_dir, recursive = TRUE), add = TRUE)
  replay <- simulate_complete_trial(saved$target_rule, saved$design_spec,
    saved$scenario_spec, run, failure_dir = failure_dir,
    component_streams = saved$streams)
  expected_record <- saved$record; expected_record$seed <- run$seed
  check(identical(replay$streams, saved$streams), "runner retains exactly supplied states")
  check(identical(replay$record, expected_record),
        "same saved states reproduce record with only declared seed metadata changed")
  check(identical(replay$data, saved$data),
        "Stage 1 and historical/future baselines are byte-equivalent R objects")
  check(identical(replay$gate, saved$gate) && identical(replay$target, saved$target),
        "gate and frozen M lookup remain identical")
  plan_fields <- c("planning_ess", "ec_credit", "n_cc_plan", "status", "reason",
                   "draws", "draw_ids", "reference_size", "score_radius")
  check(identical(replay$plan[plan_fields], saved$plan[plan_fields]),
        "all prediction draws and initial recruitment target remain identical")
  check(identical(replay$implementation$trial, saved$implementation$trial) &&
        identical(replay$implementation$locked_ec, saved$implementation$locked_ec) &&
        identical(replay$implementation$operation[c("n_e", "n_cc", "ess", "ec_credit", "n_cc_req", "n_cc_final")],
                  saved$implementation$operation[c("n_e", "n_cc", "ess", "ec_credit", "n_cc_req", "n_cc_final")]) &&
        identical(replay$implementation$allocation, saved$implementation$allocation),
        "recruitment, operational ESS and immutable EC lock remain identical")
  check(identical(replay$outcomes, saved$outcomes), "all outcomes remain identical")
  analysis_fields <- c("estimate", "se", "ci_lower", "ci_upper", "p_one_sided", "z", "phi2",
    "ci_available", "analysis_status", "analysis_branch", "ess_final", "ess_final_status",
    "omega_ec", "omega_cc", "means", "weights", "balance", "bootstrap", "bootstrap_indices",
    "locked_ids")
  check(identical(replay$analysis[analysis_fields], saved$analysis[analysis_fields]),
        "ATE, inference and every bootstrap draw/index remain identical")
  check(identical(.Random.seed, caller_seed) && identical(RNGkind(), caller_kind),
        "explicit full replay restores caller RNG")
  cat("Batch4 compatibility tests passed:", checks, "checks.\n")
  invisible(checks)
}

if (sys.nframe() == 0L) {
  source("R/load_simulation.R")
  require_prototype_dependencies()
  run_batch4_compatibility_tests()
}
