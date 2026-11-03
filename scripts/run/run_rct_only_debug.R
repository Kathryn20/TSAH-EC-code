# One stable fixed-input Aim 1 randomized-only benchmark.
args <- commandArgs(trailingOnly = TRUE)
if (length(args) != 1L) stop("Supply one new run ID under results/rct_only_debug/.")
source("R/load_trial_runtime.R")
source("development/debug/rct_only_debug.R")
result <- run_rct_only_debug(args[[1L]])
print(result$analysis[c("estimate", "se", "ci_lower", "ci_upper", "phi2", "analysis_status")])
