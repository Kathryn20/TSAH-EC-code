# Read-only verification of an existing current-profile debug audit.
# Usage from checkout: Rscript verify_aim1_current_saved.R OUTPUT_DIR
args <- commandArgs(TRUE)
if (length(args) != 1L) stop("Supply the existing debug output directory.")
source("user/aim1_debug.R")
root <- normalizePath(args[[1L]], mustWork = TRUE)
plan <- readRDS(file.path(root, "user_plan.rds"))
engine <- aim1_debug_engine(file.path(.aim1_debug_root, "scripts/run/run_aim1_current_debug.R"))
engine$validate_aim1_plan(plan)
for (id in plan$tasks$task_id) {
  value <- readRDS(file.path(root, id, "replicate.rds"))
  checks <- verify_aim1_debug_packet(value, plan)
  stopifnot(checks$all_passed)
}
cat("PASS: saved debug plan, two packet audits and all invariant checks.\n")
cat("No patient generation, model fitting, bootstrap, trial or RNG calls performed by this verifier.\n")
