# Metadata-only unit checks for failed-prepare reservations; no real RNG/data.
library(tsahec)
real <- asNamespace("tsahec")
args <- commandArgs(TRUE)
prepare_path <- normalizePath(if (length(args)) args[[1L]] else
  "exports/TSAH-EC-RCC-b5ae76e/aim2_validation_R4000/aim2-validation-R4000-b5ae76e-rccfix2/prepare.R")
module <- new.env(parent = globalenv())
sys.source(prepare_path, module)
root <- tempfile("failed-prepare-unit-", tmpdir = tempdir())
dir.create(root)
root <- normalizePath(root, mustWork = TRUE)
old <- file.path(root, "failed")
dir.create(old)
protocol <- list(new_review_dir = old, new_seed = 2026111786L,
  calibration_id = "unit-calibration", bundle_signature = "unit-bundle")
saveRDS(protocol, file.path(old, "budget_amendment.rds"))
writeLines(c("# Private synthetic test module; not a production adapter.",
  "load_validation_budget_engine <- function(path) {",
  " stopifnot(readRDS(path)$calibration_id == 'unit-calibration')",
  " invisible(NULL)", "}"), file.path(old, "budget_amendment.R"))
writeLines("Error: Validation batch tasks/budgets/context differ from the sealed plan.",
  file.path(old, "prepare.log"))
files <- list.files(old, full.names = TRUE)
before <- tools::md5sum(files)
ns <- new.env(parent = emptyenv())
ns$trial_batch_source_fingerprints <- real$trial_batch_source_fingerprints
ns$.batch4_rds <- real$.batch4_rds
calls <- 0L
ns$make_production_component_streams <- function(seed, R, phase, prior) {
  stopifnot(seed == 2026111786L, R == 4000L, phase == "validation",
    identical(prior, "unit-calibration-state"))
  calls <<- calls + 1L
  list(schedule = data.frame(rng_state = paste0("unit-metadata-not-RNG-", seq_len(88000L))))
}
evidence <- list(search_spec = list(rng_schedule = data.frame(rng_state = "unit-calibration-state")))
bundle <- list(calibration_id = "unit-calibration", bundle_signature = "unit-bundle")
fresh <- function() { path <- tempfile("new-", tmpdir = root); dir.create(path); path }
review <- fresh()
states <- module$validation_reserve_failed_prepare(ns, old, review, evidence, bundle)
saved <- readRDS(file.path(review, "failed_prepare_reservation", "provenance.rds"))
stopifnot(length(states) == 88000L, calls == 1L,
  identical(before, tools::md5sum(files)), saved$seed == 2026111786L,
  saved$formal_validation_trials_executed == 0L, saved$bootstrap_draws_executed == 0L)
cat("PASS: 88000 synthetic reservation rows saved only in new review; old input hashes unchanged.\n")
reject <- function() {
  error <- tryCatch({ module$validation_reserve_failed_prepare(ns, old, fresh(), evidence, bundle); NULL },
                    error = identity)
  stopifnot(inherits(error, "error"), calls == 1L)
}
dir.create(file.path(old, "workflow")); reject(); unlink(file.path(old, "workflow"), recursive = TRUE)
saveRDS(list(), file.path(old, "validation_plan.rds")); reject(); unlink(file.path(old, "validation_plan.rds"))
writeLines("Different error", file.path(old, "prepare.log")); reject()
writeLines("Error: Validation batch tasks/budgets/context differ from the sealed plan.", file.path(old, "prepare.log"))
protocol$new_seed <- 1L; saveRDS(protocol, file.path(old, "budget_amendment.rds")); reject()
cat("PASS: started workflow, completed plan, different error and wrong old seed rejected before scheduler fixture.\n")
cat("Actual RNG allocations/patients/outcomes/trials/bootstrap/Slurm jobs: 0.\n")
