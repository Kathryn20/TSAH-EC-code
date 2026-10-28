# Pure constructed counts/records only. R values below are arithmetic
# denominators, never generated patients, Monte Carlo runs or calibration proof.
source("R/simulation/simulation_summary.R")
source("R/calibration/calibration_selection.R")
source("R/validation/validation_assessment.R")

run_validation_assessment_tests <- function() {
  checks <- 0L
  check <- function(x, label) {
    checks <<- checks + 1L
    if (!isTRUE(x)) stop("Validation assessment check failed: ", label, call. = FALSE)
  }
  rejects <- function(expr) inherits(tryCatch({force(expr); NULL}, error = identity), "error")
  near <- function(x, y) isTRUE(all.equal(x, y, tolerance = 1e-12))
  count <- function(r, R = 100L, u = 0L) list(r = r, u = u, R = R)
  passing <- classify_validation_counts(count(0L), count(95L))
  check(passing$classification == "passing" && passing$execution_complete,
        "synthetic sufficient counts exercise passing")
  check(passing$formal_validation_status == "not_validated" &&
        passing$authority == "count_arithmetic_only", "arithmetic passing is no formal certificate")
  check(classify_validation_counts(count(20L), count(95L))$classification == "failing",
        "null lower bound above target fails")
  check(classify_validation_counts(count(0L), count(50L))$classification == "failing",
        "alternative upper bound below target fails")
  small <- classify_validation_counts(count(0L, 20L), count(20L, 20L))
  check(small$classification == "inconclusive" && small$CP_bounds$U[1L] > .168,
        "R20 cannot pass even if null has zero positives")
  all_unknown <- classify_validation_counts(count(0L, 20L, 20L), count(0L, 20L, 20L))
  check(all_unknown$classification == "inconclusive" &&
        all(all_unknown$CP_bounds$L == 0) && all(all_unknown$CP_bounds$U == 1),
        "unknown endpoints retain full unit interval")
  check(is.na(all_unknown$CP_bounds$point_probability[1L]) &&
        all_unknown$CP_bounds$lower_probability[1L] == 0 &&
        all_unknown$CP_bounds$upper_probability[1L] == 1,
        "unknown decisions not dropped or recoded zero")
  b0 <- cp_program_bounds(0L, 0L, 100L); b1 <- cp_program_bounds(95L, 0L, 100L)
  check(classify_validation_counts(count(0L), count(95L), c0 = b0$U, c1 = b1$L)$classification == "passing",
        "passing comparisons include exact endpoints")
  b0fail <- cp_program_bounds(20L, 0L, 100L)
  check(classify_validation_counts(count(20L), count(95L), c0 = b0fail$L)$classification == "inconclusive",
        "null failure comparison is strict")
  b1fail <- cp_program_bounds(50L, 0L, 100L)
  check(classify_validation_counts(count(0L), count(50L), c1 = b1fail$U)$classification == "inconclusive",
        "alternative failure comparison is strict")
  check(near(passing$CP_bounds$L[2L], stats::binom.test(95L,100L)$conf.int[1L]) &&
        near(passing$CP_bounds$U[1L], stats::binom.test(0L,100L)$conf.int[2L]),
        "bounds independently match binom.test")
  partial <- classify_validation_counts(count(0L), count(95L), execution_complete = FALSE)
  check(partial$classification == "incomplete_execution" &&
        partial$diagnostic_statistical_classification == "passing",
        "execution incompleteness overrides favorable arithmetic")
  mixed <- classify_validation_counts(count(0L,100L,1L),count(90L,100L,5L))
  check(mixed$CP_bounds$unknown[1L] == 1 && mixed$CP_bounds$unknown[2L] == 5 &&
        mixed$CP_bounds$R_requested[1L] == 100 && mixed$CP_bounds$upper_probability[2L] == .95,
        "uncertainty uses r plus unknown with requested denominator")
  for (x in list(count(-1),count(1.5),count(Inf),count(0L,0L),count(99L,100L,2L),
                 list(r=0L,u=0L),data.frame(r=0L,u=0L,R=100L))) {
    check(rejects(classify_validation_counts(x,count(95L))), "invalid count input rejected")
  }
  check(rejects(classify_validation_counts(count(0L),count(95L),confidence=1)), "invalid confidence rejected")
  check(rejects(classify_validation_counts(count(0L),count(95L),c0=NA_real_)), "missing target rejected")
  check(rejects(classify_validation_counts(count(0L),count(95L),execution_complete=NA)), "missing execution flag rejected")

  make_records <- function(R = 100L, r0 = 0L, r1 = 95L) {
    rows <- lapply(c("H0","H1"), function(scenario) {
      positives <- if (scenario == "H0") r0 else r1
      decision <- c(rep(1L,positives),rep(0L,R-positives))
      data.frame(task_id = paste("validation_fixture",scenario,seq_len(R),sep="__"),
        phase = "validation_debug", scenario_id = scenario, profile_id = "synthetic_counts_only",
        replicate_id = seq_len(R), frozen_design_id = "frozen_fixture_A",
        validation_id = "validation_fixture_A", rule_id = "mapping_fixture_A",
        status = "completed", path = "stage2_completed", stage2_started = TRUE,
        phi_pos = decision, phi2 = decision, stage1_positive = 0L, stage2_positive = decision,
        n_s = 68L, n_e = 140L, n_cc = 50L, n_new = 258L, n_cc_plan = 50L,
        n_cc_final = 50L, n_locked_ec = 100L, M = 140L,
        estimate = NA_real_, se = NA_real_, ci_lower = NA_real_, ci_upper = NA_real_,
        true_ate = if (scenario == "H1") .15 else 0, ci_available = FALSE,
        ess_plan = 0, ess_op = NA_real_, ess_final = NA_real_, ec_eligible = TRUE,
        analysis_status = "synthetic_fixture", fallback_reason = NA_character_,
        test_only = TRUE, stringsAsFactors = FALSE)
    })
    out <- do.call(rbind,rows); rownames(out) <- NULL; out
  }
  records <- make_records()
  assessed <- classify_validation_records(records,expected_R=100L)
  check(assessed$debug_classification == "passing" && assessed$execution_complete,
        "constructed records exercise debug passing")
  check(assessed$formal_validation_status == "not_validated" && assessed$test_only &&
        assessed$validation_status == "not_performed" && assessed$calibration_status == "not_calibrated",
        "debug passing cannot upgrade formal statuses")
  check(identical(assessed$scenario_summaries$scenario_id,c("H0","H1")) &&
        all(assessed$scenario_summaries$R_requested == 100L) && assessed$requested_trials == 200L,
        "one row per requested fixed-rule scenario")
  check(setequal(names(assessed$summary_tables),c("groups","paths","statuses","analysis_statuses","fallbacks","ess")),
        "existing summary tables reused without new inference implementation")
  check(classify_validation_records(make_records(R=20L,r1=20L))$debug_classification == "inconclusive",
        "R20 task-record path retains expected inconclusive classification")

  stops <- records
  for (i in c(1L,2L,101L)) {
    pos <- as.integer(i == 101L)
    stops$path[i] <- if (i==1L) "stage1_futility" else if (i==2L) "continuation_M0" else "stage1_early_positive"
    stops$stage2_started[i] <- FALSE
    stops$phi2[i] <- NA_real_; stops$phi_pos[i] <- pos
    stops$stage1_positive[i] <- pos; stops$stage2_positive[i] <- 0L
    stops$n_e[i] <- stops$n_cc[i] <- stops$n_cc_final[i] <- stops$n_locked_ec[i] <- 0L
    stops$n_cc_plan[i] <- NA_real_; stops$n_new[i] <- 68L
    stops$M[i] <- if (i==2L) 0L else NA_real_
    stops$ess_plan[i] <- stops$ess_op[i] <- stops$ess_final[i] <- NA_real_
    stops$analysis_status[i] <- "not_run"
  }
  a <- classify_validation_records(stops)
  check(all(a$CP_bounds$unknown == 0) && a$CP_bounds$positive[2L] == 95L,
        "early stop phi2 NA is not an unknown program decision")
  check(identical(a$scenario_summaries$R_stage2_entered,c(98L,99L)),
        "Stage 2 availability denominator excludes genuine not-run paths")
  check(a$summary_tables$ess$n_actual_zero[a$summary_tables$ess$scenario_id=="H0" &
        a$summary_tables$ess$metric=="ess_plan"] == 98L,
        "measured empty ESS zero retained separately from unavailable and not-run")
  ci <- stops
  i <- 103L; ci$ci_available[i] <- TRUE; ci$ci_lower[i] <- .1; ci$ci_upper[i] <- .2
  ci$estimate[i] <- .16; ci$se[i] <- .03
  a <- classify_validation_records(ci)
  h1 <- a$scenario_summaries[a$scenario_summaries$scenario_id=="H1",]
  check(h1$N_CI == 1L && near(h1$ci_availability_among_known_stage2,1/99) &&
        h1$coverage_given_available_CI == 1, "interval availability and conditional coverage keep explicit denominators")

  failed <- records; i <- 102L; failed$status[i] <- "failed"
  for (field in c("phi_pos","phi2","stage1_positive","stage2_positive","n_new")) failed[[field]][i] <- NA_real_
  p <- classify_validation_records(failed)
  check(p$debug_classification == "incomplete_execution" && !p$execution_complete &&
        p$failed_trials == 1L && p$counts$H1$u == 1L,
        "failed execution retains unknown decision and cannot become statistical failing")
  pending <- failed; pending$status[i] <- "not_started"
  p <- classify_validation_records(pending)
  check(p$pending_trials == 1L && p$counts$H1$R == 100L,
        "not-started requests remain in full denominator")
  check(classify_validation_records(records,execution_complete=FALSE)$debug_classification == "incomplete_execution",
        "controller incomplete flag overrides all-completed row labels")
  terminal <- records; terminal$analysis_status[i] <- "cc_only_inference_failure"
  terminal$phi_pos[i] <- terminal$phi2[i] <- terminal$stage2_positive[i] <- 0L
  p <- classify_validation_records(terminal)
  check(p$execution_complete && p$counts$H1$u == 0L && p$counts$H1$r == 94L,
        "prespecified terminal fallback is known zero, not engineering failure")

  bad <- records; bad$frozen_design_id[1L] <- "other"
  check(rejects(classify_validation_records(bad)), "mixed frozen designs rejected")
  bad <- records; bad$validation_id[1L] <- "other"
  check(rejects(classify_validation_records(bad)), "mixed validation runs rejected")
  bad <- records; bad$rule_id[1L] <- "other"
  check(rejects(classify_validation_records(bad)), "mixed mapping IDs rejected")
  bad <- records; bad$phase[1L] <- "calibration_debug"
  check(rejects(classify_validation_records(bad)), "mixed phases rejected")
  bad <- records; bad$profile_id[1L] <- "other"
  check(rejects(classify_validation_records(bad)), "mixed budgets not pooled")
  bad <- records; bad$task_id[2L] <- bad$task_id[1L]
  check(rejects(classify_validation_records(bad)), "duplicate task identity rejected")
  bad <- records; bad$replicate_id[2L] <- bad$replicate_id[1L]
  check(rejects(classify_validation_records(bad)), "duplicate scenario/replicate rejected")
  check(rejects(classify_validation_records(records[records$scenario_id=="H0",])), "missing reference scenario rejected")
  check(rejects(classify_validation_records(records[-100L,])), "missing requested row rejected")
  check(rejects(classify_validation_records(records[!records$replicate_id%in%100L,],expected_R=100L)),
        "planned R catches symmetric deletion of last requested replicate")
  check(rejects(classify_validation_records(records,expected_R=20L)), "wrong planned budget rejected")
  bad <- records; bad$phi_pos[1L] <- 1.5
  check(rejects(classify_validation_records(bad)), "nonbinary decisions rejected")
  bad <- records; bad$test_only[1L] <- FALSE
  check(rejects(classify_validation_records(bad)), "debug row cannot be relabelled formal")
  check(rejects(classify_validation_records(records,mode="formal_validation")), "formal mode not implied by count classification")
  check(rejects(classify_validation_records(records,execution_complete=NA)), "missing completion state rejected")

  set.seed(9201L); before <- .Random.seed; kind <- RNGkind()
  classify_validation_records(records)
  check(identical(before,.Random.seed) && identical(kind,RNGkind()), "assessment uses no RNG or data generation")
  cat("Validation-assessment checks passed:",checks,"; constructed arithmetic records only.\n")
  invisible(checks)
}

if (sys.nframe() == 0L) run_validation_assessment_tests()
