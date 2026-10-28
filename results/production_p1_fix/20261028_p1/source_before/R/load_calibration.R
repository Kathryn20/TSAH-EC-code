# Production-capable calibration definitions; sourcing executes no search/trial.
# Uses clean runtime, not debug or pilot controllers.
source("R/source_manifest.R", local = FALSE)
source("R/load_trial_runtime.R", local = FALSE)
.tsah_load_sources(c("calibration_contract.R", "calibration_selection.R", "calibration_candidates.R", "validation_frozen.R", "validation_assessment.R", "validation_entry.R", "production_runtime.R", "calibration_handoff.R", "calibration_production.R"))
