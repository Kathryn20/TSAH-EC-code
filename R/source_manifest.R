# Explicit source inventory for NEW tasks. Definitions only.
# Historical audits/plans retain their original paths and fingerprints.

.tsah_source_inventory <- function() {
  c(
    "aim1_four_method_debug.R" = "development/debug/aim1_four_method_debug.R",
    "aim1_handoff.R" = "R/simulation/aim1_handoff.R",
    "aim1_plan.R" = "R/simulation/aim1_plan.R",
    "aim1_records.R" = "R/simulation/aim1_records.R",
    "aim1_replicate.R" = "R/simulation/aim1_replicate.R",
    "aim1_sensitivity.R" = "R/simulation/aim1_sensitivity.R",
    "aim1_tables.R" = "R/reporting/aim1_tables.R",
    "aim1_user_runtime.R" = "R/simulation/aim1_user_runtime.R",
    "aim2_user_runtime.R" = "R/simulation/aim2_user_runtime.R",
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
    "data_generation.R" = "R/simulation/data_generation.R",
    "design_config.R" = "R/design/design_config.R",
    "design_recruitment.R" = "R/design/design_recruitment.R",
    "design_reference.R" = "R/design/design_reference.R",
    "design_stage1.R" = "R/design/design_stage1.R",
    "design_target_size.R" = "R/design/design_target_size.R",
    "ec_information.R" = "R/design/ec_information.R",
    "final_analysis.R" = "R/design/final_analysis.R",
    "load_aim1.R" = "R/load_aim1.R",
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
    "matching_planning.R" = "R/design/matching_planning.R",
    "matching_selector.R" = "R/design/matching_selector.R",
    "matching_stage2_debug.R" = "development/debug/matching_stage2_debug.R",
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
    "planning_only_debug.R" = "development/debug/planning_only_debug.R",
    "production_runtime.R" = "R/simulation/production_runtime.R",
    "prototype_run.R" = "development/debug/prototype_run.R",
    "rct_only_debug.R" = "development/debug/rct_only_debug.R",
    "runtime_support.R" = "R/common/runtime_support.R",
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
    "source_ps.R" = "R/design/source_ps.R",
    "stage2_comparators.R" = "R/simulation/stage2_comparators.R",
    "stage2_implementation.R" = "R/simulation/stage2_implementation.R",
    "table8_export.R" = "R/reporting/table8_export.R",
    "target_bounds_comparison.R" = "development/preflight/target_bounds_comparison.R",
    "target_bounds_refinement.R" = "development/preflight/target_bounds_refinement.R",
    "target_size_planning.R" = "R/design/target_size_planning.R",
    "validation_assessment.R" = "R/validation/validation_assessment.R",
    "validation_controller.R" = "development/debug/validation_controller.R",
    "validation_entry.R" = "R/validation/validation_entry.R",
    "validation_frozen.R" = "R/validation/validation_frozen.R",
    "validation_production.R" = "R/validation/validation_production.R"
  )
}

# Old module names resolve only for maintained compatibility loaders.
# These aliases never translate or re-stamp historical audit fingerprints.
.tsah_source_aliases <- function() {
  list(
    "prototype_core.R" = c("runtime_support.R", "design_config.R"),
    "prototype_source.R" = "source_ps.R",
    "prototype_analysis.R" = "final_analysis.R",
    "prototype_ec.R" = c("ec_information.R", "stage2_implementation.R"),
    "prototype_data.R" = "data_generation.R",
    "aim1_methods.R" = c("matching_planning.R", "stage2_comparators.R")
  )
}

# Purpose: resolve explicit canonical module names or documented old basenames.
# Input: module names. Output: unique live paths; no filesystem scan at runtime.
tsah_source_path <- function(files) {
  inventory <- .tsah_source_inventory()
  aliases <- .tsah_source_aliases()
  if (!is.character(files) || anyNA(files) ||
      any(!files %in% c(names(inventory), names(aliases)))) {
    stop("Unknown source name; use the explicit TSAH-EC source inventory.", call. = FALSE)
  }
  resolved <- unlist(lapply(files, function(name) {
    if (name %in% names(aliases)) aliases[[name]] else name
  }), use.names = FALSE)
  unique(unname(inventory[resolved]))
}

# Purpose: declare fingerprint coverage without loading DGP, debug or user code.
# Input: workflow scope. Output: complete canonical paths for that workflow.
tsah_source_files <- function(scope = c("simulation", "design", "calibration", "validation",
                                         "production", "aim1", "package", "all")) {
  scope <- match.arg(scope)
  design <- c("runtime_support.R", "design_config.R", "planning_helpers.R",
    "target_size_planning.R", "design_reference.R", "design_stage1.R",
    "design_target_size.R", "source_ps.R", "design_recruitment.R",
    "ec_information.R", "matching_selector.R", "matching_planning.R", "final_analysis.R")
  simulation <- c("data_generation.R", "simulation_data.R", "simulation_reservoir.R",
    "stage2_implementation.R", "simulation_audit.R", "simulate_complete_trial.R",
    "simulation_replay.R", "simulation_replicates.R", "simulation_summary.R", "simulation_runtime.R")
  shared <- c("calibration_selection.R", "calibration_contract.R", "validation_frozen.R",
    "validation_assessment.R", "validation_entry.R", "production_runtime.R", "calibration_handoff.R")
  calibration <- c("calibration_candidates.R", "calibration_production.R")
  validation <- "validation_production.R"
  aim1 <- c("load_design.R", "load_aim1.R", design, "data_generation.R",
    "stage2_implementation.R", "stage2_comparators.R", "simulation_audit.R",
    "aim1_sensitivity.R", "aim1_handoff.R", "aim1_plan.R", "aim1_records.R", "aim1_replicate.R",
    "aim1_tables.R")
  production <- c("load_design.R", "load_trial_runtime.R", "load_calibration.R",
    "load_validation.R", design, simulation, shared, calibration, validation)
  files <- switch(scope,
    design = c("load_design.R", design),
    simulation = c("load_design.R", "load_trial_runtime.R", design, simulation),
    calibration = c("load_design.R", "load_trial_runtime.R", "load_calibration.R",
                    design, simulation, shared, calibration),
    validation = c("load_design.R", "load_trial_runtime.R", "load_validation.R",
                   design, simulation, shared, validation),
    production = production,
    aim1 = aim1,
    package = c(production, aim1, "table8_export.R"),
    all = names(.tsah_source_inventory()))
  unique(tsah_source_path(c("source_manifest.R", files)))
}

# Imports are definitions only: no patient generation, plan preparation or tests.
.tsah_load_sources <- function(files) {
  for (path in tsah_source_path(files)) source(path, local = FALSE)
  invisible(NULL)
}
