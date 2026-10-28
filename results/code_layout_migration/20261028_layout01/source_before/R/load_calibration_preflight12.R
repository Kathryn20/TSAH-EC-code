# Explicit no-data preflight. Definitions only; never calls the formal preparer.
source("R/load_calibration.R", local = FALSE)
for (file in c("calibration_preflight12_candidates.R", "calibration_preflight12_resources.R",
               "calibration_preflight12.R")) source(file.path("R", file), local = FALSE)
