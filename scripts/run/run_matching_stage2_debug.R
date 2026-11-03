# One Matching Stage 2 path paired with the existing Batch 8 audit.
args <- commandArgs(trailingOnly = TRUE)
if (length(args) != 1L) stop("Supply one new run ID under results/matching_stage2_debug/.")
source("R/load_trial_runtime.R")
source("development/debug/matching_selector.R")
source("development/debug/matching_stage2_debug.R")
result <- run_matching_stage2_debug(args[[1L]])
print(result$comparison, row.names = FALSE)
