# Independent validation workflow only. No candidate generation, screening,
# ranking or calibration controller is sourced/executed by this loader.
source("R/load_simulation_pilots.R", local = FALSE)
# Pure CP arithmetic is reused without importing the calibration controller.
source("R/calibration_selection.R", local = FALSE)
for (file in c("validation_frozen.R", "validation_entry.R", "validation_assessment.R",
               "validation_controller.R")) {
  source(file.path("R", file), local = FALSE)
}
