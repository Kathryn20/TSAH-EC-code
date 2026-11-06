# One planning-only Stage 2 path paired with the existing Batch 8 audit.
args <- commandArgs(trailingOnly = TRUE)
if (length(args) != 1L) stop("Supply one new run ID under results/planning_only_debug/.")
source("R/load_trial_runtime.R")
source("development/debug/planning_only_debug.R")
result <- run_planning_only_debug(args[[1L]])
print(result$comparison, row.names = FALSE)
