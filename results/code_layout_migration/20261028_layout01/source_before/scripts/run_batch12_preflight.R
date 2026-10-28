# Usage: /opt/homebrew/bin/Rscript scripts/run_batch12_preflight.R NEW_ROOT [resume]
# Pure deterministic preflight. This script has no launch option.
source("R/load_calibration_preflight12.R")
args <- commandArgs(trailingOnly = TRUE)
if (!length(args) || length(args) > 2L || (length(args) == 2L && args[2L] != "resume")) stop("Use NEW_ROOT [resume].")
resume <- length(args) == 2L
root <- .complete_audit_directory(args[1L], must_be_new = !resume)
spec <- preflight12_specification()
source_files <- sort(unique(c(list.files("R", pattern = "\\.R$", full.names = TRUE),
  "scripts/run_batch12_preflight.R", "tests/test_preflight12.R",
  "tests/test_preflight12_candidates.R", "tests/test_preflight12_resources.R")))
fingerprints <- trial_batch_source_fingerprints(source_files)
manuscript <- jsonlite::read_json("results/batch12_verification/manuscript_check.json", simplifyVector = TRUE)
host <- jsonlite::read_json("results/batch12_verification/host_snapshot.json", simplifyVector = TRUE)
if (manuscript$local_commit != spec$search_config$manuscript_commit ||
    manuscript$remote_commit != spec$search_config$manuscript_commit || !isTRUE(manuscript$clean)) stop("Unverified/current manuscript mismatch.")
prior_paths <- preflight12_prior_paths()
prior_fingerprints <- trial_batch_source_fingerprints(prior_paths)
request <- list(specification = spec, source_fingerprints = fingerprints,
  manuscript = manuscript, host = host, prior_rng_sources = prior_fingerprints)
if (!resume) {
  if (!dir.create(root, recursive = TRUE)) stop("Cannot create new preflight directory.")
  .batch4_rds(request, file.path(root, "request.rds"))
  .preflight12_json(request, file.path(root, "request.json"))
} else if (!identical(readRDS(file.path(root, "request.rds")), request)) {
  stop("Configuration/source/host snapshot/prior registry changed; resume refused.")
}
if (resume && file.exists(file.path(root, "manifest.rds"))) {
  manifest <- readRDS(file.path(root, "manifest.rds"))
  validate_preflight12_manifest(manifest, spec, fingerprints)
  required <- readRDS(file.path(root, "completed_payload_md5.rds"))
  observed <- unname(tools::md5sum(file.path(root, names(required))))
  if (!identical(observed, unname(required))) stop("Saved preflight payload changed; resume refused.")
  receipt <- list(status = "completed_preflight_reused_without_recomputation", manifest_signature = manifest$integrity_signature,
    candidates_recomputed = 0L, streams_rereserved = 0L, patients = 0L, bootstrap_draws = 0L,
    formal_calibration_executions = 0L, formal_validation_executions = 0L)
  .preflight12_json(receipt, file.path(root, "resume_verification.json"))
  cat("Completed preflight verified; no computation or scientific execution repeated.\n")
  quit(status = 0L)
}
started <- proc.time()[["elapsed"]]
result <- tryCatch(with_preflight12_no_data({
  frozen <- file.path(root, "candidate_preparation_checkpoint.rds")
  if (resume && file.exists(frozen)) {
    candidate_result <- readRDS(frozen)
    validate_calibration_preparation(candidate_result$preparation)
    if (!identical(candidate_result$preparation$config, spec$search_config)) stop("Changed preparation checkpoint.")
  } else {
    candidate_result <- prepare_preflight12_candidates(spec$search_config, progress = function(event) {
      if (event$event != "posterior_computed" || event$computed %% 1000L == 0L) {
        cat(jsonlite::toJSON(event, auto_unbox = TRUE), "\n"); flush.console()
      }
    })
    .batch4_rds(candidate_result, frozen)
  }
  p <- candidate_result$preparation
  .production_calibration_profile(p, spec$budget, "formal_calibration")
  .batch4_rds(p, file.path(root, "preparation.rds"))
  .preflight12_json(candidate_result$memoization_audit, file.path(root, "memoization_audit.json"))
  .batch4_csv(p$aliases, file.path(root, "candidate_aliases.csv"))
  .batch4_csv(p$candidate_table, file.path(root, "candidate_reference_screen.csv"))
  .batch4_csv(p$reference_q, file.path(root, "reference_q.csv"))
  maps <- do.call(rbind, lapply(seq_len(nrow(p$aliases)), function(i) {
    row <- p$aliases[i, ]; map <- p$pair_mappings[[row$pair_id]]$mapping
    cbind(row[rep(1L, nrow(map)), , drop = FALSE], map)
  }))
  traces <- do.call(rbind, lapply(seq_len(nrow(p$aliases)), function(i) {
    row <- p$aliases[i, ]; do.call(rbind, lapply(p$pair_mappings[[row$pair_id]]$path_results,
      function(path) cbind(row[rep(1L, nrow(path$grid)), , drop = FALSE], x = path$config$x, path$grid)))
  }))
  .batch4_csv(maps, file.path(root, "all_60_complete_mappings.csv"))
  .batch4_csv(traces, file.path(root, "all_60_minimum_M_traces.csv"))
  selected <- p$candidate_table[match(p$shortlist_ids, p$candidate_table$candidate_id), , drop = FALSE]
  .batch4_csv(selected, file.path(root, "reference_shortlist.csv"))
  .batch4_rds(p$candidates[p$shortlist_ids], file.path(root, "shortlisted_planning_maps.rds"))
  prior <- .production_prior_states(prior_paths)
  rng <- make_production_component_streams(spec$master_seed, spec$budget$R, "calibration", prior)
  .batch4_csv(rng$schedule, file.path(root, "rng_schedule.csv"))
  .batch4_rds(rng, file.path(root, "reserved_rng_states.rds"))
  .batch4_csv(prior_fingerprints, file.path(root, "prior_rng_sources.csv"))
  tasks <- preflight12_requested_tasks(p, spec)
  .batch4_csv(tasks, file.path(root, "requested_tasks_not_executed.csv"))
  scenarios <- list(H0 = prepare_simulation_scenario("H0"), H1 = prepare_simulation_scenario("H1"))
  .production_primary_downstream_profile(spec$downstream, scenarios)
  .batch4_rds(scenarios, file.path(root, "reference_scenario_specifications.rds"))
  .preflight12_json(scenarios, file.path(root, "reference_scenario_specifications.json"))
  resource <- preflight12_resource_plan(p, spec$budget, host, spec$search_config$manuscript_commit)
  .preflight12_json(resource, file.path(root, "resource_plan.json"))
  .batch4_rds(resource, file.path(root, "resource_plan.rds"))
  bounds <- data.frame(r = 0:2000, R = 2000L,
    L = vapply(0:2000, function(r) cp_program_bounds(r, 0, 2000L)$L, numeric(1)),
    U = vapply(0:2000, function(r) cp_program_bounds(r, 0, 2000L)$U, numeric(1)))
  .batch4_csv(bounds, file.path(root, "MC_bounds_all_counts.csv"))
  mc <- c(spec$mc, list(max_null_positive_plus_unknown = max(bounds$r[bounds$U <= .05]),
    min_alternative_positive = min(bounds$r[bounds$L >= .80]),
    boundary_rows = bounds[bounds$r %in% c(80L, 81L, 1635L, 1636L), ],
    endpoint_margins_are_MC_conservatism_not_new_scientific_thresholds = TRUE))
  .preflight12_json(mc, file.path(root, "MC_conditions.json"))
  register <- list(schema = "tsah_ec_frozen_downstream_preflight12_v1", design = spec$downstream,
    budget = spec$budget, main_method = spec$methods,
    rule_source_fingerprints = trial_batch_source_fingerprints(.validation_engine_source_paths()),
    numerical_controls = "Bound to unchanged prototype config/SourcePS/review/ESS/mixing/bootstrap implementation by file fingerprints; no numeric override",
    review = "Existing explicit outcome-blind synthetic-DGP harmonization review; no new clinical exclusion threshold",
    preserved = c("Stage1 gate and all continuation paths", "baseline-only EC prediction",
      "simultaneous checkpoint and pause", "operational screening review ESS lock",
      "fixed M initial CC commitment and capped top-up", "locked IDs versus eligibility",
      "final review/PS weights ESS mixing Stage2-only ATE", "bootstrap duplicates and per-resample PS refit",
      "MLE/Firth retry whole-analysis CC-only fallback", "program/data errors stop and save现场"),
    map_integrity_is_calibration_qualification = FALSE,
    historical_reference_snapshot = design_reference_parameters(),
    historical_snapshot_parameter_equivalence_verified_by = ".production_calibration_profile checks all formal fields; old manuscript label preserved",
    validation_requires_same_B_Bboot_and_engine = TRUE)
  .batch4_rds(register, file.path(root, "downstream_rule_register.rds"))
  .preflight12_json(register, file.path(root, "downstream_rule_register.json"))
  manifest <- list(schema = "tsah_ec_preflight12_manifest_v1", specification = spec,
    source_fingerprints = fingerprints, manuscript = manuscript,
    preparation_signature = p$preparation_signature, threshold_pairs = p$threshold_pair_count,
    unique_mappings = p$unique_mapping_count, reference_shortlist_ids = p$shortlist_ids,
    selected_candidate_id = NULL, calibration_status = "not_started", validation_status = "not_started",
    qualification = "Complete deterministic planning/reference shortlist only; no hybrid evidence or admissible winner",
    readiness = "not_ready", readiness_issues = resource$readiness_issues, launch_authorized = FALSE,
    rng = list(reservation_id = "batch12_formal_calibration_20261027_reserved_not_consumed",
      master_seed = spec$master_seed, scheme = rng$scheme, component_states = nrow(rng$schedule),
      prior_registered_unique_states = length(prior), prior_rng_sources = prior_fingerprints,
      shared_across_candidates_by_scenario_and_replicate = TRUE,
      different_M_cohorts_or_bootstrap_indices_are_not_claimed_identical = TRUE,
      status = "reserved_not_consumed", future_run_must_use_own_reservation_not_count_as_foreign_reuse = TRUE,
      future_launch_requires_full_registry_refresh_and_same_reservation_ownership = TRUE),
    requested_tasks = nrow(tasks), resource_profile = resource$profile,
    runtime_seconds = proc.time()[["elapsed"]] - started)
  manifest$integrity_signature <- .simulation_signature(manifest)
  validate_preflight12_manifest(manifest, spec, fingerprints)
  list(manifest = manifest)
}), error = function(error) {
  .batch4_rds(list(message = conditionMessage(error), request = request,
    elapsed_seconds = proc.time()[["elapsed"]] - started, status = "incomplete_preflight_no_launch"),
    tempfile("preflight_failure_", tmpdir = root, fileext = ".rds"))
  stop(error)
})
validate_preflight12_manifest(result$value$manifest, spec, fingerprints)
.batch4_rds(result$value$manifest, file.path(root, "manifest.rds"))
.preflight12_json(result$value$manifest, file.path(root, "manifest.json"))
validate_preflight12_manifest(readRDS(file.path(root, "manifest.rds")), spec, fingerprints)
.preflight12_json(result$guard, file.path(root, "no_data_guard.json"))
writeLines(capture.output(sessionInfo()), file.path(root, "session_info.txt"))
paths <- sort(list.files(root, full.names = TRUE))
paths <- paths[!basename(paths) %in% c("completed_payload_md5.rds", "resume_verification.json")]
checksums <- unname(tools::md5sum(paths)); names(checksums) <- basename(paths)
.batch4_rds(checksums, file.path(root, "completed_payload_md5.rds"))
cat("Preflight complete: reference shortlist only; readiness not_ready; patients/bootstrap/calibration/validation=0.\n")
