# Installed-package server smoke test. Run start and resume in separate R processes.
# Rscript --vanilla run_section42_server_smoke.R start|resume /absolute/output

run_server_smoke <- function(action, output_dir) {
  if (!action %in% c("start", "resume")) stop("Expected start or resume.")
  if (!startsWith(output_dir, "/") || !dir.exists(output_dir)) {
    stop("Create the absolute output directory before running the script.")
  }
  output_dir <- normalizePath(output_dir, mustWork = TRUE)
  commit <- "386214537f8dac33967dbc7576053ab533f0e262"
  rule_id <- "candidate-d41571aa845b9bc1"
  profile <- "server_smoke_B1000"
  seed <- 2026110481L
  R <- 5L
  B <- 1000L
  pause_after <- 3L
  batch_dir <- file.path(output_dir, "batch")
  pause_file <- file.path(output_dir, "planned_pause.rds")
  csv <- function(x, filename) {
    utils::write.csv(x, file.path(output_dir, filename), row.names = FALSE)
  }
  checkpoint_hashes <- function(ids) {
    paths <- file.path(batch_dir, "trials", paste0(ids, ".rds"))
    hashes <- unname(tools::md5sum(paths))
    stopifnot(!anyNA(hashes))
    setNames(hashes, ids)
  }
  progress <- function(records, task) {
    row <- records[match(task$task_id, records$task_id), , drop = FALSE]
    cat(sprintf("%d/%d  %s  x=%s  M=%s  %s\n",
      sum(records$status == "completed"), nrow(records),
      row$scenario_id, row$x, row$M, row$path))
    flush.console()
  }

  if (action == "start") {
    stopifnot(!file.exists(batch_dir), !file.exists(pause_file))
    requireNamespace("tsahec") || stop("Install tsahec in the selected R library.")
    cat("R:", R.version.string, "\ntsahec:", as.character(packageVersion("tsahec")), "\n")
    cat("Rebuilding the saved shortlist rank-1 mapping in this R session...\n")
    planning_seconds <- system.time({
      target_map <- tsahec::build_design_target_map(
        n_S = 68L, r_L = 28L, r_U = 45L, experimental_prior = c(1, 1),
        control_prior = c(9, 11), eta = .93, theta_L = .10, theta_U = .45,
        candidates = 140:200
      )
      rule <- tsahec::freeze_target_map(target_map, commit, rule_id = rule_id)
    })[["elapsed"]]
    stopifnot(identical(rule$mapping$x, 29:44),
              identical(rule$mapping$M, c(rep(0L, 6L), rep(140L, 10L))))
    csv(rule$mapping, "candidate_M_map.csv")
    design <- list(planning_config = rule$config, manuscript_commit = commit,
      kappa = .50, rho_min = .10, alpha_star = .05, xi = .50,
      source_model = "six_main_effects", cc_cap_rule = "M", test_only = TRUE)
    scenarios <- list(H0 = tsahec::prepare_simulation_scenario("H0", n_H = 230L),
                      H1 = tsahec::prepare_simulation_scenario("H1", n_H = 230L))
    # Predeclare full audit packets for all ten test tasks.
    audit_ids <- unlist(lapply(names(scenarios), function(id) {
      paste("workflow", id, profile, sprintf("%05d", seq_len(R)), sep = "__")
    }), use.names = FALSE)
    batch <- tsahec::prepare_trial_batch(
      rule, design, scenarios, phase = "workflow", master_seed = seed,
      profiles = data.frame(profile_id = profile, R = R, B = B, B_boot = B),
      representative_tasks = audit_ids
    )
    stopifnot(identical(batch$tasks$task_id, audit_ids), isTRUE(batch$test_only))
    marker <- structure(list(message = "Planned pause after a durable checkpoint", call = NULL),
                        class = c("tsahec_server_smoke_pause", "condition"))
    start_seconds <- system.time({
      paused <- tryCatch({
        tsahec::run_trial_batch(batch, output_dir = batch_dir, progress = function(records, task) {
          progress(records, task)
          if (sum(records$status == "completed") == pause_after) stop(marker)
        })
        FALSE
      }, tsahec_server_smoke_pause = function(e) TRUE)
    })[["elapsed"]]
    stopped <- tsahec::read_trial_batch(batch_dir)
    ids <- stopped$records$task_id[stopped$records$status == "completed"]
    stopifnot(paused, length(ids) == pause_after,
              all(stopped$records$status[!stopped$records$task_id %in% ids] == "not_started"),
              all(stopped$manifest$attempts[ids] == 1L))
    saveRDS(list(batch_signature = batch$batch_signature, ids = ids,
      hashes = checkpoint_hashes(ids), attempts = stopped$manifest$attempts[ids],
      start_pid = Sys.getpid(), planning_seconds = planning_seconds,
      start_batch_seconds = start_seconds), pause_file)
    cat("PASS: planned pause after", pause_after, "durable checkpoints.\n")
    return(invisible(NULL))
  }

  paused <- readRDS(pause_file)
  before <- tsahec::read_trial_batch(batch_dir)
  batch <- before$batch
  done_before <- before$records$status == "completed"
  completed_before <- before$records$task_id[done_before]
  stopifnot(Sys.getpid() != paused$start_pid,
            identical(batch$batch_signature, paused$batch_signature),
            isTRUE(batch$test_only), identical(batch$phase, "workflow"),
            identical(batch$target_rule$rule_id, rule_id),
            nrow(batch$tasks) == 2L * R, all(batch$tasks$B == B),
            all(batch$tasks$B_boot == B), all(paused$ids %in% completed_before),
            identical(checkpoint_hashes(paused$ids), paused$hashes),
            identical(before$manifest$attempts[paused$ids], paused$attempts))
  hashes_before <- checkpoint_hashes(completed_before)
  resume_seconds <- system.time({
    result <- tsahec::run_trial_batch(batch, output_dir = batch_dir,
                                     resume = TRUE, progress = progress)
  })[["elapsed"]]
  records <- result$records
  kernel <- result$timings[result$timings$stage == "trial_total", ]
  entered <- records$task_id[records$stage2_started]
  stopifnot(all(records$status == "completed"), nrow(records) == 2L * R,
            all(table(records$scenario_id) == R), length(entered) > 0L,
            all(is.finite(records$estimate[records$stage2_started])),
            identical(checkpoint_hashes(completed_before), hashes_before),
            identical(result$manifest$attempts[completed_before],
                      before$manifest$attempts[completed_before]),
            !anyDuplicated(kernel$task_id), setequal(kernel$task_id, records$task_id))
  audits <- file.path(batch_dir, "representative_audits", records$task_id, "replicate.rds")
  stopifnot(all(file.exists(audits)))

  csv(data.frame(task_id = completed_before, md5_before = unname(hashes_before),
    md5_after = unname(checkpoint_hashes(completed_before)),
    attempts_before = unname(before$manifest$attempts[completed_before]),
    attempts_after = unname(result$manifest$attempts[completed_before])),
    "resume_verification.csv")
  grouped <- tsahec::summarize_trial_records(records)$groups
  csv(grouped[c("scenario_id", "R_requested", "R_completed", "R_stage2_entered",
                "stage1_positive_count", "stage2_positive_count", "positive_probability",
                "decisions_unknown", "test_only")], "workflow_summary.csv")
  runtime <- data.frame(planning_seconds = paused$planning_seconds,
    start_batch_seconds = paused$start_batch_seconds, resume_batch_seconds = resume_seconds,
    total_batch_seconds = paused$start_batch_seconds + resume_seconds,
    completed_trials = nrow(records), stage2_started = length(entered),
    median_stage2_trial_seconds = median(kernel$elapsed_sec[kernel$task_id %in% entered]),
    skipped_previously_completed = length(completed_before),
    formal_calibration_trials = 0L, formal_validation_trials = 0L)
  csv(runtime, "runtime_summary.csv")
  print(runtime, row.names = FALSE)
  cat("PASS: workflow completed; existing trial checkpoints and attempts were unchanged.\n")
  cat("Audit directory:", output_dir, "\n")
}

args <- commandArgs(trailingOnly = TRUE)
if (length(args) != 2L) stop("Usage: run_section42_server_smoke.R start|resume /absolute/output")
run_server_smoke(args[[1L]], args[[2L]])
