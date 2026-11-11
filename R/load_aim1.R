# Fixed-input four-method engine. Definitions only; no patient or RNG draws.
source("R/load_design.R", local = FALSE)
.tsah_load_sources(c("data_generation.R", "stage2_implementation.R",
  "stage2_comparators.R", "simulation_audit.R", "aim1_sensitivity.R", "aim1_handoff.R", "aim1_plan.R",
  "aim1_records.R", "aim1_replicate.R", "aim1_tables.R"))
