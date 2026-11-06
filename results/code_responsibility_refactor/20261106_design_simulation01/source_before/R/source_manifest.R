# Explicit source inventory for the reorganized code. Definitions only.
# Paths are for NEW tasks; saved fingerprints are never translated or re-stamped.

.tsah_source_inventory <- function() {
  c(
    "calibration_candidates.R" = "R/calibration/calibration_candidates.R",
    "calibration_contract.R" = "R/calibration/calibration_contract.R",
    "calibration_controller.R" = "development/debug/calibration_controller.R",
    "calibration_debug_inputs.R" = "development/debug/calibration_debug_inputs.R",
    "calibration_handoff.R" = "R/calibration/calibration_handoff.R",
    "calibration_preflight12.R" = "development/preflight/calibration_preflight12.R",
    "calibration_preflight12_candidates.R" = "development/preflight/calibration_preflight12_candidates.R",
    "calibration_preflight12_resources.R" = "development/preflight/calibration_preflight12_resources.R",
    "calibration_production.R" = "R/calibration/calibration_production.R",
    "calibration_selection.R" = "R/calibration/calibration_selection.R",
    "design_recruitment.R" = "R/design/design_recruitment.R",
    "design_reference.R" = "R/design/design_reference.R",
    "design_stage1.R" = "R/design/design_stage1.R",
    "design_target_size.R" = "R/design/design_target_size.R",
    "load_calibration.R" = "R/load_calibration.R",
    "load_calibration_debug.R" = "R/load_calibration_debug.R",
    "load_calibration_preflight12.R" = "R/load_calibration_preflight12.R",
    "load_design.R" = "R/load_design.R",
    "load_fixed_input_prototype.R" = "R/load_fixed_input_prototype.R",
    "load_precision11_pilot.R" = "R/load_precision11_pilot.R",
    "load_precision_pilot.R" = "R/load_precision_pilot.R",
    "load_prediction_pilot.R" = "R/load_prediction_pilot.R",
    "load_simulation.R" = "R/load_simulation.R",
    "load_simulation_pilots.R" = "R/load_simulation_pilots.R",
    "load_trial_runtime.R" = "R/load_trial_runtime.R",
    "load_true_x_pilot.R" = "R/load_true_x_pilot.R",
    "load_validation.R" = "R/load_validation.R",
    "load_validation_debug.R" = "R/load_validation_debug.R",
    "matching_selector.R" = "R/design/matching_selector.R",
    "pilot_bootstrap_precision.R" = "development/pilots/pilot_bootstrap_precision.R",
    "pilot_precision11_adapters.R" = "development/pilots/pilot_precision11_adapters.R",
    "pilot_precision11_controller.R" = "development/pilots/pilot_precision11_controller.R",
    "pilot_precision11_metrics.R" = "development/pilots/pilot_precision11_metrics.R",
    "pilot_precision_controller.R" = "development/pilots/pilot_precision_controller.R",
    "pilot_precision_summary.R" = "development/pilots/pilot_precision_summary.R",
    "pilot_prediction_controller.R" = "development/pilots/pilot_prediction_controller.R",
    "pilot_prediction_models.R" = "development/pilots/pilot_prediction_models.R",
    "pilot_prediction_summary.R" = "development/pilots/pilot_prediction_summary.R",
    "pilot_source_oracle.R" = "development/pilots/pilot_source_oracle.R",
    "pilot_true_x_controller.R" = "development/pilots/pilot_true_x_controller.R",
    "pilot_true_x_models.R" = "development/pilots/pilot_true_x_models.R",
    "pilot_true_x_summary.R" = "development/pilots/pilot_true_x_summary.R",
    "planning_helpers.R" = "R/design/planning_helpers.R",
    "production_runtime.R" = "R/common/production_runtime.R",
    "prototype_analysis.R" = "R/design/prototype_analysis.R",
    "prototype_core.R" = "R/common/prototype_core.R",
    "prototype_data.R" = "R/simulation/prototype_data.R",
    "prototype_ec.R" = "R/design/prototype_ec.R",
    "prototype_run.R" = "development/debug/prototype_run.R",
    "prototype_source.R" = "R/design/prototype_source.R",
    "simulate_complete_trial.R" = "R/simulation/simulate_complete_trial.R",
    "simulation_audit.R" = "R/simulation/simulation_audit.R",
    "simulation_data.R" = "R/simulation/simulation_data.R",
    "simulation_debug_rule.R" = "development/debug/simulation_debug_rule.R",
    "simulation_pilot.R" = "development/debug/simulation_pilot.R",
    "simulation_replay.R" = "R/simulation/simulation_replay.R",
    "simulation_replicates.R" = "R/simulation/simulation_replicates.R",
    "simulation_reservoir.R" = "R/simulation/simulation_reservoir.R",
    "simulation_runtime.R" = "R/simulation/simulation_runtime.R",
    "simulation_summary.R" = "R/simulation/simulation_summary.R",
    "source_manifest.R" = "R/source_manifest.R",
    "target_size_planning.R" = "R/design/target_size_planning.R",
    "validation_assessment.R" = "R/validation/validation_assessment.R",
    "validation_controller.R" = "development/debug/validation_controller.R",
    "validation_entry.R" = "R/validation/validation_entry.R",
    "validation_frozen.R" = "R/validation/validation_frozen.R",
    "validation_production.R" = "R/validation/validation_production.R"
  )
}

# Purpose: resolve known live implementation names; never resolve historical audit paths.
# Input: registered basenames. Output: repository-relative implementation paths.
tsah_source_path <- function(files) {
  inventory <- .tsah_source_inventory()
  if (!is.character(files) || anyNA(files) || any(!files %in% names(inventory))) {
    stop("Unknown source name; use the explicit TSAH-EC source inventory.", call. = FALSE)
  }
  unname(inventory[files])
}

# Purpose: declare complete provenance by workflow without scanning or loading debug code.
# Input: workflow scope. Output: unique source paths, including manifest and entry loaders.
tsah_source_files <- function(scope = c("simulation", "design", "calibration", "validation",
                                         "production", "all")) {
  scope <- match.arg(scope)
  design <- c("planning_helpers.R", "target_size_planning.R", "prototype_core.R", "design_reference.R", "design_stage1.R", "design_target_size.R", "prototype_source.R", "design_recruitment.R", "prototype_ec.R", "matching_selector.R", "prototype_analysis.R")
  simulation <- c("prototype_data.R", "simulation_data.R", "simulation_reservoir.R", "simulation_audit.R", "simulate_complete_trial.R", "simulation_replay.R", "simulation_replicates.R", "simulation_summary.R", "simulation_runtime.R")
  shared <- c("calibration_selection.R", "calibration_contract.R", "validation_frozen.R", "validation_assessment.R", "validation_entry.R", "production_runtime.R", "calibration_handoff.R")
  calibration <- c("calibration_candidates.R", "calibration_production.R")
  validation <- c("validation_production.R")
  files <- switch(scope,
    design = c("load_design.R", design),
    simulation = c("load_design.R", "load_trial_runtime.R", design, simulation),
    calibration = c("load_design.R", "load_trial_runtime.R", "load_calibration.R",
                    design, simulation, shared, calibration),
    validation = c("load_design.R", "load_trial_runtime.R", "load_validation.R",
                   design, simulation, shared, validation),
    production = c("load_design.R", "load_trial_runtime.R", "load_calibration.R",
                   "load_validation.R", design, simulation, shared, calibration, validation),
    all = names(.tsah_source_inventory()))
  unique(tsah_source_path(c("source_manifest.R", files)))
}

# Internal loader helper; importing modules allocates no patient data or RNG.
.tsah_load_sources <- function(files) {
  for (path in tsah_source_path(files)) source(path, local = FALSE)
  invisible(NULL)
}
