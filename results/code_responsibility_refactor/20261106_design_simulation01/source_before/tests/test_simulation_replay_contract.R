# Contract-only replay checks. Existing saved patient rows are read; no DGP,
# prediction, bootstrap, complete trial, or new population replicate is executed.
run_simulation_replay_contract_tests <- function() {
  checks <- 0L; calls <- 0L; captured <- NULL
  check <- function(ok, message) {
    checks <<- checks + 1L
    if (!isTRUE(ok)) stop("Replay contract check failed: ", message, call. = FALSE)
  }
  fails <- function(expr) inherits(tryCatch({ force(expr); NULL }, error = identity), "error")
  before_kind <- RNGkind()
  before_seed <- if (exists(".Random.seed", .GlobalEnv, inherits = FALSE)) get(".Random.seed", .GlobalEnv) else NULL
  old_port <- Sys.getenv("R_PARALLEL_PORT", unset = NA_character_)
  on.exit(if (is.na(old_port)) Sys.unsetenv("R_PARALLEL_PORT") else
    Sys.setenv(R_PARALLEL_PORT = old_port), add = TRUE)
  # Namespace startup otherwise samples a socket port, unrelated to stream
  # validation. Select it explicitly; no socket or worker is opened.
  Sys.setenv(R_PARALLEL_PORT = "11000")
  invisible(loadNamespace("parallel"))
  traced <- character()
  on.exit(for (name in traced) suppressMessages(untrace(name,
    where = if (name == "sample.int") baseenv() else asNamespace("stats"))), add = TRUE)
  for (name in c("rnorm", "rbinom", "runif", "rchisq", "rgamma", "rbeta", "sample.int")) {
    where <- if (name == "sample.int") baseenv() else asNamespace("stats")
    if (inherits(get(name, where), "functionWithTrace")) stop("Use an untraced R session for replay contracts.")
    suppressMessages(trace(name, tracer = quote(stop("Replay contract attempted a random draw.")),
      print = FALSE, where = where))
    traced <- c(traced, name)
  }
  mock <- function(target_rule, design_spec, scenario_spec, run_spec,
                   failure_dir, component_streams, stage2_reservoir) {
    calls <<- calls + 1L
    captured <<- list(target_rule = target_rule, design_spec = design_spec,
      scenario_spec = scenario_spec, run_spec = run_spec, failure_dir = failure_dir,
      streams = component_streams, reservoir = stage2_reservoir)
    list(run_status = "unit_contract_mock_only_not_a_trial")
  }
  packet <- "results/complete_trial_debug/seed_20261026/replicate.rds"
  if (!file.exists(packet)) stop("Restore the existing complete-trial packet for replay contract checks.")
  packet_hash <- unname(tools::md5sum(packet))
  saved <- readRDS(packet)
  saved_before <- serialize(saved, NULL, version = 3L)
  check(isTRUE(saved$record$stage2_started), "saved historical packet supplies one active input")
  replay <- .simulation_replay_dispatch(saved, "mock_failure_directory_unused", mock)
  check(calls == 1L && identical(captured$streams, saved$streams), "actual saved component states reach runner")
  check(identical(captured$run_spec, saved$run_spec), "original run metadata are passed without restamping")
  check(identical(captured$target_rule, saved$target_rule) &&
    identical(captured$design_spec, saved$design_spec) &&
    identical(captured$scenario_spec, saved$scenario_spec), "original rule/design/scenario reach runner")
  check(identical(captured$reservoir$historical, saved$data$historical) &&
    identical(captured$reservoir$trial_candidates, saved$data$trial_candidates),
    "exact saved history and candidate rows reach runner")
  check(captured$reservoir$capacity_M == saved$record$M &&
    nrow(captured$reservoir$trial_candidates) == 2L * saved$record$M,
    "recovered reservoir preserves consumed 2M capacity, not larger original capacity")
  check(isTRUE(validate_stage2_reservoir(captured$reservoir, saved$scenario_spec, saved$streams)),
    "recovered baseline-only reservoir validates against original scenario and states")
  check(replay$replay$new_independent_replicates == 0L &&
    replay$replay$same_sample_kernel_executions == 1L,
    "replay is explicitly separate from new independent trials")
  check(identical(replay$replay$source$status, "unbound_legacy_execution_source"),
    "legacy packet has no invented execution-source binding")
  # Supplied states must win over descriptive seed metadata, including schedules
  # whose state factory differs from the original single-trial seed factory.
  other_seed <- saved; other_seed$run_spec$seed <- as.integer(saved$run_spec$seed + 1L)
  other_seed$record$seed <- other_seed$run_spec$seed
  .simulation_replay_dispatch(other_seed, "unused", mock)
  check(identical(captured$streams, saved$streams) &&
    captured$run_spec$seed == other_seed$run_spec$seed,
    "changing seed metadata cannot replace the original saved states")
  # Pure structural stopped-path inputs, made from existing rows. The runner
  # remains mocked and no probability/outcome generation is performed.
  stopped <- function(x) {
    out <- saved
    stage1 <- saved$data$stage1
    stage1$Y <- c(rep(1L, x), rep(0L, nrow(stage1) - x))
    out$data <- list(stage1 = stage1, historical = NULL, trial_candidates = NULL,
                     truth = saved$data$truth)
    out$gate <- stage1_gate(x, out$target_rule$config$n_S,
      out$target_rule$config$r_L, out$target_rule$config$r_U)
    target <- if (out$gate$is_continuation) query_target_size(out$target_rule, x,
      out$design_spec$planning_config, out$design_spec$manuscript_commit) else NULL
    out["target"] <- list(target)
    out[c("plan", "implementation", "outcomes", "analysis")] <- rep(list(NULL), 4L)
    context <- list(data = out$data, gate = out$gate, target = out$target,
      plan = NULL, implementation = NULL, outcomes = NULL, analysis = NULL,
      stage1_fixture_used = FALSE)
    out$record <- complete_trial_record(context, out$design_spec, out$scenario_spec,
      out$run_spec, out$target_rule, test_mode = FALSE)
    out
  }
  zero_paths <- saved$target_rule$mapping$x[saved$target_rule$mapping$M == 0L]
  check(length(zero_paths) > 0L, "saved rule supplies an M0 contract input")
  for (x in c(0L, nrow(saved$data$stage1), zero_paths[1L])) {
    input <- stopped(x)
    result <- .simulation_replay_dispatch(input, "unused", mock)
    check(is.null(captured$reservoir) && identical(captured$streams, saved$streams),
      "futility/early-positive/M0 reuse saved states without needing unobserved reservoirs")
    check(identical(result$replay$baselines, "not_required_on_pre_Stage2_stop"),
      "stopped-path replay is labelled without fabricated Stage2 baseline rows")
  }
  current <- saved
  current$run_spec$execution_source_fingerprints <- data.frame(
    path = "R/simulation/simulation_replay.R", md5 = unname(tools::md5sum("R/simulation/simulation_replay.R")),
    stringsAsFactors = FALSE)
  matched <- .simulation_replay_dispatch(current, "unused", mock)
  check(identical(matched$replay$source$status, "original_execution_sources_match"),
    "recorded execution fingerprint matches before dispatch")
  count_before_bad <- calls
  changed <- current; changed$run_spec$execution_source_fingerprints$md5 <- strrep("0", 32L)
  check(fails(.simulation_replay_dispatch(changed, "unused", mock)), "known execution-source drift is rejected")
  changed <- current; changed$run_spec$execution_source_fingerprints$path <- "missing_original_execution_source.R"
  check(fails(.simulation_replay_dispatch(changed, "unused", mock)), "missing execution source is rejected")
  changed <- current; names(changed$run_spec$execution_source_fingerprints)[2L] <- "hash_note"
  check(fails(.simulation_replay_dispatch(changed, "unused", mock)), "malformed source binding is rejected")
  changed <- saved; changed$test_mode <- TRUE
  check(fails(.simulation_replay_dispatch(changed, "unused", mock)), "fixture mode is rejected")
  changed <- saved; changed$record$stage1_generation <- "test_fixture_not_a_random_trial"
  check(fails(.simulation_replay_dispatch(changed, "unused", mock)), "fixture provenance is rejected")
  changed <- saved; changed$run_type <- "formal_calibration"
  check(fails(.simulation_replay_dispatch(changed, "unused", mock)), "formal execution cannot bypass public qualification through replay")
  changed <- saved; changed$streams <- NULL
  check(fails(.simulation_replay_dispatch(changed, "unused", mock)), "missing saved states cannot fall back to seed factory")
  changed <- saved; changed$data$trial_candidates <- changed$data$trial_candidates[-1L, , drop = FALSE]
  check(fails(.simulation_replay_dispatch(changed, "unused", mock)), "incomplete saved capacity is rejected")
  changed <- saved; changed$data$trial_candidates$Y <- 0L
  check(fails(.simulation_replay_dispatch(changed, "unused", mock)), "outcomes cannot enter reconstructed baseline reservoir")
  check(calls == count_before_bad, "all invalid requests stopped before mocked kernel dispatch")
  check(identical(names(formals(replay_complete_trial)), c("result", "failure_dir")),
    "public replay has no runner/fixture/source override")
  check(identical(saved_before, serialize(saved, NULL, version = 3L)) &&
    identical(packet_hash, unname(tools::md5sum(packet))), "original packet and source object remain untouched")
  after_seed <- if (exists(".Random.seed", .GlobalEnv, inherits = FALSE)) get(".Random.seed", .GlobalEnv) else NULL
  check(identical(before_kind, RNGkind()) && identical(before_seed, after_seed),
    "contract-only checks leave caller RNG unchanged")
  cat("Simulation-replay contract checks passed:", checks,
      "; mocked dispatches:", calls, "; actual trials/DGP/bootstrap/random draws: 0.\n")
  invisible(checks)
}
if (sys.nframe() == 0L) {
  source("R/load_simulation.R")
  run_simulation_replay_contract_tests()
}
