# One H0/H1 current-profile packet pair; no formal Aim 1/calibration/validation.
# Usage: Rscript run_aim1_current_debug.R OUTPUT_DIR PRIOR_PATH_LIST SEED
args <- commandArgs(TRUE)
if (length(args) != 3L) stop("Use OUTPUT_DIR PRIOR_PATH_LIST SEED from the checkout root.")
source("user/aim1_debug.R")
output <- path.expand(args[[1L]])
if (file.exists(output)) stop("Use a new output directory; existing audits are preserved.")
if (!dir.create(output, recursive = TRUE)) stop("Cannot create audit root.")
output <- normalizePath(output)
seed <- as.integer(args[[3L]])
local_paths <- sort(unique(readLines(args[[2L]], warn = FALSE)))
stopifnot(length(local_paths) > 0L, all(file.exists(local_paths)), !anyNA(seed))
ns <- asNamespace("tsahec")
sources_before <- ns$trial_batch_source_fingerprints(ns$tsah_source_files("package"))
book <- data.frame(role = c("current_RCC_calibration", "failed_RCC_prepare", "current_RCC_validation"),
  seed = c(2026111374L, 2026111786L, 2026111787L),
  R = c(2000L, 4000L, 4000L), phase = c("calibration", "validation", "validation"))
book$component_states <- integer(nrow(book))
stopifnot(!seed %in% book$seed)
directory <- file.path(output, "known_RCC_reservations")
dir.create(directory)
known <- character(nrow(book))
for (i in seq_len(nrow(book))) {
  cat("Reconstructing scheduler metadata only:", book$role[[i]], "\n")
  rng <- ns$make_production_component_streams(book$seed[[i]], book$R[[i]], book$phase[[i]])
  known[[i]] <- file.path(directory, paste0(book$role[[i]], "_rng_schedule.csv"))
  utils::write.csv(rng$schedule, known[[i]], row.names = FALSE)
  book$component_states[[i]] <- nrow(rng$schedule)
  rm(rng)
  invisible(gc())
}
utils::write.csv(book, file.path(output, "known_RCC_seed_book.csv"), row.names = FALSE)
prior <- c(local_paths, known)
utils::write.csv(ns$trial_batch_source_fingerprints(prior),
  file.path(output, "prior_rng_sources.csv"), row.names = FALSE)
ns$.aim1_json(list(local_schedule_files = length(local_paths),
  known_RCC_states_reconstructed = sum(book$component_states),
  remaining_RCC_registry_sources_checked = FALSE,
  coverage = paste("Explicit local CSVs plus the three known RCC scheduler reservations.",
    "The remaining remote registry files were not available on this computer.")),
  file.path(output, "rng_coverage.json"))
config <- aim1_debug_config(output, seed, prior)
script <- normalizePath(sub("^--file=", "", grep("^--file=", commandArgs(), value = TRUE)))
result <- run_aim1_debug(config, extra_source_files = script)
stopifnot(identical(sources_before,
  ns$trial_batch_source_fingerprints(ns$tsah_source_files("package"))))
fields <- c("scenario_id", "method", "planning_ess", "n_cc_plan", "checkpoint_index",
  "n_e_final", "n_cc_final", "n_locked_ec", "ess_op", "ess_lock", "final_ec_ess",
  "ate", "se", "ci_lower", "ci_upper", "phi2", "analysis_status")
print(result$method_records[fields], row.names = FALSE)
cat("PASS: two fixed-input packets / eight method executions completed.\n")
cat("PASS: packet invariants and ID-arm outcome pairing checked.\n")
cat("PASS: frozen installed source fingerprints unchanged.\n")
cat("Formal Aim 1/calibration/validation executions: 0/0/0.\n")
cat("Output directory:", output, "\n")
