# Explicit no-data preflight definitions only; never calls the formal preparer.
source("R/source_manifest.R", local = FALSE)
source("R/load_calibration.R", local = FALSE)
.tsah_load_sources(c("calibration_preflight12_candidates.R", "calibration_preflight12_resources.R", "calibration_preflight12.R"))
