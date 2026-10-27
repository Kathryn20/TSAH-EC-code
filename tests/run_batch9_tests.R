# Saved-bank replay and mocked control tests only; no new pilot banks/trials.
source("tests/test_prediction_models.R")
a <- run_prediction_model_tests()
source("tests/test_prediction_controller.R")
b <- run_prediction_controller_tests()
source("tests/test_prediction9_interfaces.R")
c <- run_prediction9_interface_tests()
cat("Batch 9 local checks:",a+b+c,"; Stage2/calibration/validation: 0.\n")
