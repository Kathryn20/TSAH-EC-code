# Unit/deterministic/saved replay only. No extra unregistered Monte Carlo banks.
source("R/load_precision11_pilot.R")
source("tests/test_precision11_adapters.R")
a <- run_precision11_adapter_tests()
source("tests/test_precision11_metrics.R")
b <- run_precision11_metric_tests()
source("tests/test_precision11_controller.R")
c <- run_precision11_controller_tests()
cat("Batch11 local checks:",a+b+c,"; formal calibration/validation0.\n")
