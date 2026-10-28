# Isolated planning-only prediction pilot; no DGP or Stage2/search/validation controller.
source("R/source_manifest.R", local = FALSE)
source("R/load_design.R", local = FALSE)
.tsah_load_sources(c("simulation_data.R", "simulation_replicates.R", "pilot_source_oracle.R", "pilot_prediction_models.R", "pilot_prediction_controller.R", "pilot_prediction_summary.R"))
