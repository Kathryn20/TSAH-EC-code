# Isolated Batch11 conditional B/B_boot precision pilot, not production.
source("R/source_manifest.R", local = FALSE)
source("R/load_prediction_pilot.R", local = FALSE)
.tsah_load_sources(c("data_generation.R", "pilot_bootstrap_precision.R", "pilot_precision11_adapters.R", "pilot_precision11_controller.R", "pilot_precision11_metrics.R"))
