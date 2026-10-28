# Single-trial simulation entry point; no outer repeat/search/calibration loop.
source("R/load_design.R", local = FALSE)
for (file in c("prototype_data.R", "simulation_data.R", "simulation_reservoir.R", "simulation_debug_rule.R",
               "simulation_audit.R", "simulate_complete_trial.R", "simulation_replay.R")) {
  source(file.path("R", file), local = FALSE)
}
