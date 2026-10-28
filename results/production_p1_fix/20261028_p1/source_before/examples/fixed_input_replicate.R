# Run from repository root: /opt/homebrew/bin/Rscript examples/fixed_input_replicate.R
# This deliberately executes ONE debug replicate, not a calibration study.
source("R/load_fixed_input_prototype.R")
config <- prototype_config(x = 30L, M = 52L, B = 50L, B_boot = 100L,
                           scenario = "H1", seed = 20261026L)
result <- run_fixed_input_replicate(config)
args <- commandArgs(trailingOnly = TRUE)
path <- if (length(args)) args[1L] else "results/fixed_input_prototype/seed_20261026"
files <- write_replicate_audit(result, path)
summary <- prototype_replicate_summary(result)
print(summary[c("x", "M", "planning_ess", "n_cc_plan", "n_e", "n_cc",
                 "n_locked_ec", "n_new", "estimate", "se", "ci_lower", "ci_upper",
                 "phi2", "analysis_status", "fallback_reason")])
cat("Audit packet:", files$path, "\n")
cat("Single debug replicate only; no operating-characteristic claim.\n")
