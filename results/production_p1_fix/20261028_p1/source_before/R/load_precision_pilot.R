# Isolated working/oracle and conditional numeric pilot.
source("R/source_manifest.R", local = FALSE)
source("R/load_simulation_pilots.R", local = FALSE)
.tsah_load_sources(c("prototype_run.R", "pilot_source_oracle.R", "pilot_bootstrap_precision.R", "pilot_precision_controller.R", "pilot_precision_summary.R"))
