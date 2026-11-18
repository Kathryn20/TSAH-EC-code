# Metadata-only controller checks. Synthetic fixtures are not Monte Carlo trials.
# Run from checkout with the accepted b5ae76e package library available.
stopifnot(requireNamespace("tsahec", quietly = TRUE))
ns <- asNamespace("tsahec")
unit <- new.env(parent = globalenv())
sys.source("user/aim1_rcc.R", envir = unit)
checks <- character()
check <- function(name, ...) {
  stopifnot(...)
  checks <<- c(checks, name)
}
fails <- function(expr, pattern = NULL) {
  error <- tryCatch({ force(expr); NULL }, error = identity)
  stopifnot(inherits(error, "error"))
  if (!is.null(pattern)) stopifnot(grepl(pattern, conditionMessage(error)))
  invisible(error)
}
temporary <- tempfile("aim1-rcc-unit-", tmpdir = "/private/tmp")
dir.create(temporary)
review <- file.path(temporary, "validation_review")
dir.create(review)
output <- file.path(temporary, "run")
config <- unit$aim1_rcc_config(review, output, 2026111819L)
preview <- unit$aim1_rcc_preview(config)
check("80 fixed batches and 16000/56000 packet/method budgets", nrow(preview) == 80L,
      identical(preview$batch_id, 1:80), sum(preview$packets) == 16000L,
      sum(preview$method_executions) == 56000L, all(preview$packets == 200L),
      all(preview$plan_key[1:60] == "primary"), all(preview$plan_key[61:80] == "shift"),
      identical(as.integer(table(paste(preview$plan_key, preview$setting_id, preview$scenario_id))), rep(10L, 8L)),
      all(preview$replicate_start == rep(seq.int(1L, 1801L, by = 200L), 8L)),
      all(preview$replicate_end == rep(seq.int(200L, 2000L, by = 200L), 8L)))
for (field in c("n_S", "x", "n_H", "M", "R", "batch_size", "B", "B_boot")) {
  args <- list(validation_review_dir = review, output_dir = output, master_seed = 2026111819L)
  args[[field]] <- c(n_S=70L,x=42L,n_H=300L,M=155L,R=2000L,batch_size=200L,B=1000L,B_boot=1000L)[[field]] + 1L
  fails(do.call(unit$aim1_rcc_config, args))
}
check("unsupported dimensions and budgets rejected", TRUE)
dir.create(file.path(review, "workflow"))
seed_before <- if (exists(".Random.seed", .GlobalEnv, inherits = FALSE)) get(".Random.seed", .GlobalEnv) else NULL
fails(unit$prepare_aim1_rcc(config), "completed passing|completion artifacts")
check("missing validation stops before output or RNG", !file.exists(output),
      identical(seed_before, if (exists(".Random.seed", .GlobalEnv, inherits = FALSE)) get(".Random.seed", .GlobalEnv) else NULL))

# All following fake engines and receipts live only in this private unit scope.
# No public loader, package namespace or qualification guard is modified.
reference <- "results/aim1_current_debug/20261118_pair02"
saved_plan <- readRDS(file.path(reference, "user_plan.rds"))
saved_value <- readRDS(file.path(reference, "moderate__H1__00001/replicate.rds"))
fake <- new.env(parent = emptyenv())
trace <- character()
fake$.aim1_build_packet <- function(plan, task) {
  trace <<- c(trace, "build")
  saved_value$shared_packet
}
fake$.aim1_conduct_all <- function(packet, plan, task) {
  trace <<- c(trace, "conduct")
  list(implementations = lapply(saved_value$method_results, `[[`, "implementation"),
       audits = lapply(saved_value$method_results, `[[`, "audit"),
       timings = setNames(rep(0, 4L), saved_plan$spec$methods))
}
fake$aim1_make_outcome_bank <- function(data, truth, config, streams) {
  trace <<- c(trace, "outcomes")
  saved_value$shared_packet$outcome_bank
}
fake$.aim1_execute_method <- function(plan, task, method, ...) {
  trace <<- c(trace, paste0("execute_", method))
  saved_value$method_results[[method]]
}
fake$aim1_method_record <- ns$aim1_method_record
fake$.aim1_rcc_recheck <- function() invisible(TRUE)
replay_path <- file.path(temporary, "saved_result_replay")
replayed <- unit$.aim1_rcc_compute_packet(fake, saved_plan, saved_value$task, replay_path, "unit_replay")
fields <- setdiff(names(replayed), c("runtime_seconds", "audit_path", "audit_hash"))
check("light pipeline preserves saved scientific scalar results", isTRUE(all.equal(
  replayed[fields], saved_value$method_records[fields], tolerance = 1e-12, check.attributes = FALSE)),
  identical(trace, c("build", "conduct", "outcomes", paste0("execute_", saved_plan$spec$methods))))
readback <- unit$.aim1_rcc_read_completion(replay_path, saved_plan, saved_value$task, "unit_replay")
check("saved lightweight completion accepted", identical(replayed, readback))
receipt <- readRDS(file.path(replay_path, "completion.rds"))
bad_receipt <- receipt; bad_receipt$study_signature <- "changed"
bad_receipt$signature <- unit$.aim1_rcc_sig(bad_receipt[setdiff(names(bad_receipt), "signature")])
saveRDS(bad_receipt, file.path(replay_path, "completion.rds"))
fails(unit$.aim1_rcc_read_completion(replay_path, saved_plan, saved_value$task, "unit_replay"))
saveRDS(receipt, file.path(replay_path, "completion.rds"))
broken <- new.env(parent = fake)
broken$.aim1_build_packet <- function(...) stop("unit software error before patients")
error_path <- file.path(temporary, "software_error")
fails(unit$.aim1_rcc_compute_packet(broken, saved_plan, saved_value$task, error_path, "unit_failure"), "unit software error")
error <- readRDS(file.path(error_path, "failure.rds"))
check("software error preserves context and never assigns nonrejection",
      identical(error$status, "execution_error"), identical(error$statistical_decision_assigned, FALSE),
      !file.exists(file.path(error_path, "completion.rds")))
fails(unit$.aim1_rcc_read_completion(error_path, saved_plan, saved_value$task, "unit_failure"), "failed packet")

build_plan <- function(key) {
  plan <- saved_plan
  shift <- key == "shift"
  plan$spec$R <- 2000L
  plan$spec$output_dir <- file.path(output, "packets", key)
  plan$spec$settings <- if (shift) list(mild_baseline_shift = list(lambda = .5, baseline_profile = "mild_baseline_shift")) else
    list(high = list(lambda = .8, baseline_profile = "stable"), moderate = list(lambda = .5, baseline_profile = "stable"), low = list(lambda = .2, baseline_profile = "stable"))
  plan$spec$methods <- if (shift) c("support", "planning_only") else saved_plan$spec$methods
  plan$spec$sensitivity <- if (shift) "mild_baseline_shift" else NULL
  plan$tasks <- expand.grid(replicate_id = 1:2000, scenario_id = c("H0", "H1"),
    setting_id = names(plan$spec$settings), KEEP.OUT.ATTRS = FALSE, stringsAsFactors = FALSE)
  plan$tasks$task_id <- paste(plan$tasks$setting_id, plan$tasks$scenario_id, sprintf("%05d", plan$tasks$replicate_id), sep = "__")
  plan$tasks$packet_id <- paste0("unit_", key, "_", plan$tasks$task_id)
  plan$signature <- paste0("unit_", key, "_signature")
  plan$plan_id <- paste0("unit_", key, "_plan")
  plan$streams <- list()
  plan
}
plans <- list(primary = build_plan("primary"), shift = build_plan("shift"))
assignments <- unit$.aim1_rcc_assignments(plans, preview)
check("every packet has exactly one frozen batch", nrow(assignments) == 16000L,
      !anyDuplicated(assignments$packet_id), !anyDuplicated(assignments$task_id),
      identical(as.integer(table(factor(assignments$batch_id, levels = 1:80))), rep(200L, 80L)))
bad_plans <- plans; bad_plans$shift$tasks$packet_id[1L] <- plans$primary$tasks$packet_id[1L]
fails(unit$.aim1_rcc_assignments(bad_plans, preview))
bad_preview <- preview; bad_preview$replicate_end[1L] <- 199L
fails(unit$.aim1_rcc_assignments(plans, bad_preview))
check("duplicate and missing batch assignments rejected", TRUE)

dir.create(output)
dir.create(file.path(output, "plans"))
paths <- file.path(output, "plans", c("primary.rds", "shift.rds"))
for (i in seq_along(plans)) saveRDS(plans[[i]], paths[[i]])
unit$.aim1_rcc_csv(preview, file.path(output, "batch_schedule.csv"))
unit$.aim1_rcc_csv(assignments, file.path(output, "requested_tasks.csv"))
unit$.aim1_rcc_csv(data.frame(rng_state = character()), file.path(output, "rng_schedule.csv"))
unit$.aim1_rcc_json(config, file.path(output, "configuration.json"))
for (key in c("primary", "shift")) unit$.aim1_rcc_csv(data.frame(rng_state = character()), file.path(output, "plans", paste0(key, "_rng_schedule.csv")))
frozen <- list(schema = "tsahec_aim1_rcc_study_v1", config = config,
  plan_files = unit$.aim1_rcc_fingerprints(paths),
  files = unit$.aim1_rcc_fingerprints(file.path(output, c("batch_schedule.csv", "requested_tasks.csv", "rng_schedule.csv", "configuration.json", "plans/primary_rng_schedule.csv", "plans/shift_rng_schedule.csv"))),
  source = unit$.aim1_rcc_fingerprints(unit$.aim1_rcc_sources()), runtime = ns$.aim1_runtime())
frozen$signature <- unit$.aim1_rcc_sig(frozen)
saveRDS(frozen, file.path(output, "frozen.rds"))
invisible(unit$.aim1_rcc_read(output))
bad <- frozen; bad$config$expected$M <- 156L
bad$signature <- unit$.aim1_rcc_sig(bad[setdiff(names(bad), "signature")])
saveRDS(bad, file.path(output, "frozen.rds"))
fails(unit$.aim1_rcc_read(output)); saveRDS(frozen, file.path(output, "frozen.rds"))
original_sources <- unit$.aim1_rcc_sources
extra <- file.path(temporary, "changed_source.R"); writeLines("# unit source", extra)
unit$.aim1_rcc_sources <- function() c(original_sources(), extra)
fails(unit$.aim1_rcc_read(output)); unit$.aim1_rcc_sources <- original_sources
schedule_path <- file.path(output, "batch_schedule.csv")
schedule_bytes <- readBin(schedule_path, "raw", n = file.info(schedule_path)$size)
writeLines("changed", schedule_path); fails(unit$.aim1_rcc_read(output))
writeBin(schedule_bytes, schedule_path)
check("changed frozen config sources and schedule rejected", TRUE)

# Deterministic worker fixture. Its records are copies of saved debug rows with
# unit identities; they remain explicitly test_only and are never formal data.
reference_rows <- utils::read.csv(file.path(reference, "method_records.csv"), stringsAsFactors = FALSE)
unit_rows <- function(plan, task) {
  rows <- reference_rows[reference_rows$scenario_id == task$scenario_id & reference_rows$method %in% plan$spec$methods, , drop = FALSE]
  rows <- rows[match(plan$spec$methods, rows$method), , drop = FALSE]
  for (field in c("task_id", "packet_id", "setting_id", "scenario_id", "replicate_id")) rows[[field]] <- task[[field]]
  rows$plan_id <- plan$plan_id
  rows$lambda <- plan$spec$settings[[task$setting_id]]$lambda
  rows$baseline_profile <- plan$spec$settings[[task$setting_id]]$baseline_profile
  rows$sensitivity <- if (is.null(plan$spec[["sensitivity"]])) NA_character_ else plan$spec$sensitivity
  rows$test_only <- TRUE
  rows$unit_test <- TRUE
  rownames(rows) <- NULL
  rows
}
unit_receipt <- function(plan, task, study_signature, path) {
  rows <- unit_rows(plan, task)
  saved <- list(schema = "tsahec_aim1_rcc_packet_v1", status = "completed", study_signature = study_signature,
    plan_signature = plan$signature, task_id = task$task_id, packet_id = task$packet_id,
    method_records = rows, component_states = plan$streams[[task$task_id]], elapsed_seconds = 0)
  saved$signature <- unit$.aim1_rcc_sig(saved)
  dir.create(path, recursive = TRUE, showWarnings = FALSE)
  saveRDS(saved, file.path(path, "completion.rds"))
  rows
}
fake$validate_aim1_plan <- function(plan) invisible(TRUE)
fake$.aim1_task <- ns$.aim1_task
calls <- 0L
unit$.aim1_rcc_load_engine <- function(...) fake
unit$.aim1_rcc_compute_packet <- function(engine, plan, task, path, study_signature) {
  calls <<- calls + 1L
  unit_receipt(plan, task, study_signature, path)
}
first <- assignments[assignments$batch_id == 1L, , drop = FALSE]
for (i in 1:199) {
  task <- ns$.aim1_task(plans$primary, first$setting_id[i], first$scenario_id[i], first$replicate_id[i])
  unit_receipt(plans$primary, task, frozen$signature, unit$.aim1_rcc_packet_path(plans$primary, task))
}
last <- ns$.aim1_task(plans$primary, first$setting_id[200L], first$scenario_id[200L], first$replicate_id[200L])
interrupted <- unit$.aim1_rcc_packet_path(plans$primary, last)
dir.create(interrupted, recursive = TRUE); saveRDS(list(unit_test = TRUE, incomplete = TRUE), file.path(interrupted, "partial.rds"))
complete_files <- list.files(file.path(output, "packets", "primary"), pattern = "completion.rds", recursive = TRUE, full.names = TRUE)
hashes <- tools::md5sum(complete_files)
unit$run_aim1_rcc_batch(output, 1L)
check("resume skips 199 completions and resumes same interrupted task", calls == 1L,
      identical(hashes, tools::md5sum(complete_files)),
      length(Sys.glob(paste0(interrupted, ".interrupted-*"))) == 1L)
unit$run_aim1_rcc_batch(output, 1L)
check("completed batch does not rerun packets", calls == 1L)
status <- unit$aim1_rcc_status(output)
check("batch status isolated from other workers", status$completed[1L] == 200L,
      all(status$completed[-1L] == 0L), all(status$failed == 0L))
exports <- 0L
fake$export_aim1_tables <- function(...) { exports <<- exports + 1L; ns$export_aim1_tables(...) }
fails(unit$collect_aim1_rcc(output), "Incomplete execution")
requested <- utils::read.csv(file.path(output, "task_status.csv"), stringsAsFactors = FALSE)
check("incomplete collection retains all requested tasks", nrow(requested) == 16000L,
      sum(requested$status == "completed") == 200L, exports == 0L, !dir.exists(file.path(output, "tables")))

# Pure synthetic complete collection: no packet computation, no random calls.
original_read_completion <- unit$.aim1_rcc_read_completion
unit$.aim1_rcc_read_completion <- function(path, plan, task, study_signature) unit_rows(plan, task)
collection <- unit$collect_aim1_rcc(output)
table_files <- list.files(file.path(output, "tables"), full.names = TRUE)
table_hashes <- tools::md5sum(table_files)
receipt_before <- tools::md5sum(file.path(output, "collection.rds"))
unit$collect_aim1_rcc(output)
check("completed collection is idempotent", exports == 1L,
      identical(table_hashes, tools::md5sum(table_files)),
      identical(receipt_before, tools::md5sum(file.path(output, "collection.rds"))))
unit$.aim1_rcc_read_completion <- original_read_completion
check("complete fixture collection exports original Tables 3 to 7", nrow(collection$task_status) == 16000L,
      nrow(collection$method_records) == 56000L, exports == 1L,
      all(collection$method_records$test_only),
      all(vapply(paste0("table", 3:7, ".csv"), function(name) file.exists(file.path(output, "tables", name)), logical(1))))
check("all requested manuscript table cells are produced", identical(
      vapply(collection$tables[paste0("table", 3:7)], nrow, integer(1)),
      setNames(c(12L, 18L, 20L, 20L, 8L), paste0("table", 3:7))))
audit <- "results/aim1_rcc_preparation/20261118_80batch01"
unit_tables <- file.path(audit, "unit_tables")
dir.create(unit_tables, recursive = TRUE, showWarnings = FALSE)
for (name in c(paste0("table", 3:7, ".csv"), "status.csv")) {
  from <- file.path(output, "tables", name); to <- file.path(unit_tables, name)
  if (file.exists(to)) stopifnot(identical(unname(tools::md5sum(from)), unname(tools::md5sum(to)))) else stopifnot(file.copy(from, to))
}
writeLines(c("# Synthetic reporting fixtures", "",
  "These Tables 3--7 and status.csv are deterministic test_only/unit_test fixtures.",
  "Saved debug scalar rows were copied under synthetic task identities to exercise",
  "the 16000-packet / 56000-method-row aggregation contract. No new patients,",
  "outcomes, trials, model fits or bootstrap samples were generated.",
  "manuscript_budget_met checks the requested count structure only; it is not",
  "calibration, validation or evidence about statistical performance."), file.path(unit_tables, "README.md"))
check("synthetic collection performs no packet computation", calls == 1L,
      identical(seed_before, if (exists(".Random.seed", .GlobalEnv, inherits = FALSE)) get(".Random.seed", .GlobalEnv) else NULL))

# Reuse saved debug rows only as explicit synthetic reporting fixtures; no outcomes
# are generated, no model is fitted, and no scientific result is re-executed.
reference <- "results/aim1_current_debug/20261118_pair02"
records <- utils::read.csv(file.path(reference, "method_records.csv"), stringsAsFactors = FALSE)
tasks <- utils::read.csv(file.path(reference, "task_status.csv"), stringsAsFactors = FALSE)
records$test_only <- TRUE
records$unit_test <- TRUE
pending <- tasks[tasks$scenario_id == "H1", , drop = FALSE]
pending$replicate_id <- 2L
pending$task_id <- "unit_pending_H1_00002"
pending$packet_id <- "unit_pending_packet_H1_00002"
pending$status <- "not_started"
tasks <- rbind(tasks, pending)
tables <- ns$summarize_aim1_tables(records, tasks)
support <- tables$table6[tables$table6$scenario_id == "H1" &
                          tables$table6$method == "support", , drop = FALSE]
check("requested denominators preserve pending packets", nrow(support) == 1L,
      support$R_requested == 2L, support$R_completed == 1L,
      support$unresolved_n == 1L, is.na(support$rejection_pct),
      support$rejection_lower_pct == 50, support$rejection_upper_pct == 100,
      support$CI_availability == .5)
check("primary CI remains 95 percent", all(tables$table6$ci_level == .95))
fails(ns$summarize_aim1_tables(rbind(records, records[1L, ]), tasks))
fails(ns$summarize_aim1_tables(records[-1L, ], tasks))
bad <- records
bad$phi2[1L] <- NA_integer_
fails(ns$summarize_aim1_tables(bad, tasks))
bad <- records
bad$M[1L] <- 156L
fails(ns$summarize_aim1_tables(bad, tasks))
check("duplicate missing unknown-decision and mixed-M rows rejected", TRUE)

cat(paste0("PASS: ", checks, "\n"), sep = "")
cat("Fixture authority: test_only/unit_test; not a calibrated or validated design.\n")
cat("Patient/outcome/trial/bootstrap executions: 0.\n")
cat("Unit output directory:", temporary, "\n")
