# Derive missing preparation metadata from the verified saved plan.
# Never rewrite/reseal the plan or invoke any scientific execution/constructor.
check_finalization_identity <- function(plan, review) {
  if (!identical(plan$validation_plan_signature, "53ddab642476c4c1b106d600f9422058") ||
      !identical(plan$budget, list(R = 4000L, B = 1000L, B_boot = 1000L)) ||
      !identical(plan$master_seed, 2026111787L) ||
      !identical(plan$validation_id, basename(review)) ||
      !identical(plan$output_dir, file.path(review, "workflow")) ||
      nrow(plan$batch$tasks) != 8000L || nrow(plan$rng_schedule) != 88000L ||
      !identical(plan$calibration_evidence$selected_candidate_id,
        "candidate-2d3d32b16232d272")) {
    stop("This is not the independently inspected kOzeDK validation plan.")
  }
  invisible(TRUE)
}

install_missing_metadata <- function(staging, review, names) {
  from <- file.path(staging, names)
  to <- file.path(review, names)
  stopifnot(all(file.exists(from)), !any(dir.exists(from)))
  present <- file.exists(to)
  # Check ALL existing targets before committing any missing file.
  if (any(dir.exists(to)) || any(present &
      unname(tools::md5sum(from)) != unname(tools::md5sum(to)))) {
    stop("An existing preparation output differs; preserve it for inspection.")
  }
  for (i in which(!present)) {
    if (!file.rename(from[[i]], to[[i]])) stop("Cannot commit missing metadata: ", names[[i]])
  }
  invisible(names)
}

finalize_saved_validation <- function(review, audit) {
  cap <- mem.maxVSize()
  if (is.finite(cap) && cap < 32768) stop("R vector heap limit is below 32G.")
  review <- normalizePath(review, mustWork = TRUE)
  audit <- normalizePath(audit, mustWork = TRUE)
  stopifnot(identical(dirname(audit), review))
  if (any(file.exists(file.path(review, c("workflow", "launcher", "SHA256SUMS"))))) {
    stop("A workflow, launcher or completed manifest exists; preserve the current task.")
  }
  if (!requireNamespace("tsahec", quietly = TRUE)) stop("Use the accepted RCC library.")
  ns <- asNamespace("tsahec")
  stopifnot(identical(ns$.tsahec_package_provenance()$source_commit,
                     "b5ae76e1d867c6e83cc9a2c3cf78a7e43d68ff51"))
  original_names <- c("validation_plan.rds", "prepare.R", "prepare.log",
    "budget_amendment.R", "budget_amendment.rds", "budget_amendment.json",
    "original_plan_search.csv", "rng_registry/registry_sources.csv",
    "rng_registry/registry_provenance.rds", "failed_prepare_reservation/rng_schedule.csv",
    "failed_prepare_reservation/provenance.rds")
  original <- file.path(review, original_names)
  if (!all(file.exists(original))) stop("Missing original preparation inputs.")
  hashes_before <- tools::md5sum(original)
  stopifnot(!anyNA(hashes_before))
  options(tsahec.rng_registry_root = file.path(review, "rng_registry"))
  module <- new.env(parent = baseenv())
  sys.source(file.path(review, "budget_amendment.R"), module)
  engine <- module$load_validation_budget_engine(file.path(review, "budget_amendment.rds"))
  amendment <- readRDS(file.path(review, "budget_amendment.rds"))
  cat("Reading and rechecking the saved plan; no regeneration.\n")
  flush.console()
  plan <- readRDS(file.path(review, "validation_plan.rds"))
  check_finalization_identity(plan, review)
  engine$.validate_independent_validation_plan(plan, verify_sources = TRUE)
  ready <- ns$check_validation_readiness(plan$calibration_evidence$selection,
    plan$frozen_bundle, plan$calibration_evidence)
  target <- ns$query_target_size(plan$frozen_bundle$target_rule, 42L,
    expected_config = plan$frozen_bundle$design_spec$planning_config,
    expected_manuscript_commit = plan$frozen_bundle$manuscript_commit)
  prior_files <- ns$.production_prior_rng_paths()
  prior <- unique(c(ns$.production_prior_states(prior_files), plan$calibration_rng_states))
  schedule <- plan$rng_schedule
  tasks <- plan$batch$tasks
  stopifnot(isTRUE(ready$ready), identical(as.integer(target$M), 155L),
    setequal(prior_files, plan$prior_rng_sources$path),
    !any(schedule$rng_state %in% prior),
    all(table(factor(tasks$scenario_id, c("H0", "H1"))) == 4000L),
    all(table(factor(schedule$scenario_id, c("H0", "H1"))) == 44000L))
  inputs <- c(amendment$frozen_bundle_path, amendment$calibration_evidence_path,
              amendment$original_plan_path)
  input_hashes <- ns$trial_batch_source_fingerprints(inputs)
  stopifnot(identical(unname(tools::md5sum(c(amendment$frozen_bundle_path,
    amendment$calibration_evidence_path))),
    c(amendment$frozen_bundle_md5, amendment$calibration_evidence_md5)))
  failed <- readRDS(file.path(review, "failed_prepare_reservation/provenance.rds"))
  failed_states <- utils::read.csv(file.path(review, "failed_prepare_reservation/rng_schedule.csv"),
                                  stringsAsFactors = FALSE)$rng_state
  stopifnot(length(failed_states) == 88000L, all(failed_states %in% prior))
  staging <- file.path(audit, "staging")
  if (!dir.create(staging)) stop("Use a new finalization audit directory.")
  ns$.batch4_csv(schedule, file.path(staging, "rng_schedule.csv"))
  ns$.batch4_csv(tasks, file.path(staging, "requested_tasks.csv"))
  ns$.batch4_csv(input_hashes, file.path(staging, "calibration_inputs.csv"))
  ns$.production_validation_json(ready, file.path(staging, "readiness.json"))
  status <- list(status = "prepared_not_started", validation_id = plan$validation_id,
    selected_candidate_id = plan$calibration_evidence$selected_candidate_id,
    frozen_design_id = plan$frozen_design_id, M_at_42 = target$M,
    budget = plan$budget, seed = plan$master_seed,
    calibration_seed = plan$calibration_evidence$search_spec$master_seed,
    original_plan_status = amendment$original_plan_status,
    failed_prepare_review = failed$failed_review, failed_prepare_reserved_states = length(failed_states),
    budget_amendment_file = file.path(review, "budget_amendment.rds"),
    budget_amendment_signature = amendment$amendment_signature,
    requested_trials = nrow(tasks), component_states = nrow(schedule),
    prior_sources = length(prior_files), prior_unique_states = length(prior), reused_states = 0L,
    baseline_reservoirs = sum(vapply(plan$shared_reservoirs, length, integer(1))),
    formal_validation_trials_executed = 0L, bootstrap_draws_executed = 0L,
    workflow_dir = plan$output_dir, validation_plan_signature = plan$validation_plan_signature)
  ns$.production_validation_json(status, file.path(staging, "preflight.json"))
  derived <- c("rng_schedule.csv", "requested_tasks.csv", "calibration_inputs.csv",
               "readiness.json", "preflight.json")
  stopifnot(identical(hashes_before, tools::md5sum(original)),
    identical(input_hashes, ns$trial_batch_source_fingerprints(inputs)), !file.exists(plan$output_dir))
  install_missing_metadata(staging, review, derived)
  ns$.batch4_csv(data.frame(path = original, md5 = unname(hashes_before)),
                 file.path(audit, "preserved_inputs.csv"))
  ns$.batch4_rds(list(status = "preparation_metadata_completed", plan_rewritten = FALSE,
    validation_plan_signature = plan$validation_plan_signature,
    plan_md5 = unname(hashes_before[[1L]]), budget = plan$budget, seed = plan$master_seed,
    formal_validation_trials_executed = 0L, bootstrap_draws_executed = 0L),
    file.path(audit, "finalization_result.rds"))
  stopifnot(identical(hashes_before, tools::md5sum(original)))
  cat("PASS: missing preparation metadata completed from the verified saved plan.\n")
  cat("PASS: original plan signature and input hashes unchanged.\n")
  cat("Requested validation tasks: 8000 | executed validation trials: 0 | bootstrap draws: 0.\n")
  cat("Validation plan signature:", plan$validation_plan_signature, "\n")
}

if (sys.nframe() == 0L) {
  args <- commandArgs(TRUE)
  if (length(args) != 2L) stop("Use finalize_prepare.R REVIEW AUDIT_DIRECTORY")
  tryCatch(finalize_saved_validation(args[[1L]], args[[2L]]), error = function(error) {
    saveRDS(list(message = conditionMessage(error), class = class(error),
      formal_validation_trials_executed = 0L, bootstrap_draws_executed = 0L),
      file.path(args[[2L]], "finalization_error.rds"), version = 3L)
    stop(error)
  })
}
