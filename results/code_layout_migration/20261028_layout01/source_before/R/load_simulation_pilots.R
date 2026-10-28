# Explicit small-pilot entry point. Design and single-trial loaders retain their
# existing scope; no calibration, rule selection or validation is loaded here.
source("R/load_simulation.R", local = FALSE)
for (file in c("simulation_replicates.R", "simulation_summary.R", "simulation_pilot.R")) {
  source(file.path("R", file), local = FALSE)
}
