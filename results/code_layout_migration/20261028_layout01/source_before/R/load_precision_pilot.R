# Explicit simulation-only pilot; no calibration/search/validation controller.
source("R/load_simulation_pilots.R", local = FALSE)
source("R/prototype_run.R", local = FALSE)
for (file in c("pilot_source_oracle.R", "pilot_bootstrap_precision.R",
               "pilot_precision_controller.R", "pilot_precision_summary.R")) source(file.path("R", file), local = FALSE)
