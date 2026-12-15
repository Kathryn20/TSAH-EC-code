# Unit metadata/filesystem checks; no scientific engine or RNG is executed.
args <- commandArgs(TRUE)
directory <- normalizePath(if (length(args)) args[[1L]] else
  "exports/TSAH-EC-RCC-b5ae76e/aim2_validation_R4000/aim2-validation-R4000-b5ae76e-finalize")
module <- new.env(parent = baseenv())
sys.source(file.path(directory, "finalize_prepare.R"), module)
stopifnot(!isNamespaceLoaded("tsahec"))
root <- tempfile("finalization-unit-", tmpdir = tempdir())
dir.create(root)
root <- normalizePath(root)
review <- file.path(root, "validation_R4000_review.kOzeDK")
dir.create(review)
staging <- file.path(root, "staging")
dir.create(staging)
plan <- list(validation_plan_signature = "53ddab642476c4c1b106d600f9422058",
  budget = list(R = 4000L, B = 1000L, B_boot = 1000L), master_seed = 2026111787L,
  validation_id = basename(review), output_dir = file.path(review, "workflow"),
  batch = list(tasks = data.frame(unit_fixture = seq_len(8000L))),
  rng_schedule = data.frame(unit_fixture = seq_len(88000L)),
  calibration_evidence = list(selected_candidate_id = "candidate-2d3d32b16232d272"))
module$check_finalization_identity(plan, review)
failure <- function(expr) {
  error <- tryCatch({ force(expr); NULL }, error = identity)
  stopifnot(inherits(error, "error")); invisible(error)
}
for (name in c("validation_plan_signature", "master_seed", "validation_id", "output_dir")) {
  changed <- plan; changed[[name]] <- "foreign"
  failure(module$check_finalization_identity(changed, review))
}
for (name in c("R", "B", "B_boot")) {
  changed <- plan; changed$budget[[name]] <- 100L
  failure(module$check_finalization_identity(changed, review))
}
changed <- plan; changed$batch$tasks <- changed$batch$tasks[-1L, , drop = FALSE]
failure(module$check_finalization_identity(changed, review))
changed <- plan; changed$rng_schedule <- changed$rng_schedule[-1L, , drop = FALSE]
failure(module$check_finalization_identity(changed, review))
changed <- plan; changed$calibration_evidence$selected_candidate_id <- "manual-winner"
failure(module$check_finalization_identity(changed, review))
cat("PASS: exact inspected identity accepted; foreign identity/seed/path/budget/counts/winner rejected.\n")
names <- c("a.csv", "b.json")
for (name in names) writeLines(paste("fixture", name), file.path(staging, name))
before <- unname(tools::md5sum(file.path(staging, names)))
module$install_missing_metadata(staging, review, names)
stopifnot(identical(before, unname(tools::md5sum(file.path(review, names)))))
for (name in names) writeLines(paste("fixture", name), file.path(staging, name))
times <- file.info(file.path(review, names))$mtime
module$install_missing_metadata(staging, review, names)
stopifnot(identical(times, file.info(file.path(review, names))$mtime))
unlink(file.path(review, names[[1L]]))
writeLines("different existing result", file.path(review, names[[2L]]))
failure(module$install_missing_metadata(staging, review, names))
stopifnot(!file.exists(file.path(review, names[[1L]])),
  identical(readLines(file.path(review, names[[2L]])), "different existing result"))
cat("PASS: only missing metadata committed; identical targets skipped; conflicts stop before any commit.\n")
stopifnot(!isNamespaceLoaded("tsahec"))
cat("Actual RNG allocations/baselines/outcomes/trials/bootstrap/Slurm submissions: 0.\n")
