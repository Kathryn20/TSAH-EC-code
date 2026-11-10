# Production validation definitions; no candidate-generation/search/ranking controller,
# debug workflow, or pilot is loaded. Pure evidence arithmetic is shared.
source("R/source_manifest.R", local = FALSE)
source("R/load_trial_runtime.R", local = FALSE)
.tsah_load_sources(c("calibration_selection.R", "calibration_contract.R", "validation_frozen.R", "validation_assessment.R", "production_runtime.R", "calibration_handoff.R", "validation_production.R", "validation_entry.R"))
