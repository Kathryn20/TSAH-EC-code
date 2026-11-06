# Run from outside the checkout with Rscript --vanilla <this script> REPO LIB NEW_OUTPUT.
# Uses saved inputs and executes exactly one debug trial; do not use in R CMD check.
local({
  args <- commandArgs(trailingOnly = TRUE)
  if (length(args) != 3L || any(!startsWith(args, "/"))) {
    stop("Supply absolute repository, local library, and new output directory paths.")
  }
  repo <- normalizePath(args[1L], mustWork = TRUE)
  lib <- normalizePath(args[2L], mustWork = TRUE)
  output <- args[3L]
  cwd <- normalizePath(getwd(), mustWork = TRUE)
  within <- function(path, parent) {
    path == parent | startsWith(path, paste0(parent, "/"))
  }
  check <- function(ok, label) {
    if (!isTRUE(ok)) stop(label, call. = FALSE)
  }
  read_csv <- function(path) utils::read.csv(path, stringsAsFactors = FALSE)
  md5 <- function(paths) unname(tools::md5sum(paths))
  close <- function(actual, expected) {
    isTRUE(all.equal(actual, expected, tolerance = 1e-10, scale = 1))
  }
  rng <- function() list(kind = RNGkind(),
    state = get0(".Random.seed", envir = .GlobalEnv, inherits = FALSE))

  check(!within(cwd, repo), "Smoke test must start outside the repository.")
  check(!file.exists(output), "Smoke test output must be a new directory.")
  .libPaths(c(lib, .Library), include.site = FALSE)
  library_paths <- .libPaths()
  rng_before <- rng()
  global_before <- ls(envir = .GlobalEnv, all.names = TRUE)
  ns <- loadNamespace("tsahec", lib.loc = lib)
  installed <- normalizePath(getNamespaceInfo(ns, "path"), mustWork = TRUE)
  check(identical(installed, file.path(lib, "tsahec")), "Wrong tsahec installation loaded.")
  check(identical(.libPaths(), library_paths), "Package loading changed library paths.")
  check(identical(ls(envir = .GlobalEnv, all.names = TRUE), global_before),
        "Package loading created global objects.")
  check(identical(rng(), rng_before), "Package loading changed RNG state.")

  historical <- file.path(repo, "results/complete_trial_debug/seed_20261026")
  records_file <- file.path(repo, "results/small_trial_delivery/20261028_run01/trial_records.csv")
  table_reference <- file.path(repo, "results/table8_debug/20261103_export01")
  historical_files <- c(list.files(historical, full.names = TRUE), records_file,
    file.path(table_reference, c("table8.csv", "table8_rct_pairs.csv")))
  old_hashes <- md5(historical_files)
  check(!anyNA(old_hashes), "Historical smoke-test inputs are missing.")
  old_versions <- read_csv(file.path(historical, "dependency_versions.csv"))
  actual_versions <- vapply(old_versions$package, function(pkg) {
    ns_path <- normalizePath(getNamespaceInfo(loadNamespace(pkg), "path"), mustWork = TRUE)
    check(within(ns_path, lib), paste("Dependency is outside the local library:", pkg))
    as.character(utils::packageVersion(pkg))
  }, character(1))
  check(identical(unname(actual_versions), old_versions$version),
        "Installed dependencies do not match the historical reference versions.")
  check(identical(as.character(getRversion()), "4.6.1"),
        "Use R 4.6.1 for the historical same-environment comparison.")

  records <- read_csv(records_file)
  check(nrow(records) == 10L && all(records$test_only), "Expected ten test-only records.")
  report <- tsahec::export_table8(records, file.path(output, "table8"))
  check(identical(md5(report$paths), md5(file.path(table_reference, basename(report$paths)))),
        "Installed Table 8 CSVs differ from the saved reference exports.")
  check(identical(report$table$scenario_id, c("H0", "H1")) &&
    close(report$table$mean_reduction_vs_rct, c(19.2, 85.0)) &&
    all(report$table$joint_validation_classification == "not_performed"),
    "Table 8 means or joint classification changed.")

  partial <- records
  i <- which(partial$scenario_id == "H0" & partial$stage2_started)
  check(length(i) == 1L, "Could not identify the H0 enrollment fixture row.")
  partial$status[i] <- "failed"
  partial$path[i] <- NA_character_
  partial$n_new[i] <- 100L
  partial$phi2[i] <- partial$phi_pos[i] <- partial$stage2_positive[i] <- NA_integer_
  partial$ci_available[i] <- NA
  partial_report <- tsahec::export_table8(partial, file.path(output, "table8_incomplete"))
  h0 <- partial_report$table[partial_report$table$scenario_id == "H0", ]
  h0_pair <- partial_report$pairs[partial_report$pairs$task_id == partial$task_id[i], ]
  check(h0$enrollment_evaluable == 4L && is.na(h0$mean_reduction_vs_rct) &&
    is.na(h0_pair$n_new) && is.na(h0_pair$reduction_vs_rct) &&
    h0$joint_validation_classification == "not_performed",
    "Partial enrollment must remain unavailable in the installed report.")
  check(identical(rng(), rng_before), "Reporting unexpectedly changed RNG state.")

  old <- readRDS(file.path(historical, "replicate.rds"))
  inputs <- old[c("target_rule", "design_spec", "scenario_spec", "run_spec")]
  check(inputs$run_spec$seed == 20261026L && inputs$run_spec$B == 50L &&
    inputs$run_spec$B_boot == 100L && identical(inputs$scenario_spec$scenario_id, "H1") &&
    isTRUE(inputs$run_spec$test_only), "Unexpected historical smoke-test inputs.")
  # Generate the component streams from seed; inject neither states nor patients.
  result <- do.call(tsahec::simulate_complete_trial,
    c(inputs, list(failure_dir = file.path(output, "failures"))))
  rng_after_trial <- rng()
  audit <- tryCatch(tsahec::write_complete_trial_audit(result, file.path(output, "trial")),
    error = function(error) {
      saveRDS(result, file.path(output, "trial_result_write_failure.rds"))
      stop(error)
    })
  check(identical(rng_after_trial, rng_before), "Single trial did not restore caller RNG state.")

  read_json <- function(path) jsonlite::read_json(path, simplifyVector = TRUE)
  read_trial_json <- function(name) read_json(file.path(audit$path, name))
  historical_streams <- read_json(file.path(historical, "rng_streams.json"))
  check(length(result$streams) == 11L && identical(result$streams, old$streams) &&
    identical(result$streams, historical_streams) &&
    identical(read_trial_json("rng_streams.json"), historical_streams),
    "One or more named RNG streams differ.")
  check(identical(result$gate, old$gate) && identical(result$target, old$target),
        "Stage 1 gate or target size changed.")
  check(identical(result$data$stage1[c("id", "Y")], old$data$stage1[c("id", "Y")]) &&
    close(result$data$stage1, old$data$stage1), "Stage 1 patients or outcomes changed.")
  check(identical(result$implementation$allocation, old$implementation$allocation) &&
    identical(result$implementation$locked_ec$id, old$implementation$locked_ec$id),
    "Allocation or EC lock changed.")
  check(identical(result$outcomes$trial[c("id", "arm", "Y")],
                  old$outcomes$trial[c("id", "arm", "Y")]) &&
    identical(result$outcomes$historical[c("id", "Y")], old$outcomes$historical[c("id", "Y")]),
    "Stage 2 patients or outcomes changed.")
  check(identical(result$analysis$bootstrap_indices, old$analysis$bootstrap_indices) &&
    close(result$analysis$bootstrap, old$analysis$bootstrap), "Bootstrap draws or indices changed.")

  exact_fields <- c("path", "x", "M", "n_s", "n_e", "n_cc", "n_cc_plan", "n_cc_final",
    "n_new", "n_locked_ec", "phi2", "phi_pos", "analysis_status", "validation_status")
  numeric_fields <- c("ess_plan", "ess_op", "ess_final", "estimate", "se",
    "ci_lower", "ci_upper", "p_one_sided")
  check(identical(result$record[exact_fields], old$record[exact_fields]) &&
    close(result$record[numeric_fields], old$record[numeric_fields]),
    "Trial record differs from the historical result.")

  saved <- readRDS(audit$replicate)
  check(identical(saved$record, result$record) && identical(saved$streams, result$streams) &&
    identical(saved$analysis$bootstrap_indices, result$analysis$bootstrap_indices),
    "Saved replicate RDS did not round-trip.")
  check(close(read_trial_json("record.json")[c(exact_fields, numeric_fields)],
    result$record[c(exact_fields, numeric_fields)]), "Saved record JSON differs.")
  artifacts <- read_csv(audit$manifest)
  artifact_paths <- file.path(audit$path, artifacts$file)
  check(!anyDuplicated(artifacts$file) &&
    setequal(artifacts$file, setdiff(list.files(audit$path), basename(audit$manifest))) &&
    identical(md5(artifact_paths), artifacts$md5) &&
    all(file.info(artifact_paths)$size == artifacts$bytes),
    "Audit artifact names, sizes or hashes do not match the manifest.")
  provenance <- read_trial_json("package_provenance.json")
  source_checksums <- read_csv(file.path(audit$path, "source_checksums.csv"))
  check(identical(provenance$package, "tsahec") &&
    identical(provenance$version, as.character(utils::packageVersion("tsahec"))) &&
    "source_commit" %in% names(provenance) &&
    is.character(provenance$source_manifest_md5) &&
    length(provenance$source_manifest_md5) == 1L &&
    identical(provenance$source_manifest_md5,
      md5(system.file("provenance", "sources.csv", package = "tsahec", mustWork = TRUE))) &&
    nrow(source_checksums) > 0L && all(within(source_checksums$path, installed)) &&
    identical(md5(source_checksums$path), source_checksums$md5),
    "Audit did not record the installed package and its source hashes.")
  check(identical(md5(historical_files), old_hashes), "Historical inputs changed.")

  summary <- list(status = "passed", package = provenance, installed_library = lib,
    outside_repo = cwd, R_version = as.character(getRversion()),
    dependencies = as.list(actual_versions), reference_tolerance = 1e-10,
    table8 = list(records = nrow(records), csv_bytes_match = TRUE,
      h0_mean_reduction = 19.2, h1_mean_reduction = 85, incomplete_h0_evaluable = 4L,
      joint_classification = "not_performed"),
    trial = c(inputs$run_spec[c("seed", "B", "B_boot")],
      result$record[c(exact_fields, numeric_fields)],
      list(streams_exact = length(result$streams), audit_files_verified = nrow(artifacts))),
    historical_files_unchanged = length(historical_files),
    debug_trials = 1L, formal_simulation = 0L, formal_calibration = 0L, formal_validation = 0L)
  jsonlite::write_json(summary, file.path(output, "smoke_summary.json"), auto_unbox = TRUE,
                       pretty = TRUE, digits = 16, na = "null")
  cat("Installed tsahec smoke passed: Table 8, one debug trial, 11 exact streams, audit readback.\n")
})
