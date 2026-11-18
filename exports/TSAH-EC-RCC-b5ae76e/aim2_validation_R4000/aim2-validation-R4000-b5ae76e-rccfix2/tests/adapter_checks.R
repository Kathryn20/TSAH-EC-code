# Pure typed-contract tests with a private dummy namespace. No scientific calls.
library(tsahec)
real <- asNamespace("tsahec")
args <- commandArgs(TRUE)
path <- normalizePath(if (length(args)) args[[1L]] else
  "exports/TSAH-EC-RCC-b5ae76e/aim2_validation_R4000/aim2-validation-R4000-b5ae76e-rccfix2/budget_amendment.R")
module <- new.env(parent = baseenv())
sys.source(path, envir = module)
dummy <- new.env(parent = real)
for (name in c(".tsahec_package_provenance", ".simulation_signature", ".simulation_count",
  ".production_budget", ".aim1_sources", "tsah_source_files", "trial_batch_source_fingerprints",
  "check_validation_readiness", "prepare_trial_batch", ".run_validation_dispatch", "run_independent_validation",
  "read_independent_validation", ".aim1_read_validated_handoff", "prepare_aim1_plan",
  "validate_aim1_plan", "run_aim1_replicate")) {
  assign(name, get(name, envir = real), envir = dummy)
}
dummy$.validate_frozen_calibrated_bundle <- function(bundle, verify_sources = TRUE) invisible(TRUE)
dummy$check_validation_readiness <- function(selection, bundle, evidence) list(ready=TRUE)
dummy$.validate_independent_validation_plan <- function(plan, verify_sources = TRUE) {
  .production_budget(plan$budget, formal = TRUE, purpose = "validation")
  invisible(TRUE)
}
environment(dummy$.validate_independent_validation_plan) <- dummy
dummy$make_independent_validation_plan <- function(calibration_evidence, frozen_bundle,
    R, master_seed, validation_id, output_dir, prior_rng_schedule_files = NULL,
    source_files = character()) {
  value <- list(schema = "unit_fixture_not_actual_validation_plan",
    budget = .production_budget(list(R = R, B = 1000L, B_boot = 1000L), TRUE, "validation"),
    master_seed = as.integer(master_seed), output_dir = output_dir,
    frozen_bundle = frozen_bundle, calibration_evidence = calibration_evidence,
    source_fingerprints = trial_batch_source_fingerprints(source_files))
  .validate_independent_validation_plan(value)
  value
}
environment(dummy$make_independent_validation_plan) <- dummy

loader <- module$load_validation_budget_engine
unit_scope <- new.env(parent = environment(loader))
unit_scope$requireNamespace <- function(...) TRUE
unit_scope$asNamespace <- function(name) {
  stopifnot(identical(name, "tsahec"))
  dummy
}
environment(loader) <- unit_scope
root <- tempfile("r4000-protocol-unit-", tmpdir = "/private/tmp")
dir.create(root)
review <- file.path(root, "new-review")
dir.create(review)
old_file <- file.path(root, "old-plan.rds")
old <- list(schema = "unit_fixture_not_actual_validation_plan",
  budget = list(R = 5000L, B = 1000L, B_boot = 1000L),
  validation_plan_signature = "unit-signature", output_dir = file.path(root, "old-workflow"),
  master_seed = 2026111775L, calibration_id = "unit-calibration",
  frozen_design_id = "unit-design", evidence_signature = "unit-evidence",
  frozen_bundle = list(bundle_signature = "unit-bundle", manuscript_commit = "unit-manuscript",
    calibration_id="unit-calibration", frozen_design_id="unit-design", evidence_signature="unit-evidence",
    selection=list(selected_candidate_id="candidate-2d3d32b16232d272"),
    implementation_spec=list(B=1000L,B_boot=1000L)),
  calibration_evidence = list(status="completed_with_winner",mode="formal_calibration",test_only=FALSE,
    calibration_id="unit-calibration",integrity_signature="unit-evidence",
    selected_candidate_id = "candidate-2d3d32b16232d272",
    search_spec = list(master_seed = 2026111374L)))
saveRDS(old, old_file)
bundle_path <- file.path(root,"frozen_design.rds")
evidence_path <- file.path(root,"calibration_evidence.rds")
saveRDS(old$frozen_bundle,bundle_path)
saveRDS(old$calibration_evidence,evidence_path)
protocol <- list(schema = "tsahec_validation_budget_amendment_v2", before_execution = TRUE,
  original_budget = old$budget, amended_budget = list(R = 4000L, B = 1000L, B_boot = 1000L),
  MC = list(c0 = .05, c1 = .80, confidence = .95), original_plan_path = old_file,
  original_plan_md5 = unname(tools::md5sum(old_file)), original_plan_signature = old$validation_plan_signature,
  original_output_dir = old$output_dir, original_master_seed = old$master_seed,
  calibration_id = old$calibration_id, selected_candidate_id = old$calibration_evidence$selected_candidate_id,
  frozen_design_id = old$frozen_design_id, evidence_signature = old$evidence_signature,
  bundle_signature = old$frozen_bundle$bundle_signature,
  manuscript_commit = old$frozen_bundle$manuscript_commit, new_seed = 2026111786L,
  new_review_dir = review, adapter_path = path, adapter_md5 = unname(tools::md5sum(path)),
  calibration_evidence_path=evidence_path, calibration_evidence_md5=unname(tools::md5sum(evidence_path)),
  frozen_bundle_path=bundle_path, frozen_bundle_md5=unname(tools::md5sum(bundle_path)),
  original_plan_status="verified_unused",searched_roots=root)
protocol_file <- file.path(review, "budget_amendment.rds")
write_protocol <- function(value) {
  value$amendment_signature <- NULL
  value$amendment_signature <- real$.simulation_signature(value)
  saveRDS(value, protocol_file)
}
reject <- function(value) {
  write_protocol(value)
  stopifnot(inherits(tryCatch(loader(protocol_file), error = identity), "error"))
}
write_protocol(protocol)
engine <- loader(protocol_file)
stopifnot(is.environment(engine), environmentIsLocked(engine),
  identical(engine$check_validation_readiness, dummy$check_validation_readiness))
public <- c("make_independent_validation_plan", "run_independent_validation",
  "read_independent_validation", "prepare_aim1_plan", "validate_aim1_plan", "run_aim1_replicate")
stopifnot(all(vapply(public, function(name) is.function(engine[[name]]), logical(1))))
clones <- c(".run_validation_dispatch", "run_independent_validation", "read_independent_validation",
  ".aim1_read_validated_handoff", "prepare_aim1_plan", "validate_aim1_plan", "run_aim1_replicate")
for (name in clones) {
  stopifnot(identical(body(engine[[name]]), body(real[[name]])),
            identical(formals(engine[[name]]), formals(real[[name]])),
            identical(environment(real[[name]]), real))
}
for (name in c("run_trial_batch", "simulate_production_trial", "make_stage2_reservoir")) {
  stopifnot(identical(get(name, envir = engine, inherits = TRUE), real[[name]]))
}
stopifnot(identical(engine$.production_budget(protocol$amended_budget, TRUE, "validation"),
                    protocol$amended_budget))
stopifnot(identical(real$.production_budget(old$budget, TRUE, "validation"), old$budget))
stopifnot(inherits(tryCatch(real$.production_budget(protocol$amended_budget, TRUE, "validation"),
                          error = identity), "error"))
stopifnot(identical(environment(real$.production_budget), real))
for (name in c(".run_validation_dispatch", "run_independent_validation",
    "read_independent_validation", ".aim1_read_validated_handoff", "prepare_aim1_plan",
    "validate_aim1_plan", "run_aim1_replicate")) {
  stopifnot(identical(body(engine[[name]]), body(real[[name]])),
            identical(formals(engine[[name]]), formals(real[[name]])),
            identical(environment(real[[name]]), real),
            identical(environment(engine[[name]]), engine))
}
stopifnot(identical(body(engine$.budget_original_make), body(dummy$make_independent_validation_plan)),
          identical(body(engine$.budget_original_validate), body(dummy$.validate_independent_validation_plan)))
cat("PASS: explicit engine APIs, locked private scope, R4000 budget, original namespace R5000 preserved.\n")
cat("PASS: reused function bodies/formals match and scientific kernel closures remain original.\n")

value <- engine$make_independent_validation_plan(old$calibration_evidence, old$frozen_bundle,
  4000L, protocol$new_seed, "unit", file.path(review, "workflow"))
stopifnot(identical(value$budget$R, 4000L))
stopifnot(inherits(tryCatch(engine$make_independent_validation_plan(old$calibration_evidence,
  old$frozen_bundle, 5000L, protocol$new_seed, "unit", file.path(review, "workflow")),
  error = identity), "error"))
bad_plan <- value
bad_plan$source_fingerprints <- bad_plan$source_fingerprints[0L, ]
stopifnot(inherits(tryCatch(engine$.validate_independent_validation_plan(bad_plan),
                          error = identity), "error"))
bad_plan <- value; bad_plan$budget$R <- 4001L
stopifnot(inherits(tryCatch(engine$.validate_independent_validation_plan(bad_plan),
                          error = identity), "error"))
cat("PASS: typed constructor contract, wrong R and missing amendment-source rejection.\n")

bad <- protocol; bad$MC$c1 <- .79; reject(bad)
bad <- protocol; bad$amended_budget$R <- 3999L; reject(bad)
bad <- protocol; bad$before_execution <- FALSE; reject(bad)
bad <- protocol; bad$bundle_signature <- "changed"; reject(bad)
bad <- protocol; bad$selected_candidate_id <- "manual-winner"; reject(bad)
bad <- protocol; bad$adapter_md5 <- "changed"; reject(bad)
bad <- protocol; bad$new_seed <- old$master_seed; reject(bad)
cat("PASS: seven protocol mutation cases rejected.\n")
bad <- protocol; bad$amended_budget$R <- 3000L; reject(bad)
bad <- protocol; bad$amended_budget$B <- 2000L; reject(bad)
bad <- protocol; bad$MC$c0 <- .10; reject(bad)
bad <- protocol; bad$MC$confidence <- .90; reject(bad)
write_protocol(protocol)
dir.create(old$output_dir)
stopifnot(inherits(tryCatch(loader(protocol_file), error = identity), "error"))
unlink(old$output_dir, recursive = TRUE)
original_bytes <- readBin(protocol$original_plan_path, "raw", n = file.info(protocol$original_plan_path)$size)
changed <- old; changed$budget$R <- 4000L
saveRDS(changed, protocol$original_plan_path)
stopifnot(inherits(tryCatch(loader(protocol_file), error = identity), "error"))
writeBin(original_bytes, protocol$original_plan_path)
cat("PASS: amended R/B/MC, already-started original workflow, and original plan hash drift rejected.\n")
cat("Pure unit fixtures only. Component streams, reservoirs, trials, bootstrap and Slurm executions: 0.\n")

# No original validation plan is required when genuine calibration artifacts exist.
protocol_without_plan <- protocol
protocol_without_plan$original_plan_status <- "not_found"
for (field in c("original_plan_path","original_plan_md5","original_plan_signature",
                "original_output_dir","original_master_seed")) protocol_without_plan[field] <- list(NULL)
write_protocol(protocol_without_plan)
engine_direct <- loader(protocol_file)
value_direct <- engine_direct$make_independent_validation_plan(old$calibration_evidence,
  old$frozen_bundle,4000L,protocol$new_seed,"unit",file.path(review,"workflow"))
stopifnot(identical(value_direct$budget,protocol$amended_budget))
bad <- protocol_without_plan;bad$original_plan_path<-old_file;reject(bad)
bad <- protocol_without_plan;bad$calibration_evidence_md5<-"changed";reject(bad)
bad <- protocol_without_plan;bad$frozen_bundle_md5<-"changed";reject(bad)
cat("PASS: direct-calibration origin accepted and inconsistent optional-origin/input-hash cases rejected.\n")
cat("Synthetic unit objects only; component streams, reservoirs, trials, bootstrap and Slurm executions: 0.\n")

# The unmodified public loader has no test-namespace option and must reject
# these synthetic artifacts through the actual installed evidence authority.
write_protocol(protocol_without_plan)
before <- if (exists(".Random.seed", .GlobalEnv, inherits = FALSE)) .Random.seed else NULL
error <- tryCatch({ module$load_validation_budget_engine(protocol_file); NULL }, error = identity)
stopifnot(inherits(error, "error"))
after <- if (exists(".Random.seed", .GlobalEnv, inherits = FALSE)) .Random.seed else NULL
stopifnot(identical(before, after))
cat("PASS: actual public loader rejects synthetic calibration evidence without changing caller RNG.\n")
