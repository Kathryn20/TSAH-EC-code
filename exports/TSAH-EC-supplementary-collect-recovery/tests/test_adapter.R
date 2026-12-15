# Local metadata/reporting regression tests; no simulated patients or draws.
args <- commandArgs(TRUE)
stopifnot(length(args) == 2L)
bundle <- normalizePath(args[[1L]], mustWork = TRUE)
repo <- normalizePath(args[[2L]], mustWork = TRUE)
source(file.path(bundle, "recover_collect.R"))
checks <- character()
check <- function(label, value) {
  stopifnot(isTRUE(value))
  checks <<- c(checks, label)
  cat("PASS:", label, "\n")
}
fails <- function(expr, pattern) {
  err <- tryCatch({ force(expr); NULL }, error = identity)
  stopifnot(inherits(err, "error"), grepl(pattern, conditionMessage(err), fixed = TRUE))
  TRUE
}
rng_before <- if (exists(".Random.seed", .GlobalEnv, inherits = FALSE)) .Random.seed else NULL
expected <- data.frame(task_id = paste0("unit_task_", 1:28000),
  conduct_id = c(rep(paste0("unit_conduct_", 1:4000), each = 2L), rep(NA_character_, 20000)),
  batch_id = c(rep(1:20, each = 400L), rep(21:120, each = 200L)),
  status = "not_started", stringsAsFactors = FALSE)
raw <- expected
raw$conduct_id[is.na(raw$conduct_id)] <- ""
original <- serialize(raw, NULL)
fixed <- .recovery_fixed_tasks(raw, expected)
check("decode only 20000 ordinary conduct IDs", identical(fixed, expected))
check("original data frame unchanged", identical(original, serialize(raw, NULL)))
bad <- raw; bad$conduct_id[c(1L, 8001L)] <- bad$conduct_id[c(8001L, 1L)]
check("same counts at wrong missing positions rejected",
  fails(.recovery_fixed_tasks(bad, expected), "missingness"))
bad <- raw; bad$conduct_id[1L] <- "foreign_conduct"
check("foreign paired identity rejected", fails(.recovery_fixed_tasks(bad, expected), "differs"))
bad <- raw; bad$task_id[9000L] <- "foreign_task"
check("non-conduct field drift rejected", fails(.recovery_fixed_tasks(bad, expected), "differs"))
check("row order drift rejected", fails(.recovery_fixed_tasks(raw[c(2L, 1L, 3:28000), ], expected), "differs"))
check("changed budget rejected", fails(.recovery_fixed_tasks(raw[-1L, ], expected), "structure"))
bad <- raw; bad$conduct_id[8001L] <- NA_character_
check("unexpected original NA rejected", fails(.recovery_fixed_tasks(bad, expected), "structure"))

# Reproduce the actual failure using the unmodified accepted reporting function
# and two previously saved aggregate debug rows. No outcome generation occurs.
reporting <- new.env(parent = globalenv())
sys.source(file.path(repo, "exports/TSAH-EC-supplementary-RCC-20261124",
  "TSAH-EC-supplementary/R/reporting/aim1_tables.R"), envir = reporting)
fixture <- new.env(parent = baseenv())
sys.source(file.path(repo, "tests/supplementary/fixtures_controller.R"), envir = fixture)
records <- fixture$supplementary_controller_fixture$rows
records$sensitivity <- "omit_x5"
records$baseline_profile <- "stable"
records$conduct_id <- NA_character_
tasks <- records; tasks$status <- "completed"; tasks$conduct_id <- ""
check("accepted reporter reproduces the RCC collect error",
  fails(reporting$.aim1_table_requested(records, tasks), "Invalid or inconsistent Aim 1 shared conduct identity."))
tasks$conduct_id <- NA_character_
check("same accepted reporter succeeds with decoded identities",
  nrow(reporting$.aim1_table_requested(records, tasks)) == 2L)

# Lightweight CLI contract fixture: authority checks are stubbed ONLY in this
# temporary test deployment. These fixtures cannot qualify a real study.
temporary <- tempfile("supp-reporting-recovery-unit-"); dir.create(temporary)
project <- file.path(temporary, "project"); dir.create(project)
dir.create(file.path(project, "user"))
run <- file.path(temporary, "run"); dir.create(run)
dir.create(file.path(run, "slurm"))
writeLines("Error: Invalid or inconsistent Aim 1 shared conduct identity.",
  file.path(run, "slurm/collect-13412471.err"))
state <- list(study = list(root = run, tasks = raw, schedule = data.frame(),
  frozen = list(signature = "8bd5603dd5a4f1d50bc740d57aa47324", config = list())), expected = expected,
  status = data.frame(batch_id = 1:120, completed = c(rep(400L, 20L), rep(200L, 100L)),
    failed = 0L, remaining = 0L, checkpoint = "completed"))
state_path <- file.path(run, "unit_fixture.rds")
saveRDS(state, state_path)
entry <- c(paste0(".unit_path <- ", encodeString(state_path, quote = '"')),
  ".supp_keys <- letters[1:7]",
  ".supp_read <- function(run) readRDS(.unit_path)$study",
  "supplementary_rcc_status <- function(run) readRDS(.unit_path)$status",
  ".supp_plan <- function(study, key) list(unit_test = TRUE)",
  ".supp_assignments <- function(plans, schedule) readRDS(.unit_path)$expected",
  ".supp_engine <- function(...) stop('TEST: engine must not be called by check')",
  ".supp_collect <- function(...) stop('TEST: collector must not be called by check')")
writeLines(entry, file.path(project, "user/supplementary_rcc.R"))
snapshot <- function() {
  files <- list.files(temporary, recursive = TRUE, full.names = TRUE)
  tools::md5sum(files)
}
before <- snapshot()
.recovery_main(c("check", project, run))
check("check mode writes no files and never enters the engine/collector",
  identical(before, snapshot()))
state$status$checkpoint[120L] <- "incomplete"; saveRDS(state, state_path)
check("unverified batch rejected before recovery",
  fails(.recovery_main(c("check", project, run)), "Require all 120 batches"))
state$status$checkpoint[120L] <- "completed"; saveRDS(state, state_path)
dir.create(file.path(run, "tables"))
check("partial tables retained and rejected",
  fails(.recovery_main(c("check", project, run)), "Preserve existing tables"))
unlink(file.path(run, "tables"), recursive = TRUE)
dir.create(file.path(run, "collection.lock"))
check("existing collection lock retained and rejected",
  fails(.recovery_main(c("check", project, run)), "Preserve existing tables"))
check("tests leave RNG unchanged", identical(rng_before,
  if (exists(".Random.seed", .GlobalEnv, inherits = FALSE)) .Random.seed else NULL))
cat("Local checks passed:", length(checks), "\n")
cat("Trials, patients, predictive draws and bootstrap draws generated: 0.\n")
