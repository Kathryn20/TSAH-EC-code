# Explicit Batch 5 controller entry. Neither design nor ordinary simulation
# loaders acquire calibration controllers as a side effect.
source("R/load_simulation_pilots.R", local = FALSE)
for (file in c("calibration_candidates.R", "calibration_selection.R",
               "calibration_controller.R", "calibration_debug_inputs.R")) {
  source(file.path("R", file), local = FALSE)
}
