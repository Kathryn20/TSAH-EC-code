# Compatibility single-trial entry, including the historical debug input builder.
# For a clean reusable engine use R/load_trial_runtime.R.
source("R/source_manifest.R", local = FALSE)
source("R/load_design.R", local = FALSE)
.tsah_load_sources(c("data_generation.R", "stage2_implementation.R", "simulation_data.R", "simulation_reservoir.R", "simulation_audit.R", "simulate_complete_trial.R", "simulation_replay.R", "simulation_debug_rule.R"))
