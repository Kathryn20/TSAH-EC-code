# Batch11 only: approved conditional B/B_boot precision pilot. Production and
# manuscript rules remain unchanged; no calibration or validation loader.
source("R/load_prediction_pilot.R", local=FALSE)
source("R/prototype_data.R", local=FALSE)
source("R/pilot_bootstrap_precision.R", local=FALSE)
for(file in c("pilot_precision11_adapters.R","pilot_precision11_controller.R",
               "pilot_precision11_metrics.R")) source(file.path("R",file),local=FALSE)
