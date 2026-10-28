# Batch 10 only: conditional true-X planning diagnostic. Production entry points
# never source this loader. Existing DGP definitions are loaded solely to reuse
# .prototype_draw_baselines; no outcomes, recruitment or trial runner is called.
source("R/load_prediction_pilot.R", local=FALSE)
source("R/prototype_data.R", local=FALSE)
for (file in c("pilot_true_x_models.R", "pilot_true_x_controller.R",
               "pilot_true_x_summary.R")) source(file.path("R",file),local=FALSE)
