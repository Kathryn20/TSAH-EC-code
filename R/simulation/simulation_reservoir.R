# Common baseline reservoir for matched candidate comparisons only.
# Source: manuscript 3862145, Section 7 shared historical data/common patient
# sequence and Supplement S2 matched replicate/component streams.

# Purpose: generate one common history and fixed-capacity trial baseline frame.
# Inputs: maximum M across the fixed search, prepared scenario and named streams.
# Output: sealed baseline-only reservoir. No outcome or allocation is generated.
make_stage2_reservoir <- function(capacity_M, scenario, streams) {
  capacity_M <- .simulation_count(capacity_M, "capacity_M", 1L,
                                   floor(.Machine$integer.max / 2))
  data <- generate_stage2_baselines(capacity_M, scenario, streams)
  payload <- list(schema = "tsah_shared_stage2_baselines_v1", capacity_M = capacity_M,
    scenario_signature = scenario$scenario_signature,
    baseline_streams = streams[c("historical_baselines", "trial_baselines")],
    historical = data$historical, trial_candidates = data$trial_candidates)
  out <- c(payload, list(reservoir_signature = .simulation_signature(payload)))
  validate_stage2_reservoir(out, scenario, streams)
  out
}

# Purpose: bind shared baseline data to their scenario, streams and exact bytes.
# Input: one reservoir and expected generating inputs. Output: validation only.
validate_stage2_reservoir <- function(reservoir, scenario, streams) {
  validate_simulation_scenario(scenario)
  .simulation_streams(streams, c("historical_baselines", "trial_baselines"))
  required <- c("schema", "capacity_M", "scenario_signature", "baseline_streams",
                "historical", "trial_candidates", "reservoir_signature")
  if (!is.list(reservoir) || !identical(names(reservoir), required) ||
      !identical(reservoir$schema, "tsah_shared_stage2_baselines_v1") ||
      !identical(reservoir$scenario_signature, scenario$scenario_signature) ||
      !identical(reservoir$baseline_streams,
                 streams[c("historical_baselines", "trial_baselines")])) {
    stop("Shared baseline reservoir does not bind to this scenario and streams.", call. = FALSE)
  }
  cap <- .simulation_count(reservoir$capacity_M, "reservoir capacity", 1L,
                            floor(.Machine$integer.max / 2))
  if (!identical(reservoir$reservoir_signature,
      .simulation_signature(reservoir[setdiff(names(reservoir), "reservoir_signature")]))) {
    stop("Shared baseline reservoir changed after generation.", call. = FALSE)
  }
  covariates <- paste0("X", 1:6)
  for (name in c("historical", "trial_candidates")) {
    frame <- reservoir[[name]]
    wanted <- c("id", covariates, if (name == "historical") "hist_component")
    if (!is.data.frame(frame) || !identical(names(frame), wanted)) {
      stop("Reservoir frames must contain only the prespecified baseline fields.", call. = FALSE)
    }
    validate_prototype_baselines(frame, list(covariates = covariates))
  }
  if (nrow(reservoir$historical) != scenario$n_H ||
      nrow(reservoir$trial_candidates) != 2L * cap ||
      !identical(reservoir$trial_candidates$id, sprintf("T_%04d", seq_len(2L * cap))) ||
      any(!reservoir$historical$hist_component %in% c("shifted", "trial_aligned"))) {
    stop("Reservoir capacity, stable IDs or historical metadata disagree.", call. = FALSE)
  }
  invisible(TRUE)
}

# Purpose: supply an active candidate only its needed prefix of common capacity.
# Input: realized M, scenario/streams and sealed reservoir. Output: the legacy
# baseline interface with fixed n_H and exactly 2*M candidates; these are not
# actual enrollment and no unaccrued patient enters the design's Source PS.
consume_stage2_reservoir <- function(M, scenario, streams, reservoir, audit = NULL) {
  M <- .simulation_count(M, "M", 1L, floor(.Machine$integer.max / 2))
  validate_stage2_reservoir(reservoir, scenario, streams)
  if (M > reservoir$capacity_M) stop("M exceeds the sealed common reservoir.", call. = FALSE)
  audit_event(audit, "stage2_generation", "shared_baseline_reservoir_consumed",
    list(M = M, capacity_M = reservoir$capacity_M,
      reservoir_signature = reservoir$reservoir_signature,
      n_historical = nrow(reservoir$historical), n_trial_candidates = 2L * M,
      candidate_capacity_not_actual_enrollment = TRUE, outcomes_generated = FALSE))
  list(historical = reservoir$historical,
       trial_candidates = reservoir$trial_candidates[seq_len(2L * M), , drop = FALSE])
}
