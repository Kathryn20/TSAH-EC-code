# Historical fixed-input entry; public functions and debug defaults retained.
# Definitions only; simulation adapters are explicitly loaded here, not by design.
source("R/source_manifest.R", local = FALSE)
.tsah_load_sources(c("runtime_support.R", "design_config.R", "data_generation.R",
  "source_ps.R", "design_recruitment.R", "ec_information.R",
  "stage2_implementation.R", "final_analysis.R", "prototype_run.R"))
