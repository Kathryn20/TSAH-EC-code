# Same-sample replay of completed random complete-trial debug results only.
# Source: Sections 3--7/Supplement S2 reproducibility; this is engineering support,
# not a new independent replicate, calibration result, or validation entry.

# Purpose: reject known execution-source drift without claiming source knowledge
# for older packets. Inputs: original run_spec. Output: explicit binding status.
.simulation_replay_source_check <- function(run_spec) {
  fingerprints <- run_spec[["execution_source_fingerprints"]]
  if (is.null(fingerprints)) {
    return(list(status = "unbound_legacy_execution_source",
      qualification = "Original execution fingerprints were not recorded; no current source is attributed to the historical result."))
  }
  if (!is.data.frame(fingerprints) ||
      !identical(names(fingerprints), c("path", "md5")) || !nrow(fingerprints) ||
      !is.character(fingerprints$path) || anyNA(fingerprints$path) ||
      any(!nzchar(fingerprints$path)) || anyDuplicated(fingerprints$path) ||
      !is.character(fingerprints$md5) || anyNA(fingerprints$md5) ||
      any(!grepl("^[[:xdigit:]]{32}$", fingerprints$md5)) ||
      any(!file.exists(fingerprints$path)) || any(dir.exists(fingerprints$path))) {
    stop("Replay requires valid original execution source fingerprints when recorded.", call. = FALSE)
  }
  if (!identical(tolower(unname(tools::md5sum(fingerprints$path))),
                 tolower(fingerprints$md5))) {
    stop("Recorded execution source differs from current files; same-source replay refused.", call. = FALSE)
  }
  list(status = "original_execution_sources_match", files_checked = nrow(fingerprints),
       qualification = "Compared with the original run_spec; historical source metadata was not rewritten.")
}

# Purpose: recover the already saved baseline capacity, never regenerate it from
# the run seed. Inputs: completed result. Output: a sealed capacity=M reservoir,
# or NULL for a path that never reached Stage 2. Larger original reservoirs need
# not be retained: the saved historical rows and consumed 2*M prefix are exact.
.simulation_replay_baselines <- function(result) {
  if (!isTRUE(result$record$stage2_started)) return(NULL)
  M <- .simulation_count(result$record$M, "record$M", 1L,
                         floor(.Machine$integer.max / 2))
  historical <- result$data[["historical"]]
  candidates <- result$data[["trial_candidates"]]
  if (!is.data.frame(historical) || !is.data.frame(candidates) ||
      nrow(candidates) != 2L * M) {
    stop("Active replay requires the exact saved historical and 2*M candidate baseline rows.", call. = FALSE)
  }
  payload <- list(schema = "tsah_shared_stage2_baselines_v1", capacity_M = M,
    scenario_signature = result$scenario_spec$scenario_signature,
    baseline_streams = result$streams[c("historical_baselines", "trial_baselines")],
    historical = historical, trial_candidates = candidates)
  reservoir <- c(payload, list(reservoir_signature = .simulation_signature(payload)))
  validate_stage2_reservoir(reservoir, result$scenario_spec, result$streams)
  reservoir
}

# Private dispatch permits contract-only mocks in unit tests. The public replay
# entry below has no runner, fixture, source-check override, or formal bypass.
.simulation_replay_dispatch <- function(result, failure_dir, runner) {
  if (!is.function(runner)) stop("Invalid internal replay runner.", call. = FALSE)
  if (!is.list(result) || !identical(result$run_status, "completed") ||
      !identical(result$run_type, "single_complete_trial_debug") ||
      !identical(result$test_mode, FALSE) || !is.list(result$record) ||
      !identical(result$record$test_mode, FALSE) ||
      !identical(result$record$stage1_generation,
        "conditional_Bernoulli_given_generated_baselines")) {
    stop("Replay requires a completed random single trial, not a fixture or formal execution artifact.", call. = FALSE)
  }
  # A representative audit stores a debug-shaped kernel view. Its retained
  # production provenance must still prevent formal trials from entering this
  # public debug replay, before checking sources or dispatching any kernel.
  production <- result[["production_execution"]]
  phase <- result$run_spec[["batch_phase"]]
  if ((!is.null(production) && (!is.list(production) ||
       !identical(production[["test_only"]], TRUE) ||
       !identical(production[["mode"]], "calibration_handoff_debug"))) ||
      identical(phase, "calibration") || identical(phase, "validation")) {
    stop("Formal or malformed production provenance cannot enter public debug replay.", call. = FALSE)
  }
  source_status <- .simulation_replay_source_check(result$run_spec)
  .validate_complete_audit_result(result)
  .validate_complete_trial_component_streams(result$streams)
  reservoir <- .simulation_replay_baselines(result)
  replayed <- runner(result$target_rule, result$design_spec, result$scenario_spec,
    result$run_spec, failure_dir = failure_dir, component_streams = result$streams,
    stage2_reservoir = reservoir)
  if (!is.list(replayed)) stop("Replay runner did not return a result list.", call. = FALSE)
  replayed$replay <- list(purpose = "same_sample_complete_trial_replay",
    new_independent_replicates = 0L, same_sample_kernel_executions = 1L,
    component_states = "exact_original_saved_states",
    baselines = if (is.null(reservoir)) "not_required_on_pre_Stage2_stop" else {
      "exact_saved_history_and_2M_candidate_prefix"
    }, source = source_status,
    qualification = paste("Scientific objects must be compared separately; timing and",
      "audit events may differ when saved baselines are consumed instead of regenerated."))
  replayed
}

# Purpose: replay the original random trial with its actual component states and
# saved Stage 2 baseline rows. Input: saved complete-trial result/failure folder.
# Output: newly executed same-sample result plus explicit replay/source metadata.
# This executes the kernel once; it is never an additional independent MC trial.
replay_complete_trial <- function(result,
    failure_dir = file.path(tempdir(), "complete_trial_replay_failures")) {
  .simulation_replay_dispatch(result, failure_dir, simulate_complete_trial)
}
