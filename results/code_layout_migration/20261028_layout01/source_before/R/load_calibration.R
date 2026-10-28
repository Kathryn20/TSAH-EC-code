# Explicit opt-in production-capable calibration loader; source() runs no trial.
source("R/load_validation_debug.R", local = FALSE)
for (file in c("calibration_candidates.R", "production_runtime.R",
               "calibration_handoff.R", "calibration_production.R")) {
  source(file.path("R", file), local = FALSE)
}
