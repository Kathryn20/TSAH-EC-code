# Pure audit-contract fixtures: no RNG, patient generation, trial or bootstrap.
# Numerical integration/planning below is deterministic and never calibration.
source("R/load_simulation.R")

run_trial_audit_semantics_tests <- function() {
  checks <- 0L
  check <- function(ok, label) {
    if (!isTRUE(ok)) stop("Trial audit semantic check failed: ", label, call. = FALSE)
    checks <<- checks + 1L
  }
  rejects <- function(value, label) {
    error <- tryCatch(.validate_complete_audit_result(value), error = identity)
    check(inherits(error, "error") && !inherits(error, "tsah_numerical_failure"), label)
  }
  had_seed <- exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)
  before_seed <- if (had_seed) get(".Random.seed", envir = .GlobalEnv) else NULL
  before_kind <- RNGkind()
  commit <- "386214537f8dac33967dbc7576053ab533f0e262"
  raw <- build_design_target_map(5L, 1L, 4L, c(1, 1), c(9, 11), .80, .10, .35, 8L)
  rule <- freeze_target_map(raw, commit, "unit-only-audit-semantics-genuine-tiny-map")
  check(identical(rule$mapping$M, c(0L, 8L)), "genuine tiny map retains M0/active paths")
  design <- list(planning_config = rule$config, manuscript_commit = commit,
    kappa = .5, rho_min = .25, alpha_star = .05, xi = .5,
    source_model = "six_main_effects", cc_cap_rule = "M", test_only = TRUE)
  scenario <- prepare_simulation_scenario("H1", n_H = 2L)
  run <- list(seed = 17L, B = 2L, B_boot = 2L,
    mode = "single_complete_trial_debug", test_only = TRUE,
    fixture_qualification = "constructed audit-unit objects; no random trial executed")
  baselines <- function(n, prefix) {
    i <- seq_len(n)
    data.frame(id = paste0(prefix, i), X1 = as.numeric(i %% 2L),
      X2 = as.numeric(i %% 3L == 0L), X3 = as.numeric(i %% 2L == 0L),
      X4 = -5 + i / 100, X5 = i / 100, X6 = -i / 100,
      stringsAsFactors = FALSE)
  }
  fixture <- function(x) {
    stage1 <- baselines(5L, "S1_unit_")
    stage1$Y <- c(rep(1L, x), rep(0L, 5L - x))
    stage1$response_probability <- rep(.6, 5L)
    gate <- stage1_gate(x, 5L, 1L, 4L)
    target <- if (gate$is_continuation) query_target_size(rule, x, rule$config, commit) else NULL
    started <- !is.null(target) && target$M > 0L
    data <- list(stage1 = stage1, historical = NULL, trial_candidates = NULL, truth = scenario$truth)
    plan <- implementation <- outcomes <- analysis <- NULL
    if (started) {
      trial <- baselines(14L, "T_unit_")
      trial$arm <- c(rep("E", 8L), rep("CC", 6L))
      locked <- baselines(2L, "H_unit_")
      data$historical <- locked
      data$trial_candidates <- baselines(16L, "T_unit_")
      plan <- list(n_cc_plan = 4L, planning_ess = 4)
      implementation <- list(trial = trial, locked_ec = locked, ec_eligible = TRUE,
        operation = list(n_cc_final = 6L, ess = 2), allocation = list())
      observed <- trial; observed$Y <- rep(c(0L, 1L), 7L)
      historical <- locked; historical$Y <- c(0L, 1L)
      outcomes <- list(trial = observed, historical = historical)
      analysis <- list(phi2 = 0L, estimate = 0, se = .1,
        ci_lower = -.1645, ci_upper = .1645, p_one_sided = .5,
        analysis_status = "hybrid", ess_final = 2, ci_available = TRUE,
        fallback_reason = NA_character_, locked_ids = locked$id)
    }
    context <- list(gate = gate, target = target, analysis = analysis, data = data,
      outcomes = outcomes, plan = plan, implementation = implementation,
      stage1_fixture_used = TRUE)
    list(run_type = "single_complete_trial_debug", run_status = "completed",
      design_spec = design, scenario_spec = scenario, run_spec = run,
      target_rule = rule,
      streams = list(qualification = "unit fixture: no stream allocated or consumed"),
      data = data, gate = gate, target = target, plan = plan,
      implementation = implementation, outcomes = outcomes, analysis = analysis,
      record = complete_trial_record(context, design, scenario, run, rule, TRUE),
      audit = list(config = list(test_only = TRUE), events = list()),
      timings = c(unit_fixture = 0), test_mode = TRUE)
  }
  values <- lapply(c(1L, 4L, 2L, 3L), fixture)
  names(values) <- c("futility", "early_positive", "M0", "active")
  for (name in names(values)) {
    value <- values[[name]]
    before <- serialize(value, NULL, version = 3L)
    check(identical(.validate_complete_audit_result(value), 5L), paste("accept", name))
    check(identical(serialize(value, NULL, version = 3L), before), paste("do not mutate", name))
  }
  bad <- values$active; bad$gate$decision <- "futility"
  rejects(bad, "gate cannot contradict actual Y")
  bad <- values$active; bad$gate$x <- 2L
  rejects(bad, "gate x bound to actual responses")
  bad <- values$active; bad$target$M <- 7L; bad$record$M <- 7L; bad$record$n_e <- 7L
  rejects(bad, "coherent-looking alternate M is not the frozen lookup")
  bad <- values$active; bad$record$M <- 7L
  rejects(bad, "record M bound to canonical target")
  bad <- values$M0; bad$target <- NULL
  rejects(bad, "continuation retains canonical lookup even at M0")
  bad <- values$futility; bad$target <- values$active$target
  rejects(bad, "early stop cannot retain an illicit target lookup")
  bad <- values$active; bad$target$PreP_at_M <- .999
  rejects(bad, "lookup probability/provenance cannot be substituted")
  bad <- values$active; bad$record$path <- "continuation_M0"
  rejects(bad, "record path is derived, not asserted")
  bad <- values$early_positive; bad$record$stage1_positive <- 0L
  rejects(bad, "early-positive flag bound to gate")
  bad <- values$active; bad$record$stage2_positive <- 1L
  rejects(bad, "comparative flag bound to phi2")
  bad <- values$active; bad$record$stage2_started <- FALSE
  rejects(bad, "Stage2-started flag bound to gate and M")
  bad <- values$M0; bad$record$phi_pos <- 1L
  rejects(bad, "M0 cannot become a positive program decision")
  bad <- values$active; bad$record$target_status <- "not_queried"
  rejects(bad, "target status bound to lookup")
  bad <- values$active; bad$record$rule_id <- "manual-rule"
  rejects(bad, "record rule provenance must agree")
  bad <- values$active; bad$design_spec$manuscript_commit <- strrep("f", 40L)
  rejects(bad, "expected source mismatch")
  bad <- values$active; bad$design_spec$planning_config$control_prior <- c(1, 1)
  rejects(bad, "expected planning config mismatch")
  bad <- values$active; bad$target_rule$mapping$M[2L] <- 0L
  rejects(bad, "changed frozen mapping")
  bad <- values$active; bad$record$n_s <- 4L
  rejects(bad, "record enrollment equals actual and planned Stage1 size")
  bad <- values$active; bad$record$x <- 2L
  rejects(bad, "record x equals sum of actual vector")
  bad <- values$active; bad$data$stage1$Y <- matrix(bad$data$stage1$Y, ncol = 1L)
  rejects(bad, "one-column Y matrix is not a response vector")
  bad <- values$active; bad$data$stage1$Y <- cbind(bad$data$stage1$Y, rep(0L, 5L))
  rejects(bad, "multi-column Y cannot preserve x while doubling responses")
  bad <- values$active; bad$data$stage1$Y <- as.complex(bad$data$stage1$Y)
  rejects(bad, "complex Y is not a response vector")
  bad <- values$active; bad$data$stage1$response_probability <- matrix(rep(.6, 5L), ncol = 1L)
  rejects(bad, "probability has one scalar value per patient")
  bad <- values$active; bad$record$n_cc_final <- 5L
  rejects(bad, "existing final quota check retained")
  bad <- values$active; bad$outcomes$trial <- bad$outcomes$trial[-1L, , drop = FALSE]
  rejects(bad, "existing observed cohort count check retained")
  bad <- values$active; bad$record$n_locked_ec <- 1L
  rejects(bad, "existing locked member count check retained")
  bad <- values$active; bad$analysis$phi2 <- 1L
  rejects(bad, "existing analysis/record decision check retained")
  check(identical(before_kind, RNGkind()) &&
      identical(had_seed, exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)) &&
      (!had_seed || identical(before_seed, get(".Random.seed", envir = .GlobalEnv))),
    "pure semantic validation preserves RNG")
  list(status = "passed", checks = checks, patient_generations = 0L,
    bootstrap_draws = 0L, complete_trial_executions = 0L)
}

if (sys.nframe() == 0L) print(run_trial_audit_semantics_tests())
