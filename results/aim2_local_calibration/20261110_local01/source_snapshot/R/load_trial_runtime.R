# Complete-trial simulation runtime: generate data, apply design and record.
# Definitions only; no debug fixture, candidate search, pilot or user controller.
source("R/source_manifest.R", local = FALSE)
source("R/load_design.R", local = FALSE)
.tsah_load_sources(c("data_generation.R", "simulation_data.R", "simulation_reservoir.R",
  "stage2_implementation.R", "simulation_audit.R", "simulate_complete_trial.R",
  "simulation_replay.R", "simulation_replicates.R", "simulation_summary.R", "simulation_runtime.R"))
