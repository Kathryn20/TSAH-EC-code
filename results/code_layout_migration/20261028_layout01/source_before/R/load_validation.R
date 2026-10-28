# Production independent-validation entry. Evidence recomputation uses pure
# screening-validation/selection arithmetic; no calibration execution controller
# or candidate search is run or loaded. Legacy debug entry remains unchanged.
source("R/load_simulation_pilots.R", local = FALSE)
source("R/calibration_selection.R", local = FALSE)
source("R/calibration_contract.R", local = FALSE)
for (file in c("validation_frozen.R", "validation_assessment.R", "validation_controller.R",
               "production_runtime.R", "calibration_handoff.R", "validation_production.R",
               "validation_entry.R")) {
  source(file.path("R", file), local = FALSE)
}
