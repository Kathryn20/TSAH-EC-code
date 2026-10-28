# Hand-constructed decision/enrollment fixtures only. Counts R=2000 below are
# arithmetic inputs, not simulated trials or formal calibration evidence.
source("R/simulation/simulation_summary.R")
source("R/calibration/calibration_selection.R")

run_calibration_selection_tests <- function() {
  checks <- 0L
  check <- function(ok, name) {
    checks <<- checks + 1L
    if (!isTRUE(ok)) stop("Calibration selection check failed: ", name, call. = FALSE)
  }
  rejects <- function(expr) inherits(tryCatch({force(expr); NULL}, error = identity), "error")
  near <- function(x, y) isTRUE(all.equal(x, y, tolerance = 1e-12))
  zero <- cp_program_bounds(0L, 0L, 20L)
  check(zero$L == 0 && near(zero$U, 1 - .025^(1 / 20)), "zero-success CP endpoint independent closed form")
  check(zero$U > .05 && zero$U > .168 && zero$U < .169,
        "R20 cannot meet null MC criterion even with zero positives")
  all <- cp_program_bounds(20L, 0L, 20L)
  check(all$U == 1 && near(all$L, .025^(1 / 20)), "all-success endpoint")
  mixed <- cp_program_bounds(7L, 2L, 20L)
  check(is.na(mixed$point) && mixed$lower_probability == 7/20 && mixed$upper_probability == 9/20,
        "unknown decisions retain requested denominator")
  check(near(mixed$L, stats::binom.test(7L, 20L)$conf.int[1L]) &&
        near(mixed$U, stats::binom.test(9L, 20L)$conf.int[2L]),
        "CP endpoints independently agree with binom.test")
  check(cp_program_bounds(0L, 20L, 20L)$L == 0 && cp_program_bounds(0L, 20L, 20L)$U == 1,
        "all-unknown decisions cover full unit interval")
  for (bad in list(-1, 1.5, NA_real_, Inf, "1", TRUE, 1+0i)) {
    check(rejects(cp_program_bounds(bad, 0L, 20L)), "malformed positive count rejected")
  }
  check(rejects(cp_program_bounds(0L, -1L, 20L)), "negative unknown count rejected")
  check(rejects(cp_program_bounds(1L, 20L, 20L)), "r+u cannot exceed R")
  check(rejects(cp_program_bounds(0L, 0L, 0L)), "empty denominator rejected")
  check(rejects(cp_program_bounds(0L, 0L, 20L, confidence=1)), "closed confidence endpoint rejected")

  metadata <- data.frame(candidate_id = c("A", "B"), rule_id = c("rule_A", "rule_B"),
    eta = c(.93, .95), theta_U = c(.35, .45), max_M = c(200, 200),
    mean_M = c(140, 140), stringsAsFactors = FALSE)
  make_records <- function(meta = metadata, R = 2000L, r0 = 0L, r1 = 1800L,
                           enrollment = c(270, 280)) {
    result <- lapply(seq_len(nrow(meta)), function(i) {
      out <- lapply(c("H0", "H1"), function(scenario) {
        positives <- if (scenario == "H0") r0 else r1
        decision <- c(rep(1L, positives), rep(0L, R-positives))
        data.frame(task_id = paste(meta$candidate_id[i], scenario, seq_len(R), sep="__"),
          phase = "calibration_debug", profile_id = "synthetic_count_fixture",
          candidate_id = meta$candidate_id[i], rule_id = meta$rule_id[i],
          scenario_id = scenario, replicate_id = seq_len(R), status = "completed",
          path = "stage2_completed", stage2_started = TRUE, phi_pos = decision,
          phi2 = decision, stage1_positive = 0L, stage2_positive = decision,
          n_new = if (scenario == "H1") enrollment[i] else 270,
          true_ate = if (scenario == "H1") .15 else 0,
          ci_available = FALSE, stringsAsFactors = FALSE)
      })
      do.call(rbind, out)
    })
    out <- do.call(rbind, result); rownames(out) <- NULL; out
  }
  records <- make_records()
  assessed <- assess_hybrid_candidates(records, metadata)
  check(nrow(assessed) == 2L && all(assessed$R0 == 2000L) && all(assessed$R1 == 2000L),
        "both reference scenarios use all requested count-fixture rows")
  check(all(assessed$meets_null_MC) && all(assessed$meets_alt_MC) && all(assessed$eligible_for_ranking),
        "synthetic sufficient counts exercise passing conditions")
  check(identical(assessed$expected_enrollment_h1, c(270, 280)) &&
        all(assessed$expected_enrollment_mcse_h1 == 0), "H1 actual enrollment and MCSE reused")
  selected <- select_hybrid_rule(assessed)
  check(selected$status == "debug_rule_selected" && selected$selected_candidate_id == "A" &&
        identical(selected$ranking$candidate_id, c("A", "B")), "lowest enrollment selected")
  check(selected$test_only && selected$not_calibrated && selected$calibration_status == "not_calibrated" &&
        selected$validation_status == "not_performed", "successful arithmetic fixture is no design certificate")
  reverse <- assessed[2:1, ]; rownames(reverse) <- NULL
  check(identical(select_hybrid_rule(reverse)$selected_candidate_id, "A"), "input order never resolves a specified tie")

  # Direct changes here are explicitly synthetic aggregate fixtures. Counts and
  # CP bounds remain intact; only prespecified ranking inputs are varied.
  tied <- assessed
  tied$expected_enrollment_h1 <- 270
  tied$eta <- c(.95, .93)
  tied$theta_U <- c(.45, .35)
  tied$max_M <- c(200, 190)
  check(select_hybrid_rule(tied)$selected_candidate_id == "B", "maximum M resolves earlier ties")
  tied$max_M <- 200
  tied$mean_M <- c(140, 135)
  check(select_hybrid_rule(tied)$selected_candidate_id == "B", "mean M including zeros resolves tie")
  tied$mean_M <- 140
  check(select_hybrid_rule(tied)$selected_candidate_id == "B", "ascending eta resolves tie")
  tied$eta <- .93
  check(select_hybrid_rule(tied)$selected_candidate_id == "B", "ascending theta_U resolves final tie")

  # Alternative positive counts differ while enrollment and later tie-breaks
  # favor A. B must win because its conservative probability is higher.
  alt_records <- records
  b <- alt_records$candidate_id == "B" & alt_records$scenario_id == "H1"
  new_decision <- c(rep(1L, 1850L), rep(0L, 150L))
  for (field in c("phi_pos", "phi2", "stage2_positive")) alt_records[[field]][b] <- new_decision
  alt_records$n_new[alt_records$scenario_id == "H1"] <- 270
  alt_assessed <- assess_hybrid_candidates(alt_records, metadata)
  check(select_hybrid_rule(alt_assessed)$selected_candidate_id == "B", "higher alternative probability precedes M and thresholds")
  # Mean changes far below two decimal places are retained in selection.
  precise <- tied
  precise$expected_enrollment_h1 <- c(270.00001, 270.00002)
  check(select_hybrid_rule(precise)$selected_candidate_id == "A", "unrounded enrollment outranks threshold ties")

  unknown_enrollment <- assessed
  unknown_enrollment$expected_enrollment_h1[1L] <- NA_real_
  unknown_enrollment$expected_enrollment_mcse_h1[1L] <- NA_real_
  unknown_enrollment$enrollment_known_h1[1L] <- 1999L
  unknown_enrollment$enrollment_unknown_h1[1L] <- 1L
  unknown_enrollment$enrollment_evaluable_h1[1L] <- FALSE
  unknown_enrollment$eligible_for_ranking[1L] <- FALSE
  check(select_hybrid_rule(unknown_enrollment)$selected_candidate_id == "B", "unknown enrollment is never silently dropped for ranking")

  partial_records <- records
  i <- which(partial_records$candidate_id == "A" & partial_records$scenario_id == "H1")[1L]
  partial_records$status[i] <- "failed"
  for (field in c("phi_pos", "phi2", "stage1_positive", "stage2_positive", "n_new")) {
    partial_records[[field]][i] <- NA_real_
  }
  partial <- assess_hybrid_candidates(partial_records, metadata)
  check(!any(partial$search_complete) && partial$u1[1L] == 1L &&
        partial$pi1_lower[1L] == 1799/2000 && partial$pi1_upper[1L] == 1800/2000,
        "partial search retains unknown decision and conservative bounds")
  check(select_hybrid_rule(partial)$status == "incomplete_debug_search" &&
        is.null(select_hybrid_rule(partial)$selected_candidate_id), "no winner from incomplete execution")
  check(select_hybrid_rule(assessed, search_complete = FALSE)$status == "incomplete_debug_search",
        "explicit incomplete controller state blocks selection")

  small <- assess_hybrid_candidates(make_records(R=20L,r1=20L), metadata)
  no_rule <- select_hybrid_rule(small)
  check(!any(small$meets_null_MC) && no_rule$status == "no_candidate_met_debug_MC_criterion" &&
        is.null(no_rule$selected_candidate_id) && nrow(no_rule$ranking) == 0L,
        "real debug budget never invents a passing null rule")
  check(grepl("not a rejection", no_rule$interpretation), "empty debug outcome is scientifically bounded")

  # Verify inclusive MC comparisons at exact computed boundaries.
  at_boundary <- assess_hybrid_candidates(records, metadata,
    c0 = assessed$U0[1L], c1 = assessed$L1[1L])
  check(all(at_boundary$meets_MC), "MC threshold equality is accepted exactly")
  beyond <- assess_hybrid_candidates(records, metadata,
    c0 = assessed$U0[1L] - 1e-12, c1 = assessed$L1[1L] + 1e-12)
  check(!any(beyond$meets_null_MC) && !any(beyond$meets_alt_MC), "MC bounds cannot be replaced by favorable point estimates")

  wrong <- assessed; wrong$U0[1L] <- 0
  check(rejects(select_hybrid_rule(wrong)), "inconsistent CP projection rejected")
  wrong <- assessed; wrong$eligible_for_ranking[1L] <- FALSE
  check(rejects(select_hybrid_rule(wrong)), "eligibility cannot be changed independently of counts")
  wrong <- records; wrong$task_id[2L] <- wrong$task_id[1L]
  check(rejects(assess_hybrid_candidates(wrong, metadata)), "duplicate task identity rejected")
  wrong <- records; wrong$replicate_id[2L] <- wrong$replicate_id[1L]
  check(rejects(assess_hybrid_candidates(wrong, metadata)), "duplicate replicate with another task ID rejected")
  wrong <- records; wrong$rule_id[1L] <- "foreign"
  check(rejects(assess_hybrid_candidates(wrong, metadata)), "records bind exact frozen rule ID")
  wrong <- records[!(records$candidate_id == "A" & records$scenario_id == "H0"), ]
  check(rejects(assess_hybrid_candidates(wrong, metadata)), "missing scenario cannot be treated as zero positives")
  wrong <- records; wrong$profile_id[1L] <- "another_budget"
  check(rejects(assess_hybrid_candidates(wrong, metadata)), "multiple profiles cannot be pooled")
  wrong <- metadata; wrong$mean_M[1L] <- 201
  check(rejects(assess_hybrid_candidates(records, wrong)), "mean M cannot exceed maximum")
  check(rejects(assess_hybrid_candidates(records, metadata, c0=NA_real_)), "missing condition rejected")
  check(rejects(select_hybrid_rule(assessed, mode="formal_calibration")), "debug selector cannot certify a formal run")
  check(rejects(select_hybrid_rule(assessed, search_complete=NA)), "missing execution state rejected")
  cat("Calibration-selection checks passed:", checks, "; synthetic arithmetic fixtures only, no trials run.\n")
  invisible(checks)
}

if (sys.nframe() == 0L) run_calibration_selection_tests()
