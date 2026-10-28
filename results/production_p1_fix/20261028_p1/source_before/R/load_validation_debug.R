# Opt-in independent validation fixture workflow, not production qualification.
source("R/source_manifest.R", local = FALSE)
source("R/load_simulation_pilots.R", local = FALSE)
.tsah_load_sources(c("calibration_selection.R", "validation_frozen.R", "validation_entry.R", "validation_assessment.R", "validation_controller.R"))
