# Deterministic directory/loader/source-contract checks only; no simulation.
source("tests/test_code_layout.R", local = FALSE)
args <- commandArgs(TRUE)
result <- if (length(args)) run_code_layout_tests(args[[1L]]) else run_code_layout_tests()
cat("Code-layout structural checks: ", result$checks, " passed; no trial/RNG draws.\n", sep = "")
