# Deterministic count fixtures only. R=100 is synthetic arithmetic, not trials.
source("R/load_calibration.R", local = FALSE)

# Public test helper: preparation may allocate named streams/reservoirs, but this
# fixture never calls simulate_complete_trial or any full-trial runner. Its saved
# source/search context stays unit_test/test_only and cannot become formal.
make_unit_handoff_fixture <- function(R = 100L) {
  saved <- readRDS("results/batch5_debug/20261026_batch5/search_spec.rds")
  search <- prepare_hybrid_calibration(saved$preparation, saved$base_design_spec,
    saved$scenarios, budget = list(R = as.integer(R), B = 50L, B_boot = 100L),
    master_seed = 812130L, calibration_id = "unit_count_handoff_fixture_not_trials",
    mode = "calibration_handoff_debug", prior_rng_schedule_files = character(), unit_test = TRUE,
    source_files = c(.validation_engine_source_paths(), "R/calibration/calibration_handoff.R"))
  records <- lapply(seq_along(search$batches), function(k) {
    batch <- search$batches[[k]]
    out <- .batch4_blank_records(batch)
    alt <- out$scenario_id == "H1"
    rule <- batch$target_rule
    out$status <- "completed"
    out$x <- ifelse(alt, 41L, 0L)
    out$M <- ifelse(alt, rule$mapping$M[match(41L, rule$mapping$x)], NA_integer_)
    out$n_s <- search$preparation$config$n_S
    out$n_e <- ifelse(alt, out$M, 0L)
    out$n_cc <- ifelse(alt, pmax(0L, out$M - k), 0L)
    out$n_cc_plan <- out$n_cc
    out$n_cc_final <- out$n_cc
    out$n_new <- out$n_s + out$n_e + out$n_cc
    out$stage2_started <- alt
    out$phi_pos <- as.integer(alt)
    out$phi2 <- ifelse(alt, 1L, NA_integer_)
    out$stage1_positive <- 0L
    out$stage2_positive <- as.integer(alt)
    out$path <- ifelse(alt, "stage2_completed", "stage1_futility")
    out$true_ate <- ifelse(alt, .15, 0)
    out$ci_available <- FALSE
    out$test_mode <- TRUE
    out$test_only <- TRUE
    out$decision_status <- "known"
    out$execution_origin <- "unit_count_fixture_no_trial"
    out$calibration_id <- search$calibration_id
    out
  })
  records <- do.call(rbind, records); rownames(records) <- NULL
  list(search = search, records = records, metadata = .handoff_metadata(search),
       qualification = "Hand-constructed counts; zero random complete trials.")
}

run_calibration_handoff_tests <- function() {
  checks <- 0L
  check <- function(ok, label) {
    checks <<- checks + 1L
    if (!isTRUE(ok)) stop("Calibration-handoff check failed: ", label, call. = FALSE)
  }
  rejects <- function(expr) inherits(tryCatch({ force(expr); NULL }, error = identity), "error")
  fixture <- make_unit_handoff_fixture()
  search <- fixture$search; records <- fixture$records
  # Trap the actual full-trial kernel while exercising all evidence paths.
  original <- simulate_complete_trial
  calls <- 0L
  assign("simulate_complete_trial", function(...) { calls <<- calls + 1L; stop("No random trial authorized in count tests") },
         envir = .GlobalEnv)
  on.exit(assign("simulate_complete_trial", original, envir = .GlobalEnv), add = TRUE)
  core <- .calibration_handoff_selection_core(records, fixture$metadata, TRUE)
  check(all(core$assessment$meets_MC), "natural R100 endpoint bounds pass unchanged conditions")
  check(all(core$assessment$U0 <= .05 & core$assessment$L1 >= .80), "both CP acceptance bounds")
  check(all(core$assessment$R0 == 100L & core$assessment$R1 == 100L), "every requested fixture row remains")
  check(!is.null(core$selection$selected_candidate_id), "pure core selects one arithmetic winner")
  check(core$selection$test_only && core$selection$calibration_status == "not_calibrated",
        "pure arithmetic never produces a certificate")
  evidence <- make_calibration_evidence(search, records, TRUE)
  adapted <- adapt_calibration_evidence(evidence)
  frozen <- freeze_calibration_winner(evidence)
  check(!is.null(evidence$selected_candidate_id), "producer computes winner rather than accepts an ID")
  check(evidence$test_only && evidence$mode == "calibration_handoff_debug" &&
        evidence$calibration_status == "not_calibrated", "unit evidence has permanent debug provenance")
  check(!adapted$ready && adapted$status == "not_ready_debug_only_calibration_source",
        "successful adapter structure is not formal readiness")
  check(identical(adapted$selection, evidence$selection), "adapter independently reproduces selection")
  check(identical(frozen, adapted$frozen_design), "freezer uses adapter winner")
  check(frozen$test_only && frozen$not_calibrated && frozen$mode == "validation_handoff_debug",
        "frozen successful unit path remains debug")
  check(frozen$implementation_spec$B == 50L && frozen$implementation_spec$B_boot == 100L,
        "actual search computational budgets frozen")
  check(frozen$target_rule$calibration_status == "not_calibrated", "inner planning mapping not restamped")
  check(identical(frozen$target_rule,
        search$preparation$candidates[[evidence$selected_candidate_id]]$target_rule), "complete exact mapping copied")
  check(identical(frozen$design_spec$planning_config, frozen$target_rule$config), "downstream design uses winner config")
  check(identical(frozen$scenario_specs, search$scenarios), "both scenario truths frozen")
  check(frozen$formal_validation_status == "not_performed", "calibration winner not pre-validated")
  check(!any(c("records", "streams", "shared_reservoirs", "batches") %in% names(frozen)), "bundle carries rules not patients")
  check(calls == 0L, "evidence/adapter/freeze do not run a complete random trial")

  check(rejects(make_calibration_evidence(search, records, TRUE, mode = "formal_calibration")), "mode override rejected")
  check(rejects(make_calibration_evidence(search, records[-1L, ], TRUE)), "missing requested row rejected")
  duplicate <- rbind(records, records[1L, ])
  check(rejects(make_calibration_evidence(search, duplicate, TRUE)), "duplicate task rejected")
  for (field in c("candidate_id", "rule_id", "search_signature", "profile_id", "phase")) {
    changed <- records; changed[[field]][1L] <- "changed"
    check(rejects(make_calibration_evidence(search, changed, TRUE)), paste("changed identity", field))
  }
  changed <- records; changed$B_boot[1L] <- 101L
  check(rejects(make_calibration_evidence(search, changed, TRUE)), "record budget mismatch rejected")
  changed <- records; changed$n_new[1L] <- changed$n_new[1L] + 1L
  check(rejects(make_calibration_evidence(search, changed, TRUE)), "new enrollment cannot be falsified independently")
  changed <- records; changed$x[1L] <- 45L
  check(rejects(make_calibration_evidence(search, changed, TRUE)), "gate and decision mismatch rejected")
  changed <- records; ix <- which(changed$scenario_id == "H1")[1L]; changed$M[ix] <- 200L
  check(rejects(make_calibration_evidence(search, changed, TRUE)), "mapping lookup mismatch rejected")
  check(rejects(make_calibration_evidence(search, records, NA)), "completion flag cannot be missing")
  check(rejects(adapt_calibration_evidence(evidence, verify_sources = NA)), "source check flag explicit")

  reseal <- function(x) { x$integrity_signature <- .simulation_signature(
    x[setdiff(names(x), "integrity_signature")]); x }
  for (field in c("selected_candidate_id", "calibration_status", "mode", "calibration_id")) {
    changed <- evidence; changed[[field]] <- "manual_claim"
    check(rejects(adapt_calibration_evidence(changed)), paste("unsealed claim rejected", field))
    check(rejects(adapt_calibration_evidence(reseal(changed))), paste("re-signed claim fails recomputation", field))
  }
  changed <- evidence; changed$test_only <- FALSE
  check(rejects(adapt_calibration_evidence(reseal(changed))), "re-signing cannot promote fixture")
  changed <- evidence; changed$candidate_assessments$U0[1L] <- 0
  check(rejects(adapt_calibration_evidence(reseal(changed))), "adapter independently checks CP bounds")
  changed <- evidence; changed$ranking <- changed$ranking[rev(seq_len(nrow(changed$ranking))), , drop = FALSE]
  check(rejects(adapt_calibration_evidence(reseal(changed))), "adapter independently checks complete ranking")
  changed <- evidence; changed$selection_provenance$prespecified_budget$R <- 2000L
  check(rejects(adapt_calibration_evidence(reseal(changed))), "provenance budget cannot be rewritten")
  changed <- evidence; changed$requested_trial_records$phi_pos[1L] <- 1L
  check(rejects(adapt_calibration_evidence(reseal(changed))), "raw decisions must agree with gate")

  partial <- records
  fields <- c("phi_pos", "phi2", "stage1_positive", "stage2_positive", "n_new")
  partial$status[1L] <- "failed"
  for (field in fields) partial[[field]][1L] <- NA_real_
  incomplete <- make_calibration_evidence(search, partial, FALSE)
  check(is.null(incomplete$selected_candidate_id) && !incomplete$search_complete,
        "partial execution cannot select a winner")
  check(is.null(freeze_calibration_winner(incomplete)) && !adapt_calibration_evidence(incomplete)$ready,
        "no frozen winner from partial execution")
  check(incomplete$candidate_assessments$u0[1L] == 1L &&
        incomplete$candidate_assessments$R0[1L] == 100L, "failed decision retains requested denominator")
  check(is.null(make_calibration_evidence(search, records, FALSE)$selected_candidate_id),
        "producer respects declared unfinished search even when rows completed")

  # Tie-break checks use the same pure arithmetic as the production producer.
  meta <- fixture$metadata
  tie_records <- records
  tie_records$n_new[tie_records$scenario_id == "H1"] <- 300
  tie <- .calibration_handoff_selection_core(tie_records, meta, TRUE)
  expected <- meta$candidate_id[order(meta$max_M, meta$mean_M, meta$eta, meta$theta_U)][1L]
  check(tie$selection$selected_candidate_id == expected, "prespecified M and thresholds resolve enrollment tie")
  check(identical(.calibration_handoff_selection_core(tie_records[nrow(tie_records):1L, ],
        meta[nrow(meta):1L, ], TRUE)$selection$selected_candidate_id, expected),
        "input order does not resolve ties")
  check(rejects(adapt_calibration_evidence(list(calibrated = TRUE, selected_candidate_id = "A"))),
        "asserted statuses cannot substitute for evidence")
  check(calls == 0L, "all unit checks use zero random trials")
  cat("Calibration handoff:", checks, "checks passed; synthetic records only, zero random trials.\n")
  invisible(checks)
}

if (sys.nframe() == 0L) run_calibration_handoff_tests()
