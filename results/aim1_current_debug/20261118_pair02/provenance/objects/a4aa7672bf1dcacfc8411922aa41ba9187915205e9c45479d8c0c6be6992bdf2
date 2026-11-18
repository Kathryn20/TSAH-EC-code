# Read-only bridge from formal independent validation to the fixed-input Aim 1 rule.
# Sections 7.2–7.3 and S2. Reuse the existing production validation authority.

.aim1_validation_checkpoints <- function(workflow, plan, manifest) {
  ids <- plan$batch$tasks$task_id
  records <- manifest$records
  files <- file.path(workflow, "trials", "trials", paste0(ids, ".rds"))
  hashes <- unname(tools::md5sum(files))
  if (!identical(manifest$schema, "tsah_ec_pilot_checkpoint_v1") ||
      !identical(manifest$status, "completed") ||
      !identical(manifest$batch_signature, plan$batch$batch_signature) ||
      !identical(records$task_id, ids) || !all(records$status %in% "completed") ||
      anyNA(hashes) || !identical(manifest$checkpoint_hashes, setNames(hashes, ids))) {
    stop("Aim 1 requires completed, unchanged formal Validation checkpoints.", call. = FALSE)
  }
  context_signature <- .simulation_signature(plan$batch$production_context)
  for (i in seq_along(ids)) {
    saved <- readRDS(files[[i]])
    .batch4_validate_checkpoint(saved, plan$batch, ids[[i]])
    execution <- saved$production_execution
    kernel <- saved$kernel_record
    fields <- intersect(names(records), names(saved$record))
    kernel_fields <- setdiff(intersect(names(kernel), fields), c("calibration_status", "not_calibrated", "test_only"))
    if (!identical(execution$schema, "tsah_production_trial_execution_v1") ||
        !identical(execution$integrity_signature,
          .simulation_signature(execution[setdiff(names(execution), "integrity_signature")])) ||
        !identical(execution$task_id, ids[[i]]) ||
        !identical(execution$purpose, "validation") ||
        !identical(execution$mode, "formal_validation") ||
        !identical(execution$test_only, FALSE) ||
        !identical(execution$source_fingerprints, plan$source_fingerprints) ||
        !identical(execution$context_signature, context_signature) ||
        !identical(execution$kernel_record_signature, .simulation_signature(kernel)) ||
        !identical(saved$record$kernel_record_signature, execution$kernel_record_signature) ||
        !identical(saved$record$execution_context_signature, context_signature) ||
        !identical(saved$record$execution_origin, "production_runtime_fresh_trial") ||
        !identical(saved$record$test_mode, FALSE) ||
        !identical(kernel$stage1_generation, "conditional_Bernoulli_given_generated_baselines") ||
        !all(c("phi_pos", "phi2", "x", "M", "n_new") %in% kernel_fields) ||
        !identical(saved$record[kernel_fields], kernel[kernel_fields]) ||
        !isTRUE(all.equal(as.list(records[i, fields, drop = FALSE]), saved$record[fields],
          tolerance = 0, check.attributes = FALSE))) {
      stop("Formal Validation record disagrees with its production checkpoint: ", ids[[i]],
        call. = FALSE)
    }
  }
  rule <- plan$frozen_bundle$target_rule
  cfg <- rule$config
  x <- records$x
  if (anyNA(x) || any(!is.finite(x) | x != floor(x) | x < 0L | x > cfg$n_S)) {
    stop("Formal Validation response counts differ from the frozen Stage 1 contract.", call. = FALSE)
  }
  early <- x >= cfg$r_U
  continuation <- x > cfg$r_L & !early
  target <- rule$mapping$M[match(x, rule$mapping$x)]
  started <- continuation & target %in% setdiff(rule$mapping$M, 0L)
  if (anyNA(records[c("n_s", "n_e", "n_cc", "n_cc_final", "n_new", "stage2_started", "stage1_positive")]) ||
      any(records$n_s != cfg$n_S | records$n_new != records$n_s + records$n_e + records$n_cc) ||
      any(continuation != !is.na(records$M)) || anyNA(target[continuation]) ||
      any(records$M[continuation] != target[continuation]) || any(records$stage2_started != started) ||
      any(records$stage1_positive != early) || any(records$n_cc != records$n_cc_final) ||
      any(records$n_e[!started] != 0L | records$n_cc[!started] != 0L) ||
      any(records$n_e[started] != target[started] | records$n_cc[started] < 0L |
        records$n_cc[started] > target[started])) {
    stop("Formal Validation records disagree with the frozen gate, M(x) or recruitment totals.", call. = FALSE)
  }
  invisible(TRUE)
}

# Input: public Validation output directory or its formal workflow subdirectory.
# Output: compact provenance and reserved states. Reads only saved artifacts.
.aim1_read_validated_handoff <- function(validation_dir) {
  if (!is.character(validation_dir) || length(validation_dir) != 1L ||
      is.na(validation_dir) || !dir.exists(path.expand(validation_dir))) {
    stop("Supply the original completed formal Aim 2 Validation directory.", call. = FALSE)
  }
  workflow <- normalizePath(path.expand(validation_dir), mustWork = TRUE)
  if (dir.exists(file.path(workflow, "workflow"))) workflow <- file.path(workflow, "workflow")
  files <- file.path(workflow, c("validation_plan.rds", "frozen_design.rds",
    "calibration_evidence.rds", "classification.json", "validation_status.json",
    "trials/batch_spec.rds", "trials/checkpoint.rds"))
  if (!all(file.exists(files))) {
    stop("The formal Validation plan, calibration evidence, frozen rule or completion artifacts are missing.",
      call. = FALSE)
  }
  fingerprints <- .aim1_fingerprints(files)
  plan <- readRDS(files[[1L]])
  bundle <- plan$frozen_bundle
  ref <- design_reference_parameters()
  if (!identical(bundle$manuscript_commit, ref$manuscript_commit)) {
    stop("Aim 1 requires formal Validation under the current manuscript profile.", call. = FALSE)
  }
  if (!identical(plan$output_dir, workflow) || !exists(".validate_independent_validation_plan", mode = "function")) {
    stop("Use the original Validation directory and load the formal Validation definitions.", call. = FALSE)
  }
  .validate_independent_validation_plan(plan, verify_sources = TRUE)
  if (!identical(readRDS(files[[2L]]), bundle) ||
      !identical(readRDS(files[[3L]]), plan$calibration_evidence) ||
      !identical(readRDS(files[[6L]]), plan$batch)) {
    stop("Saved Validation rule, calibration evidence or batch disagrees with its sealed plan.", call. = FALSE)
  }
  manifest <- readRDS(files[[7L]])
  .aim1_validation_checkpoints(workflow, plan, manifest)
  assessed <- .assess_independent_validation(manifest$records, plan, execution_complete = TRUE)
  if (!identical(assessed$classification, "passing")) {
    stop("Aim 1 requires passing independent Validation; recomputed result: ", assessed$classification,
      call. = FALSE)
  }
  fields <- c("classification", "mode", "test_only", "execution_complete", "validation_id",
    "frozen_design_id", "calibration_id", "evidence_signature", "validation_plan_signature",
    "formal_trial_executions", "requested_trials", "completed_trials")
  recorded <- jsonlite::read_json(files[[4L]], simplifyVector = TRUE)
  status <- jsonlite::read_json(files[[5L]], simplifyVector = TRUE)
  if (!identical(recorded[fields], assessed[fields]) || !identical(status[fields], assessed[fields]) ||
      !identical(recorded$counts, assessed$counts) ||
      !isTRUE(all.equal(recorded$CP_bounds, assessed$CP_bounds, tolerance = 1e-12,
        check.attributes = FALSE)) || !identical(fingerprints, .aim1_fingerprints(files))) {
    stop("Saved Validation classification, bounds or artifact identity changed.", call. = FALSE)
  }
  target <- query_target_size(bundle$target_rule, ref$x_for_aim1,
    expected_config = bundle$design_spec$planning_config,
    expected_manuscript_commit = ref$manuscript_commit)
  if (target$M <= 0L) stop("The validated rule gives M(42)=0; fixed-input Aim 1 cannot proceed.", call. = FALSE)
  receipt <- c(list(workflow_dir = workflow, artifacts = fingerprints,
    manuscript_commit = ref$manuscript_commit, x = ref$x_for_aim1, M = target$M,
    rule_id = bundle$target_rule$rule_id, B = plan$budget$B, B_boot = plan$budget$B_boot),
    assessed[c(fields, "counts", "CP_bounds")])
  list(receipt = receipt, prior_states = unique(c(plan$rng_schedule$rng_state,
    plan$calibration_rng_states)), reserved_seeds = c(plan$master_seed,
    plan$calibration_evidence$search_spec$master_seed))
}
