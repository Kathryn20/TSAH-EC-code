# Run only the finite prototype test fixtures; this is not a simulation driver.
scripts <- c("tests/test_prototype_data_source.R", "tests/test_prototype_ec.R",
             "tests/test_prototype_analysis.R", "tests/test_fixed_input_prototype.R")
source("R/load_fixed_input_prototype.R")
for (script in scripts) {
  cat("\nRunning", script, "\n")
  test_environment <- new.env(parent = globalenv())
  source(script, local = test_environment)
  if (basename(script) == "test_prototype_data_source.R") {
    test_environment$run_prototype_data_source_tests()
  }
}
cat("\nAll fixed-input prototype test scripts passed.\n")
