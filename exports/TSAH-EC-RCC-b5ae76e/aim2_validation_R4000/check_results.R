# Read-only audit of the privately supplied, completed December 7 validation.
# Uses saved task and trial records. No execution of the simulation engine.
check_results <- function(review, archive) {
  read_json <- function(name) jsonlite::read_json(file.path(review, name), simplifyVector = TRUE)
  read_csv <- function(name) read.csv(file.path(review, name), stringsAsFactors = FALSE)
  version <- jsonlite::read_json(file.path(archive, "version.json"), simplifyVector = TRUE)
  a <- version$amendment_fields
  launch <- read_json("launcher/launch_configuration.json")
  plan <- read_json("workflow/validation_plan.json")
  pre <- read_json("preflight.json")
  status <- read_json("workflow/validation_status.json")
  result <- read_json("workflow/classification.json")
  same <- function(x, y) isTRUE(all.equal(as.numeric(x), as.numeric(y), tolerance = 1e-12))
  n <- a$amended_budget$R
  stopifnot(n == 4000L, a$before_execution, a$original_budget$R == 5000L,
            launch$source_commit == version$source_commit,
            launch$selected_candidate_id == a$selected_candidate_id,
            launch$seed == a$new_seed, plan$master_seed == a$new_seed,
            pre$budget_amendment_signature == a$amendment_signature,
            pre$requested_trials == 2L*n, pre$reused_states == 0L)
  for (x in list(pre, launch, plan)) {
    stopifnot(identical(x$budget, a$amended_budget),
              identical(x$validation_plan_signature, version$validation_plan_signature))
  }
  for (x in list(status, result)) {
    stopifnot(x$mode == "formal_validation", !x$test_only, x$execution_complete,
              x$validation_id == version$validation_id,
              x$validation_plan_signature == version$validation_plan_signature,
              x$evidence_signature == a$evidence_signature,
              x$frozen_design_id == a$frozen_design_id, x$calibration_id == a$calibration_id,
              same(c(x$c0, x$c1, x$confidence), c(a$MC$c0, a$MC$c1, a$MC$confidence)),
              x$requested_trials == 2L*n, x$completed_trials == 2L*n,
              x$formal_trial_executions == 2L*n, x$failed_trials == 0, x$pending_trials == 0,
              !x$validation_data_used_for_calibration, x$classification == "passing")
  }
  requested <- read_csv("requested_tasks.csv")
  records <- read_csv("workflow/trial_records.csv")
  groups <- read_csv("workflow/summary_groups.csv")
  stopifnot(nrow(requested) == 2L*n, nrow(records) == 2L*n, !anyDuplicated(requested$task_id),
            !anyDuplicated(records$task_id), nrow(groups) == 2L, nrow(result$CP_bounds) == 2L)
  records <- records[match(requested$task_id, records$task_id), ]
  rownames(records) <- NULL
  stopifnot(identical(records[names(requested)], requested))
  with(records, stopifnot(all(phase == "validation"), all(profile_id == "formal_validation"),
       all(master_seed == a$new_seed), all(B == 1000L), all(B_boot == 1000L),
       all(validation_plan_signature == version$validation_plan_signature),
       all(validation_id == version$validation_id), all(evidence_signature == a$evidence_signature),
       all(rule_id == a$selected_candidate_id), all(frozen_design_id == a$frozen_design_id),
       all(manuscript_commit == a$manuscript_commit), all(calibration_id == a$calibration_id),
       all(status == "completed"), all(decision_status == "known"), all(!test_only),
       all(stage1_positive == (path == "stage1_early_positive")),
       all(stage2_started == (path == "stage2_completed")),
       all(stage2_positive == ifelse(stage2_started, phi2, 0)),
       all(phi_pos == stage1_positive + stage2_positive), all(phi_pos %in% 0:1),
       all(n_s == 70L), all(n_e == ifelse(stage2_started, M, 0)),
       all(n_new == n_s + n_e + n_cc), all(n_cc[!stage2_started] == 0)))
  rows <- lapply(c("H0", "H1"), function(sc) {
    d <- records[records$scenario_id == sc, ]
    g <- groups[groups$scenario_id == sc, ]
    cp <- result$CP_bounds[result$CP_bounds$scenario_id == sc, ]
    p <- sum(d$phi_pos)
    ci <- binom.test(p, n, conf.level = a$MC$confidence)$conf.int
    reference <- mean(d$n_s + 2 * ifelse(d$stage2_started, d$M, 0))
    stopifnot(nrow(d) == n, identical(sort(d$replicate_id), seq_len(n)),
              nrow(g) == 1L, nrow(cp) == 1L, g$R_requested == n, g$R_completed == n,
              g$positive_count == p, g$stage1_positive_count == sum(d$stage1_positive),
              g$stage2_positive_count == sum(d$stage2_positive),
              g$R_stage2_entered == sum(d$stage2_started), same(g$positive_probability, p/n),
              same(g$expected_total_enrollment, mean(d$n_new)), cp$positive == p,
              cp$unknown == 0L, cp$R_requested == n, same(ci, c(cp$L, cp$U)),
              if (sc == "H0") ci[2L] <= a$MC$c0 else ci[1L] >= a$MC$c1)
    data.frame(scenario = sc, trials = n, stage2_started = sum(d$stage2_started),
               early_positive = sum(d$stage1_positive), stage2_positive = sum(d$stage2_positive),
               overall_positive = p, rate = p/n, lower = ci[1L], upper = ci[2L],
               mean_new = mean(d$n_new), mean_reference = reference,
               savings = 1 - mean(d$n_new)/reference)
  })
  do.call(rbind, rows)
}

if (sys.nframe() == 0L) {
  args <- commandArgs(TRUE)
  if (length(args) != 1L) stop("Use Rscript --vanilla check_results.R REVIEW_DIRECTORY")
  file <- grep("^--file=", commandArgs(FALSE), value = TRUE)[1L]
  folder <- dirname(normalizePath(sub("^--file=", "", file), mustWork = TRUE))
  print(check_results(args[1L], folder), digits = 9, row.names = FALSE)
  cat("PASS: all requested trials match, with concordant counts, bounds and mean enrollment.\n")
}
