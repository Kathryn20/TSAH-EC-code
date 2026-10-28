# Deterministic/unit/saved-bank checks only. No new pilot banks or complete trials.
source("R/load_true_x_pilot.R")
source("tests/test_true_x_models.R")
a <- run_true_x_model_tests()
source("tests/test_true_x_summary.R")
b <- run_true_x_summary_tests()
source("tests/test_true_x_controller.R")
c <- run_true_x_controller_tests()
cat("Batch10 local checks:",a+b+c,"; Stage2/bootstrap/calibration/validation=0.\n")
