#!/usr/bin/env Rscript
# Verify archived exports and rebuild the summaries in memory only.
args <- commandArgs(TRUE)
if (length(args) != 2L) stop("Usage: check_results.R PRIMARY_DIR ADDITIONAL_DIR")
dirs <- setNames(normalizePath(args, mustWork = TRUE), c("primary", "additional"))
script <- sub("^--file=", "", grep("^--file=", commandArgs(), value = TRUE))
here <- dirname(normalizePath(script, mustWork = TRUE))
root <- dirname(dirname(here))
versions <- jsonlite::read_json(file.path(here, "versions.json"))
index <- read.csv(file.path(here, "sources.csv"), stringsAsFactors = FALSE)
engine <- utils::packageDescription("tsahec")
stopifnot(identical(engine[["Config/tsahec/SourceCommit"]], versions$engine_source),
          identical(engine$Version, "0.1.0"))
pkg <- read.csv(file.path(here, "planning/package_sources.csv"), stringsAsFactors = FALSE)
stopifnot(nrow(pkg) == 42L,
          all(tools::md5sum(file.path(root, pkg$canonical_path)) == pkg$canonical_md5))

verify_files <- function(paths, expected) {
  stopifnot(length(paths) == length(expected), length(paths) > 0L,
            !anyDuplicated(paths), all(file.exists(paths)),
            all(tools::md5sum(paths) == expected))
}

verify_export <- function(label, counts, n_source, n_files) {
  dir <- dirs[[label]]
  f <- readRDS(file.path(dir, "frozen.rds"))
  r <- readRDS(file.path(dir, "collection.rds"))
  prep <- jsonlite::read_json(file.path(dir, "preparation.json"))
  stopifnot(identical(f$signature, versions[[label]]$study),
            identical(f$signature, prep$study_signature),
            identical(r$study_signature, f$signature),
            identical(r$signature, versions[[label]]$collection),
            identical(f$runtime$R, "R version 4.5.2 (2025-10-31)"),
            identical(f$runtime$platform, versions$runtime$platform),
            all(vapply(names(f$runtime$packages), function(n)
              f$runtime$packages[[n]] == versions$runtime[[n]], logical(1))),
            r$requested_packets == counts[1], r$completed_packets == counts[1],
            r$method_rows == counts[2], prep$packets == counts[1],
            prep$method_executions_requested == counts[2],
            prep$batches == counts[3], prep$component_states == counts[4],
            f$config$R == 2000L, f$config$batch_size == 200L,
            nrow(f$source) == n_source, nrow(r$files) == n_files)
  src <- index[index$study == label & index$role == "frozen_source", ]
  rel <- sub("^.*/TSAH-EC-aim1-[^/]+/", "", f$source$path)
  stopifnot(setequal(src$path, rel), !anyDuplicated(rel),
            all(src$frozen_md5[match(rel, src$path)] == f$source$md5))
  cfg <- f$files[basename(f$files$path) == "configuration.json", ]
  verify_files(file.path(dir, "configuration.json"), cfg$md5)
  relative <- substring(r$files$path, nchar(f$config$output_dir) + 2L)
  stopifnot(all(startsWith(r$files$path, paste0(f$config$output_dir, "/"))))
  verify_files(file.path(dir, relative), r$files$md5)
  cat(label, "PASS:", n_source, "frozen source digests and", n_files, "collected files\n")
  f
}

primary <- verify_export("primary", c(16000, 56000, 80, 240000), 7L, 10L)
extra <- verify_export("additional", c(8000, 16000, 40, 96000), 14L, 7L)
stopifnot(identical(extra$config$expected, primary$config$expected),
          identical(primary$config$plan_seeds, list(primary = 2026112091L, shift = 2026112092L)),
          identical(unname(extra$config$seeds), c(2026112591L, 2026112592L)),
          identical(unname(extra$config$deltas), c(.25, .5)),
          identical(extra$config$primary_results_dir, primary$config$output_dir))
files <- c("collection.rds", "frozen.rds", "configuration.json", "method_records.csv", "task_status.csv")
ids <- match(file.path(primary$config$output_dir, files), extra$inputs$path)
stopifnot(!anyNA(ids))
verify_files(file.path(dirs[["primary"]], files), extra$inputs$md5[ids])
cat("PASS: primary inputs match the additional study's frozen input hashes\n")

compare_table <- function(data, path) {
  saved <- read.csv(path, na.strings = c("", "NA"), stringsAsFactors = FALSE)
  stopifnot(identical(dim(data), dim(saved)), identical(names(data), names(saved)))
  for (key in names(data)) {
    x <- data[[key]]
    y <- saved[[key]]
    ok <- identical(is.na(x), is.na(y))
    keep <- !is.na(y)
    if (ok && any(keep)) {
      ok <- if (is.numeric(x) && is.numeric(y)) {
        all(x[keep] == y[keep] | abs(x[keep] - y[keep]) <= 1e-10)
      } else {
        identical(as.character(x[keep]), as.character(y[keep]))
      }
    }
    if (!isTRUE(ok)) stop("Mismatch: ", basename(path), " / ", key)
  }
  cat("PASS:", basename(path), nrow(data), "x", ncol(data), "\n")
}

source(file.path(root, "user/aim1_shift_rcc.R"))
# Reconstruct a preview with the original settings and local path normalization.
# No path in the frozen RDS is edited or used for writing.
preview_config <- do.call(aim1_shift_rcc_config,
                          extra$config[names(formals(aim1_shift_rcc_config))])
preview <- aim1_shift_rcc_preview(preview_config)
compare_table(preview, file.path(here, "planning/batch_plan.csv"))
records <- function(dir) file.path(dir, "method_records.csv")
status <- function(dir) file.path(dir, "task_status.csv")
original_plan <- aim1_rcc_preview(primary$config)
compare_table(original_plan, file.path(here, "planning/primary_batch_plan.csv"))
check_batches <- function(plan, dir, additional) {
  tasks <- read.csv(status(dir), stringsAsFactors = FALSE)
  by_batch <- split(tasks, tasks$batch_id)
  stopifnot(setequal(names(by_batch), as.character(plan$batch_id)))
  for (i in seq_len(nrow(plan))) {
    p <- plan[i, ]
    block <- by_batch[[as.character(p$batch_id)]]
    first <- if (additional) p$replicate_first else p$replicate_start
    last <- if (additional) p$replicate_last else p$replicate_end
    setting <- if (additional) p$plan_key else p$setting_id
    stopifnot(nrow(block) == p$packets, all(block$status == "completed"),
              identical(sort(block$replicate_id), seq.int(first, last)),
              all(block$setting_id == setting), all(block$scenario_id == p$scenario_id),
              all(block$expected_methods == p$methods), all(block$plan_key == p$plan_key))
    if (additional) stopifnot(all(block$stage2_x5_mean == p$stage2_x5_mean))
  }
  cat("PASS:", nrow(plan), "batches matched to task_status.csv\n")
}
check_batches(original_plan, dirs[[1]], FALSE)
check_batches(preview, dirs[[2]], TRUE)
original <- get("summarize_aim1_tables", envir = asNamespace("tsahec"), inherits = FALSE)(
  records(dirs[[1]]), status(dirs[[1]]))
stopifnot("table7" %in% names(original))
compare_table(original$table7, file.path(dirs[[1]], "tables/table7.csv"))
combined <- summarize_aim1_shift_tables(records(dirs[[2]]), status(dirs[[2]]),
                                       records(dirs[[1]]), status(dirs[[1]]))
stopifnot(setequal(names(combined), c("comparison", "forecast", "paired", "status", "reuse")))
for (nm in names(combined)) {
  compare_table(combined[[nm]], file.path(dirs[[2]], "tables", paste0("x5_shift_", nm, ".csv")))
}
