# Explicit Batch 9 planning-only loader; no DGP, Stage 2 runner, candidate search,
# calibration or validation controller. Production loaders never source this.
source("R/load_design.R", local=FALSE)
for (file in c("simulation_data.R", "simulation_replicates.R", "pilot_source_oracle.R",
               "pilot_prediction_models.R", "pilot_prediction_controller.R",
               "pilot_prediction_summary.R")) source(file.path("R",file),local=FALSE)
