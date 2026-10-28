# Finite new tests, same-sample complete-trial replay, and historical regression.
# No fresh population replicates or operating-characteristic estimates.
source("R/load_simulation.R")
require_prototype_dependencies()
args <- commandArgs(trailingOnly = TRUE)
packet <- if (length(args)) args[[1L]] else "results/complete_trial_debug/seed_20261026"
replicate_path <- file.path(packet, "replicate.rds")
if (!file.exists(replicate_path)) stop("Run the single complete-trial example first.")
read_manifest <- function(path) {
  manifest <- utils::read.csv(file.path(path, "artifact_manifest.csv"), stringsAsFactors = FALSE)
  files <- file.path(path, manifest$file)
  if (any(!file.exists(files)) ||
      !identical(unname(tools::md5sum(files)), manifest$md5)) {
    stop("Audit manifest mismatch: ", path)
  }
  manifest
}
packet_manifest <- read_manifest(packet)
historical <- "results/fixed_input_prototype/seed_20261026"
historical_manifest <- read_manifest(historical)
roots <- c(historical, "results/prototype_verification", "results/design_batch2", packet)
protected <- sort(unique(unlist(lapply(roots, function(root) {
  list.files(root, recursive = TRUE, full.names = TRUE, all.files = TRUE)
}))))
protected <- protected[!dir.exists(protected)]
before_hash <- tools::md5sum(protected)
path <- file.path("results", "complete_trial_verification",
  format(Sys.time(), "%Y%m%dT%H%M%SZ", tz = "UTC"))
if (file.exists(path) || dir.exists(path)) stop("Verification directory already exists: ", path)
dir.create(path, recursive = TRUE)
started <- proc.time()[["elapsed"]]
test_error <- NULL
output <- capture.output(tryCatch({
  source("tests/run_simulation_tests.R", local = new.env(parent = globalenv()))
}, error = function(e) {
  test_error <<- e
  cat("Verification stopped:", conditionMessage(e), "\n")
}))
writeLines(output, file.path(path, "test_output.txt"))
if (!is.null(test_error)) {
  jsonlite::write_json(list(status = "failed", error = conditionMessage(test_error),
    statistical_decision_assigned = FALSE), file.path(path, "verification.json"),
    pretty = TRUE, auto_unbox = TRUE)
  stop(test_error)
}
required_fields <- function(object, fields, label) {
  if (!is.list(object) || !all(fields %in% names(object))) {
    stop("Missing comparison fields in ", label)
  }
}
analysis_fields <- c("estimate", "se", "ci_lower", "ci_upper", "p_one_sided", "z", "phi2",
  "ci_available", "analysis_status", "analysis_branch", "ess_final", "ess_final_status",
  "omega_ec", "omega_cc", "means", "weights", "balance", "bootstrap", "bootstrap_indices",
  "locked_ids")
plan_fields <- c("planning_ess", "ec_credit", "n_cc_plan", "status", "reason",
                 "draws", "draw_ids", "reference_size", "score_radius")
science <- function(result) {
  required_fields(result, c("streams", "data", "plan", "implementation", "outcomes", "analysis"),
                  "trial result")
  if (!is.null(result$plan)) required_fields(result$plan, plan_fields, "plan")
  if (!is.null(result$analysis)) required_fields(result$analysis, analysis_fields, "analysis")
  list(streams = result$streams, data = result$data,
    plan = if (is.null(result$plan)) NULL else result$plan[plan_fields],
    randomized_baselines = result$implementation$trial,
    locked_ec = result$implementation$locked_ec,
    eligibility = result$implementation$ec_eligible,
    operation = result$implementation$operation[c("n_e", "n_cc", "ess", "ec_credit",
                                                 "n_cc_req", "n_cc_final")],
    allocation = result$implementation$allocation, outcomes = result$outcomes,
    analysis = if (is.null(result$analysis)) NULL else result$analysis[analysis_fields])
}
main <- readRDS(replicate_path)
if (!identical(main$run_status, "completed") || isTRUE(main$test_mode) ||
    !identical(main$record$stage1_generation, "conditional_Bernoulli_given_generated_baselines")) {
  stop("The main packet must be the actual unfiltered random trial, not a branch fixture.")
}
replayed <- replay_complete_trial(main,
  failure_dir = file.path(tempdir(), "complete_trial_replay_failures"))
complete_checks <- c(
  scientific_objects = identical(science(main), science(replayed)),
  stage1_gate = identical(main$gate, replayed$gate),
  realized_mapping_query = identical(main$target, replayed$target),
  complete_trial_record = identical(main$record, replayed$record),
  new_enrollment = main$record$n_new == main$record$n_s + main$record$n_e + main$record$n_cc,
  actual_x = main$record$x == sum(main$data$stage1$Y),
  positive_contributions = main$record$phi_pos ==
    main$record$stage1_positive + main$record$stage2_positive)

# Load the unchanged historical entry only for its original regression fixture.
source("R/load_fixed_input_prototype.R")
old <- readRDS(file.path(historical, "replicate.rds"))
old_replayed <- run_fixed_input_replicate(old$config,
  failure_dir = file.path(tempdir(), "historical_complete_trial_regression"))
legacy_checks <- c(scientific_objects = identical(science(old), science(old_replayed)),
                   original_config = identical(old$config, old_replayed$config),
                   original_stream_factory = identical(make_prototype_streams(old$config$seed),
                                                         old$streams))
history_unchanged <- identical(before_hash, tools::md5sum(protected))
regression <- list(status = if (all(complete_checks) && all(legacy_checks) && history_unchanged) {
    "passed"
  } else "failed",
  comparison = "exact identical() science comparisons; timings/audit metadata excluded",
  complete_trial = as.list(complete_checks), historical_n49_x30_M52 = as.list(legacy_checks),
  complete_trial_replay = replayed$replay,
  same_sample_kernel_executions = list(complete_trial = 1L, historical_fixed_input = 1L),
  new_independent_trials_from_replay = 0L,
  main_and_historical_packets_unchanged = history_unchanged,
  single_original_trial_not_independent_replicates = TRUE)
jsonlite::write_json(regression, file.path(path, "regression.json"), pretty = TRUE,
                     auto_unbox = TRUE, digits = 16)
utils::write.csv(data.frame(file = names(before_hash), md5_before = unname(before_hash),
  md5_after = unname(tools::md5sum(protected))),
  file.path(path, "protected_history_checksums.csv"), row.names = FALSE)
if (regression$status != "passed") stop("Complete/historical same-sample replay failed.")
patterns <- c(data = "Simulation-data tests passed: ([0-9]+)",
              trial = "Complete-trial tests passed: ([0-9]+)",
              audit = "Complete-trial audit tests passed: ([0-9]+)")
counts <- vapply(patterns, function(pattern) {
  hits <- grep(pattern, output, value = TRUE)
  if (length(hits) != 1L) return(NA_integer_)
  as.integer(sub(pattern, "\\1", regmatches(hits, regexpr(pattern, hits))))
}, integer(1))
sources <- c(list.files("R", pattern = "\\.R$", full.names = TRUE),
             list.files("tests", pattern = "\\.R$", full.names = TRUE),
             "scripts/verify_complete_trial.R", "examples/single_complete_trial.R")
utils::write.csv(data.frame(file = sources, md5 = unname(tools::md5sum(sources))),
                 file.path(path, "tested_source_checksums.csv"), row.names = FALSE)
jsonlite::write_json(main$record, file.path(path, "debug_trial_record.json"), pretty = TRUE,
                     auto_unbox = TRUE, na = "null", null = "null", digits = 16)
report <- list(status = "passed", purpose = "Finite single-trial implementation verification",
  checks_by_suite = as.list(counts), total_counted_checks = if (anyNA(counts)) NULL else sum(counts),
  check_result_lines = grep("passed", output, value = TRUE), test_suites = 3L,
  complete_and_historical_regression = regression$status,
  actual_debug_trial_path = main$record$path, actual_x = main$record$x, actual_M = main$record$M,
  manuscript_commit = main$design_spec$manuscript_commit,
  calibration_run = FALSE, validation_run = FALSE, full_candidate_search_run = FALSE,
  time = format(Sys.time(), tz = "America/Chicago", usetz = TRUE),
  elapsed_sec = proc.time()[["elapsed"]] - started, R = R.version.string)
jsonlite::write_json(report, file.path(path, "verification.json"), pretty = TRUE,
                     auto_unbox = TRUE, na = "null", null = "null", digits = 16)
writeLines(capture.output(sessionInfo()), file.path(path, "session_info.txt"))
cat(paste(output, collapse = "\n"), "\n")
cat("Same-sample complete/historical replay:", regression$status, "\n")
cat("Verification directory:", normalizePath(path), "\n")
