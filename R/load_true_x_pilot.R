# True-X planning diagnostic only; DGP definitions reuse baseline generation, not outcomes.
source("R/source_manifest.R", local = FALSE)
source("R/load_prediction_pilot.R", local = FALSE)
.tsah_load_sources(c("data_generation.R", "pilot_true_x_models.R", "pilot_true_x_controller.R", "pilot_true_x_summary.R"))
