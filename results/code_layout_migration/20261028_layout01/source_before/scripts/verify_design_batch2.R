# Purpose: finite design checks and one historical same-seed replay.
# Inputs: a new output directory; the original fixed-input audit packet.
# Outputs: test evidence, regression comparisons and source/artifact hashes.
# Does not write the historical packet, generate complete Stage 1 trials,
# select a design, or estimate operating characteristics.
source("R/load_fixed_input_prototype.R")
source("R/design_reference.R")
require_prototype_dependencies()
args <- commandArgs(trailingOnly = TRUE)
path <- if (length(args)) args[[1L]] else file.path("results", "design_batch2",
  format(Sys.time(), "%Y%m%dT%H%M%SZ", tz = "UTC"))
# Resolve existing ancestors (including symlinks) before creating any output.
canonical_output <- function(value) {
  if (!is.character(value) || length(value) != 1L || is.na(value) || !nzchar(value)) {
    stop("Supply one nonempty output path.")
  }
  if (!startsWith(value, "/")) value <- file.path(getwd(), value)
  components <- strsplit(value, "/", fixed = TRUE)[[1L]]
  stack <- character()
  for (part in components) {
    if (!nzchar(part) || part == ".") next
    if (part == "..") stack <- head(stack, -1L) else stack <- c(stack, part)
  }
  value <- paste0("/", paste(stack, collapse = "/"))
  ancestor <- value
  tail <- character()
  while (!file.exists(ancestor) && !dir.exists(ancestor)) {
    tail <- c(basename(ancestor), tail)
    ancestor <- dirname(ancestor)
  }
  ancestor <- normalizePath(ancestor, mustWork = TRUE)
  if (length(tail)) do.call(file.path, as.list(c(ancestor, tail))) else ancestor
}
path <- canonical_output(path)
protected_roots <- vapply(c("results/fixed_input_prototype",
                           "results/prototype_verification",
                           "results/prototype_delivery"), canonical_output, character(1))
if (any(path == protected_roots | startsWith(path, paste0(protected_roots, "/")))) {
  stop("Verification output must be outside the protected historical directories.")
}
if (dir.exists(path) || file.exists(path)) stop("Use a new output directory: ", path)
historical <- "results/fixed_input_prototype/seed_20261026"
snapshot <- file.path(historical, "replicate.rds")
if (!file.exists(snapshot)) {
  stop("Restore the saved snapshot first: Rscript scripts/restore_audit_rds.R")
}
old_manifest <- utils::read.csv(file.path(historical, "artifact_manifest.csv"))
artifact_paths <- file.path(historical, old_manifest$file)
if (any(!file.exists(artifact_paths)) ||
    !identical(unname(tools::md5sum(artifact_paths)), old_manifest$md5)) {
  stop("Historical audit packet does not match its original manifest.")
}
protected <- c(list.files(historical, full.names = TRUE),
               list.files("results/prototype_verification", full.names = TRUE))
protected <- protected[!dir.exists(protected)]
before_hash <- tools::md5sum(protected)
dir.create(path, recursive = TRUE)
started <- proc.time()[["elapsed"]]
messages <- character()
test_error <- NULL
output <- capture.output(tryCatch(withCallingHandlers({
    source("tests/run_design_tests.R", local = new.env(parent = globalenv()))
  }, message = function(m) {
    messages <<- c(messages, conditionMessage(m))
    invokeRestart("muffleMessage")
  }), error = function(e) {
    test_error <<- e
    cat("Verification stopped:", conditionMessage(e), "\n")
  }))
writeLines(output, file.path(path, "test_output.txt"))
writeLines(messages, file.path(path, "expected_messages.txt"))
if (!is.null(test_error)) {
  jsonlite::write_json(list(status = "failed", error = conditionMessage(test_error),
    interpretation = "A verification/software error, not a statistical decision"),
    file.path(path, "verification.json"), pretty = TRUE, auto_unbox = TRUE)
  stop(test_error)
}

# Reuse the original input specification and its original provenance. Never
# relabel the old n_S=49,x=30,M=52 snapshot as the paper's new working design.
old <- readRDS(snapshot)
fresh <- run_fixed_input_replicate(old$config,
  failure_dir = file.path(tempdir(), "tsah_design_batch2_recovery"))
analysis_fields <- c("estimate", "se", "ci_lower", "ci_upper", "p_one_sided",
  "z", "phi2", "ci_available", "analysis_status", "analysis_branch",
  "ess_final", "ess_final_status", "omega_ec", "omega_cc", "means",
  "weights", "balance", "bootstrap", "bootstrap_indices", "locked_ids")
plan_fields <- c("planning_ess", "ec_credit", "n_cc_plan", "status", "reason",
                 "draws", "draw_ids", "reference_size", "score_radius")
operation_fields <- c("n_e", "n_cc", "ess", "ec_credit", "n_cc_req", "n_cc_final")
require_fields <- function(object, fields, label) {
  if (!is.list(object) || !all(fields %in% names(object))) {
    stop("Missing regression fields in ", label, ": ",
         paste(setdiff(fields, names(object)), collapse = ", "))
  }
}
for (label in c("old", "fresh")) {
  value <- get(label)
  require_fields(value, c("config", "streams", "data", "plan", "implementation",
                         "outcomes", "analysis"), label)
  require_fields(value$plan, plan_fields, paste(label, "plan"))
  require_fields(value$analysis, analysis_fields, paste(label, "analysis"))
  require_fields(value$implementation, c("trial", "locked_ec", "ec_eligible",
    "operation", "allocation"), paste(label, "implementation"))
  require_fields(value$implementation$operation, operation_fields,
                 paste(label, "operation"))
}
checks <- list(
  original_input_config_and_provenance = identical(old$config, fresh$config),
  named_random_streams = identical(old$streams, fresh$streams),
  generated_input_baselines_and_truth = identical(old$data, fresh$data),
  all_prediction_draws_and_selected_ids = identical(old$plan[plan_fields],
                                                     fresh$plan[plan_fields]),
  accrued_and_completed_randomized_baselines = identical(old$implementation$trial,
                                                        fresh$implementation$trial),
  locked_ec_membership = identical(old$implementation$locked_ec,
                                  fresh$implementation$locked_ec),
  ec_eligibility = identical(old$implementation$ec_eligible,
                            fresh$implementation$ec_eligible),
  operation_counts_ess_and_recruitment = identical(
    old$implementation$operation[operation_fields],
    fresh$implementation$operation[operation_fields]),
  all_allocation_labels_and_trigger = identical(old$implementation$allocation,
                                                fresh$implementation$allocation),
  generated_trial_and_historical_outcomes = identical(old$outcomes, fresh$outcomes),
  all_final_numeric_inference_weights_and_bootstrap = identical(
    old$analysis[analysis_fields], fresh$analysis[analysis_fields]),
  historical_audit_and_verification_unchanged = identical(before_hash,
                                                       tools::md5sum(protected)))
regression <- list(
  status = if (all(unlist(checks))) "passed" else "failed",
  comparison = "exact identical() comparisons; no numerical tolerance",
  checks = checks, input = list(n_S = old$config$n_S, x = old$config$x,
                               M = old$config$M, seed = old$config$seed,
                               B = old$config$B, B_boot = old$config$B_boot),
  original_manuscript_commit = old$config$manuscript_commit,
  batch2_reviewed_manuscript_commit = design_reference_parameters()$manuscript_commit,
  estimate = fresh$analysis$estimate, se = fresh$analysis$se,
  phi2 = fresh$analysis$phi2,
  n_e = sum(fresh$outcomes$trial$arm == "E"),
  n_cc = sum(fresh$outcomes$trial$arm == "CC"),
  locked_ec_count = nrow(fresh$implementation$locked_ec),
  non_numeric_changes = paste("New design interfaces may add review evidence/status",
    "metadata and audit events; timings are not regression targets."),
  interpretation = "One historical debug replay; not current-design calibration")
jsonlite::write_json(regression, file.path(path, "regression.json"), pretty = TRUE,
                     auto_unbox = TRUE, digits = 16, null = "null", na = "null")
utils::write.csv(data.frame(file = names(before_hash), md5_before = unname(before_hash),
  md5_after = unname(tools::md5sum(protected))),
  file.path(path, "protected_history_checksums.csv"), row.names = FALSE)
if (!all(unlist(checks))) stop("Historical regression failed; see regression.json")
source_files <- c(list.files("R", pattern = "\\.R$", full.names = TRUE),
                  list.files("tests", pattern = "\\.R$", full.names = TRUE),
                  "scripts/verify_design_batch2.R")
utils::write.csv(data.frame(file = source_files,
  md5 = unname(tools::md5sum(source_files))),
  file.path(path, "tested_source_checksums.csv"), row.names = FALSE)
jsonlite::write_json(design_reference_parameters(), file.path(path, "manuscript_reference.json"),
                     pretty = TRUE, auto_unbox = TRUE, digits = 16)
report <- list(status = "passed", purpose = "Finite D1-D6 checks and historical replay",
  test_suites = 9L, check_result_lines = grep("passed.*[0-9]|checks passed", output, value = TRUE),
  same_seed_regression = regression$status,
  manuscript_commit = design_reference_parameters()$manuscript_commit,
  manuscript_edit = FALSE, full_DGP_added = FALSE, calibration_run = FALSE,
  validation_run = FALSE, full_candidate_search_run = FALSE,
  first_batch_config_and_trialrecord = "not implemented; minimal legacy compatibility only",
  time = format(Sys.time(), tz = "America/Chicago", usetz = TRUE),
  elapsed_sec = proc.time()[["elapsed"]] - started, R = R.version.string)
jsonlite::write_json(report, file.path(path, "verification.json"), pretty = TRUE,
                     auto_unbox = TRUE, digits = 16)
writeLines(capture.output(sessionInfo()), file.path(path, "session_info.txt"))
cat(paste(output, collapse = "\n"), "\n")
cat("Exact historical regression:", regression$status, "\n")
cat("New verification directory:", normalizePath(path), "\n")
