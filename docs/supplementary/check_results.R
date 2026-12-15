# Audit the original exports from trusted, separately supplied study files.
# This command never calls a worker, collector, trial generator or bootstrap.
check_results <- function(run, primary, validation, here) {
  root <- normalizePath(file.path(here, "../.."), mustWork = TRUE)
  csv <- function(path) read.csv(path, stringsAsFactors = FALSE, na.strings = c("", "NA"))
  json <- function(path) jsonlite::read_json(path, simplifyVector = TRUE)
  meta <- json(file.path(here, "version.json"))
  ns <- asNamespace("tsahec")
  stopifnot(identical(ns$.tsahec_package_provenance()$source_commit, meta$science_package_commit))
  api <- new.env(parent = globalenv())
  sys.source(file.path(root, "user/supplementary_rcc.R"), api)
  sys.source(file.path(root, "scripts/server_supplementary/supplementary_config.R"), api)
  frozen <- readRDS(file.path(run, "frozen.rds"))
  receipt <- readRDS(file.path(run, "collection.rds"))
  preparation <- json(file.path(run, "preparation.json"))
  stopifnot(frozen$signature == meta$study_signature,
            identical(receipt$signature, meta$collection_signature),
            receipt$study_signature == frozen$signature,
            receipt$requested_analyses == 28000L, receipt$completed_analyses == 28000L,
            preparation$study_signature == frozen$signature, preparation$batches == 120L,
            preparation$component_states == 256000L, preparation$shared_conduct_pairs == 4000L)
  # Compare saved file digests directly. R serialization embeds the writer version.
  hashes <- function(paths, ref) {
    keys <- basename(ref$path)
    stopifnot(!anyDuplicated(basename(paths)))
    for (path in paths) {
      digest <- ref$md5[keys == basename(path)]
      if (length(digest) != 1L || !identical(unname(tools::md5sum(path)), digest))
        stop("Saved checksum mismatch for ", basename(path))
    }
  }
  tables <- file.path(run, "tables")
  stopifnot(nrow(receipt$files) == 9L)
  saved <- c(file.path(run, "method_records.csv"), file.path(run, "task_status.csv"),
             file.path(tables, basename(receipt$files$path[3:9])))
  hashes(saved, receipt$files)
  hashes(file.path(run, "configuration.json"), frozen$files)
  external <- c(file.path(primary, c("method_records.csv", "task_status.csv")),
                file.path(validation, "workflow", "trial_records.csv"),
                file.path(root, "provenance", "local_test_rng_schedule.csv"))
  hashes(external, frozen$inputs)
  inventory <- csv(file.path(here, "sources.csv"))
  runtime <- inventory[inventory$role == "runtime", ]
  original <- sub("^.*/TSAH-EC-supplementary/", "", frozen$source$path)
  stopifnot(length(original) == 14L, !anyDuplicated(original),
            setequal(original, runtime$path),
            identical(frozen$source$md5, runtime$archive_md5[match(original, runtime$path)]))

  # Compute the batch preview with the public paths, without resolving RCC paths locally.
  cfg <- api$supplementary_inputs()
  keys <- c("schema", "expected", "R", "batch_size", "seeds", "save_policy", "prior_rng_schedule_files")
  stopifnot(identical(cfg[keys], frozen$config[keys]),
            identical(names(cfg$seeds), names(meta$formal_seeds)),
            all(cfg$seeds == unlist(meta$formal_seeds)))
  batches <- api$supplementary_rcc_preview(cfg)
  spec <- csv(file.path(here, "planning", "SUPPLEMENTARY_RCC_TASKS.csv"))
  planned <- csv(file.path(here, "planning", "SUPPLEMENTARY_RCC_BATCHES.csv"))
  stopifnot(isTRUE(all.equal(batches, planned, check.attributes = FALSE)),
            identical(spec$sensitivity, names(cfg$seeds)), all(spec$master_seed_default == cfg$seeds))
  tasks <- csv(saved[2L])
  rows <- csv(saved[1L])
  stopifnot(nrow(tasks) == 28000L, nrow(rows) == 28000L,
            !anyDuplicated(tasks$task_id), !anyDuplicated(tasks$packet_id),
            !anyDuplicated(rows$task_id), setequal(rows$task_id, tasks$task_id),
            all(tasks$status == "completed"), all(rows$execution_status == "completed"),
            all(rows$method == "support"), all(!rows$test_only),
            all(rows$validation_id == meta$validation_id), all(rows$rule_id == meta$rule_id),
            all(rows$frozen_design_id == meta$frozen_design_id), all(rows$validation_status == "passing"),
            all(rows$n_S == 70L & rows$x == 42L & rows$n_H == 300L & rows$M == 155L),
            all(rows$lambda == 0.5 & rows$B == 1000L & rows$B_boot == 1000L))
  common <- intersect(names(tasks), names(rows))
  ordered <- rows[match(tasks$task_id, rows$task_id), common]
  rownames(ordered) <- NULL
  stopifnot(identical(tasks[common], ordered))
  b <- batches[match(tasks$batch_id, batches$batch_id), ]
  expected <- ifelse(b$scenario_mode == "paired_H0_H1", tasks$scenario_id, b$scenario_mode)
  stopifnot(all(tasks$sensitivity == b$sensitivity), all(tasks$scenario_id == expected),
            all(tasks$replicate_id >= b$replicate_first & tasks$replicate_id <= b$replicate_last),
            identical(as.integer(table(tasks$batch_id)), as.integer(batches$scenario_analyses)),
            !anyDuplicated(tasks[c("sensitivity", "scenario_id", "replicate_id")]),
            setequal(tasks$scenario_id, c("H0", "H1")), all(table(tasks$sensitivity, tasks$scenario_id) == 2000L))
  paired <- b$scenario_mode == "paired_H0_H1"
  stopifnot(identical(is.na(tasks$conduct_id), !paired), sum(!paired) == 20000L)
  ids <- tasks[paired, ]
  left <- ids[ids$scenario_id == "H0", ]
  right <- ids[ids$scenario_id == "H1", ]
  stopifnot(nrow(left) == 4000L, !anyDuplicated(left$conduct_id),
            all(left$conduct_id == right$conduct_id), all(left$batch_id == right$batch_id),
            all(left$replicate_id == right$replicate_id))
  cat("PASS: 14 runtime fingerprints, 120 batches, 28000 records and 4000 H0/H1 pairs\n")

  # Test the historical decoder on a copy of completed tasks. The seven RCC
  # plan RDS files are unnecessary for this diagnostic on the exported records.
  recovery <- new.env(parent = globalenv())
  sys.source(file.path(root, "exports/TSAH-EC-supplementary-collect-recovery/recover_collect.R"), recovery)
  raw_tasks <- read.csv(saved[2L], stringsAsFactors = FALSE)
  stopifnot(all(is.na(ordered$conduct_id) == !paired))
  decoded <- recovery$.recovery_fixed_tasks(raw_tasks, tasks)
  stopifnot(identical(decoded, tasks), sum(raw_tasks$conduct_id == "") == 20000L)
  cat("PASS: 20000 blank conduct IDs decoded in memory, with the 8000 paired IDs unchanged\n")
  summaries <- ns$summarize_aim1_tables(rows, decoded)
  diag <- api$summarize_supplementary_diagnostics(external[1L], external[2L], external[3L])
  outputs <- list(
    tableS1_settings = api$.supp_setting_rows(),
    tableS2_sensitivity = api$.supp_sensitivity_output(summaries$sensitivity),
    tableS3_fallback_limits = diag$tableS3_fallback_limits,
    tableS4_bootstrap_se = diag$tableS4_bootstrap_se,
    tableS5_lock_timing = summaries$lock_timing,
    new_run_status = summaries$status[summaries$status$table %in% c("sensitivity", "lock_timing"), ],
    existing_result_status = diag$status)
  stopifnot(all(vapply(outputs, nrow, integer(1L)) == c(8L, 14L, 20L, 20L, 2L, 2L, 2L)))
  for (key in names(outputs)) {
    observed <- csv(file.path(tables, paste0(key, ".csv")))
    computed <- outputs[[key]]
    stopifnot(identical(names(observed), names(computed)), nrow(observed) == nrow(computed))
    for (name in names(computed)) {
      x <- observed[[name]]
      y <- computed[[name]]
      # read.csv infers logical for an entirely blank column, including fallback_reasons.
      if (!identical(is.na(x), is.na(y))) stop("Missingness changed in ", key, " / ", name)
      if (all(is.na(y))) next
      equal <- if (is.numeric(x) && is.numeric(y)) {
        all(abs(x - y) <= 1e-10 * pmax(1, abs(y)), na.rm = TRUE)
      } else identical(x, y)
      if (!equal) stop("Mismatch in ", key, " / ", name)
    }
    cat("PASS:", key, nrow(observed), "rows,", ncol(observed), "columns\n")
  }
  valid <- subset(outputs$tableS3_fallback_limits, scope == "independent_validation")
  stopifnot(identical(valid$scenario_id, c("H0", "H1")), all(valid$denominator == c(714L, 3641L)),
            all(is.na(valid$numerical_fallback_n)))
  hashes(saved, receipt$files)
  hashes(external, frozen$inputs)
  cat("PASS: all five exports and both status files agree. No trials or bootstrap draws executed.\n")
}

if (sys.nframe() == 0L) {
  args <- commandArgs(TRUE)
  if (length(args) != 3L) stop("Supply the supplementary, primary and validation review directories.")
  file <- sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1L])
  here <- dirname(normalizePath(file, mustWork = TRUE))
  check_results(args[1L], args[2L], args[3L], here)
}
