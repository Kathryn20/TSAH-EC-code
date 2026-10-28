# Run from the repository root: Rscript examples/fixed_input_target_size.R
# Working thresholds only: this example is NOT a calibrated design.
source("R/design/planning_helpers.R")

result <- select_target_size(
  n_S = 49, x = 30,
  control_prior = c(0.45, 0.55), # Beta shapes; mean 0.45, strength k = 1.
  eta = 0.95, theta_U = 0.55, theta_L = 0.10,
  candidates = 1:150
)

dir.create("results/target_size_example", recursive = TRUE, showWarnings = FALSE)
write.csv(result$grid, "results/target_size_example/prep_grid.csv", row.names = FALSE)
capture.output({
  cat("Exploratory fixed-input planning; no design calibration performed.\n")
  print(result[c("M", "status", "config")])
  cat("\nPreP at selected candidate sizes:\n")
  print(subset(result$grid, m %in% c(1, 10, 20, 40, 60, 80, 100, 120, 150)), row.names = FALSE)
  if (result$M > 0) {
    cat("\nFirst qualifying candidate and its immediate neighbors:\n")
    print(subset(result$grid, abs(m - result$M) <= 2), row.names = FALSE)
    stopifnot(all(result$grid$PreP[result$grid$m < result$M] < result$config$theta_U))
  }
  cat("\nSmallest eligible size under alternative WORKING theta_U values:\n")
  for (threshold in c(0.50, 0.55, 0.60)) {
    eligible <- result$grid$m[result$grid$PreP >= threshold]
    cat("theta_U =", threshold, ":",
        if (length(eligible)) min(eligible) else "none within 1:150", "\n")
  }
  cat("\nSource checksums:\n")
  print(tools::md5sum(c("R/design/planning_helpers.R", "examples/fixed_input_target_size.R")))
  print(sessionInfo())
}, file = "results/target_size_example/summary.txt")
cat(readLines("results/target_size_example/summary.txt"), sep = "\n")
