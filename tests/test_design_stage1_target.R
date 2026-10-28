# D1/D2 finite unit fixtures only: no threshold search or current full-grid run.
# Run from repository root: /opt/homebrew/bin/Rscript tests/test_design_stage1_target.R
run_design_stage1_target_tests <- function() {
  checks <- 0L
  check <- function(ok, message) {
    checks <<- checks + 1L
    if (!isTRUE(ok)) stop(paste("D1/D2 test failed:", message), call. = FALSE)
  }
  rejects <- function(expr) inherits(tryCatch({ force(expr); NULL }, error = identity), "error")
  commit <- "df9e585fae98a6a0570388d68d17a64ac8117f4e"

  gates <- lapply(c(28, 29, 44, 45), stage1_gate, n_S = 68, r_L = 28, r_U = 45)
  check(identical(vapply(gates, function(z) z$decision, character(1)),
                  c("futility", "continue", "continue", "early_positive")),
        "current 68-patient boundary inclusions")
  check(identical(vapply(gates, function(z) z$is_continuation, logical(1)),
                  c(FALSE, TRUE, TRUE, FALSE)), "continuation flags")
  check(identical(vapply(gates, function(z) z$phi_stage1_positive, integer(1)),
                  c(0L, 0L, 0L, 1L)), "only early-positive gate creates Stage 1 positive")
  check(stage1_gate(41, 68, 28, 45)$is_continuation, "current x41 example continues")
  check(stage1_gate(0, 68, 28, 45)$decision == "futility" &&
        stage1_gate(68, 68, 28, 45)$decision == "early_positive", "endpoint counts")
  for (bad in list(-1, 69, 1.5, NA_real_, Inf, c(28, 29), "41", TRUE, 1+0i)) {
    check(rejects(stage1_gate(bad, 68, 28, 45)), "invalid response count rejected")
  }
  check(rejects(stage1_gate(41, 68, 45, 28)), "reversed bounds rejected")
  check(rejects(stage1_gate(41, 68, 28, 69)), "upper bound beyond cohort rejected")
  check(rejects(stage1_gate(41, 68, 28, 28)), "equal bounds rejected")
  check(rejects(stage1_gate(0, 0, 0, 1)), "zero cohort rejected")
  check(stage1_gate(30, 49, 20, 33)$decision == "continue" &&
        stage1_gate(20, 49, 20, 33)$decision == "futility" &&
        stage1_gate(33, 49, 20, 33)$decision == "early_positive", "n49 prototype remains explicit legacy")
  check(stage1_gate(10, 49, 10, 39)$decision == "futility" &&
        stage1_gate(39, 49, 10, 39)$decision == "early_positive", "older explicit n49 bounds supported")

  # Independently integrate beta densities for PoP, then enumerate future counts.
  # Tiny n=5/m=1:5 values are formula fixtures, not the scientific search grid.
  independent_prep <- function(n_S, x, m, eta, eprior, cprior) {
    answer <- 0
    for (s in 0:m) for (t in 0:m) {
      a_e <- eprior[1] + x + s
      b_e <- eprior[2] + n_S - x + m - s
      a_c <- cprior[1] + t
      b_c <- cprior[2] + m - t
      pop <- stats::integrate(function(p) stats::dbeta(p, a_e, b_e) *
        stats::pbeta(p, a_c, b_c), 0, 1, rel.tol = 1e-11,
        abs.tol = 1e-12, subdivisions = 500L)$value
      if (pop >= eta) {
        e_mass <- choose(m, s) * beta(eprior[1]+x+s, eprior[2]+n_S-x+m-s) /
          beta(eprior[1]+x, eprior[2]+n_S-x)
        c_mass <- choose(m, t) * beta(cprior[1]+t, cprior[2]+m-t) /
          beta(cprior[1], cprior[2])
        answer <- answer + e_mass * c_mass
      }
    }
    answer
  }
  ms <- 1:5
  eta <- .80
  independent <- vapply(ms, function(m) independent_prep(5, 3, m, eta,
                              c(1, 1), c(9, 11)), numeric(1))
  curve <- vapply(ms, function(m) predictive_probability(5, 3, m, c(9, 11), eta), numeric(1))
  check(max(abs(curve-independent)) < 1e-10, "PreP agrees with independent numerical integration")
  records <- which(curve[-1] > cummax(curve)[-length(curve)] + 1e-6) + 1L
  check(length(records) > 0L, "fixture supplies a nontrivial minimum-M crossing")
  crossing <- records[1]
  threshold <- (max(curve[seq_len(crossing-1L)]) + curve[crossing])/2
  local <- build_design_target_map(5, 2, 4, c(1, 1), c(9, 11), eta,
                                   0, threshold, ms)
  check(local$mapping$M == ms[crossing], "minimum eligible M selected, not arbitrary candidate")
  at_boundary <- build_design_target_map(5, 2, 4, c(1, 1), c(9, 11), eta,
                                         0, curve[crossing], ms)
  above_boundary <- build_design_target_map(5, 2, 4, c(1, 1), c(9, 11), eta,
                                            0, curve[crossing]+1e-8, ms)
  check(at_boundary$mapping$M == ms[crossing], "PreP equality meets upper criterion")
  check(above_boundary$mapping$M != ms[crossing], "strictly larger threshold excludes boundary M")
  check(identical(local$path_results[[1]]$grid$m, ms) &&
        !local$path_results[[1]]$config$expansion, "supplied grid retained without expansion")

  # Every actual current continuation path is represented, using only m=1,3
  # as a cheap structural fixture (NOT a current scientific candidate search).
  working_fixture <- build_design_target_map(68, 28, 45, c(1, 1), c(9, 11),
                                              .93, .10, .35, c(1L, 3L))
  check(identical(working_fixture$mapping$x, 29:44), "all sixteen current continuation paths retained")
  zero_map <- build_design_target_map(5, 1, 4, c(1, 1), c(9, 11), .80, 0, 1, 1:3)
  check(all(zero_map$mapping$M == 0L) && nrow(zero_map$mapping) == 2L,
        "M0 paths remain present")
  check(all(zero_map$mapping$status == "target_size_infeasible_within_grid"),
        "M0 infeasibility classification")
  futile_map <- build_design_target_map(5, 1, 4, c(1, 1), c(9, 11), .80, .99, 1, 1:3)
  check(all(futile_map$mapping$status == "post_continuation_futility"), "M0 futility classification")

  frozen <- freeze_target_map(local, commit)
  check(isTRUE(validate_frozen_target_map(frozen, local$config, commit)), "frozen internal/config/version validation")
  lookup <- query_target_size(frozen, 3, local$config, commit)
  check(lookup$M == local$mapping$M && lookup$stage2_should_start &&
        lookup$PreP_at_M >= threshold, "positive target lookup")
  check(identical(frozen$calibration_status, "not_calibrated") &&
        is.na(frozen$admissible) && is.na(lookup$admissible), "freezing never claims calibration/admissibility")
  check(identical(frozen, freeze_target_map(local, commit)), "identical inputs produce identical sealed artifact")
  fzero <- freeze_target_map(zero_map, commit)
  qzero <- query_target_size(fzero, 2, zero_map$config, commit)
  check(qzero$M == 0 && !qzero$stage2_should_start && is.na(qzero$PreP_at_M),
        "zero mapping lookup has a known no-Stage2 status")
  check(rejects(query_target_size(frozen, 2, local$config, commit)) &&
        rejects(query_target_size(frozen, 4, local$config, commit)),
        "gate stops are not confused with post-continuation M0")
  check(rejects(query_target_size(frozen, 3)), "query requires explicit expected bindings")
  check(rejects(query_target_size(frozen, 3, NULL, commit)) &&
        rejects(query_target_size(frozen, 3, local$config, NULL)),
        "explicit NULL cannot bypass runtime config/version bindings")
  check(rejects(freeze_target_map(local, "df9e585")), "short source-version identifiers rejected")
  check(rejects(query_target_size(frozen, 3, local$config, strrep("b", 40))),
        "wrong expected manuscript version rejected")
  mismatch <- local$config; mismatch$control_prior <- c(1, 1)
  check(rejects(query_target_size(frozen, 3, mismatch, commit)), "wrong expected prior rejected")
  mismatch <- local$config; mismatch$eta <- .81
  check(rejects(query_target_size(frozen, 3, mismatch, commit)), "wrong expected threshold rejected")
  mismatch <- local$config; mismatch$n_S <- 6
  check(rejects(query_target_size(frozen, 3, mismatch, commit)), "wrong expected cohort rejected")

  missing <- zero_map; missing$mapping <- missing$mapping[-1, , drop = FALSE]
  check(rejects(freeze_target_map(missing, commit)), "missing M0 continuation row rejected")
  missing <- zero_map; missing$path_results <- missing$path_results[-1]
  check(rejects(freeze_target_map(missing, commit)), "missing search trace rejected")
  wrong <- local; wrong$config$control_prior <- c(1, 1)
  check(rejects(freeze_target_map(wrong, commit)), "top-level/path config mismatch rejected")
  wrong <- local; wrong$mapping$M[1] <- 0
  check(rejects(freeze_target_map(wrong, commit)), "raw M/search-trace mismatch rejected")
  wrong <- local; wrong$config$M_cap <- max(ms)+1L
  check(rejects(freeze_target_map(wrong, commit)), "latent grid expansion rejected")
  wrong <- local; wrong$path_results[[1]]$config$expansion <- TRUE
  check(rejects(freeze_target_map(wrong, commit)), "expanded path rejected")
  wrong <- local; wrong$path_results[[1]]$grid <- wrong$path_results[[1]]$grid[-1,]
  check(rejects(freeze_target_map(wrong, commit)), "incomplete grid trace rejected")
  for (field in c("M", "config", "version", "status", "trace", "schema")) {
    changed <- frozen
    if (field == "M") changed$mapping$M[1] <- 0L
    if (field == "config") changed$config$eta <- .81
    if (field == "version") changed$manuscript_commit <- strrep("b", 40)
    if (field == "status") changed$calibration_status <- "calibrated"
    if (field == "trace") changed$path_results[[1]]$grid$PreP[1] <- .123
    if (field == "schema") changed$schema_version <- "other_schema"
    check(rejects(validate_frozen_target_map(changed)), paste("tamper rejected:", field))
  }
  # Check structural coherence even if a malformed external object supplies a
  # newly computed checksum. MD5 is integrity metadata, not authentication.
  changed <- frozen; changed$mapping$M[1] <- 0L
  changed$integrity$payload_md5 <- .target_rule_md5(unclass(changed)[setdiff(names(changed), "integrity")])
  check(rejects(validate_frozen_target_map(changed)), "coherent minimum-M rule still checked beyond hash")
  set.seed(1234); old_rng <- .Random.seed
  invisible(freeze_target_map(local, commit))
  invisible(query_target_size(frozen, 3, local$config, commit))
  check(identical(old_rng, .Random.seed), "gate/freeze/lookup do not advance RNG")
  file <- tempfile(fileext = ".rds"); on.exit(unlink(file), add = TRUE)
  saveRDS(frozen, file, version = 3)
  restored <- readRDS(file)
  check(identical(restored, frozen) &&
        isTRUE(validate_frozen_target_map(restored, local$config, commit)), "RDS artifact roundtrip")

  # Preserve the earlier fixed-input planning boundary in a four-point local
  # window; this is not a rerun of the old full candidate or threshold search.
  legacy <- build_design_target_map(49, 29, 31, c(1, 1), c(1, 1), .90, .10, .50,
                                     c(46L, 48L, 50L, 52L))
  check(legacy$mapping$M == 52L, "historical x30/M52 local planning regression")
  old_builder <- build_target_map(5, 2, 4, c(1, 1), c(9, 11), eta, 0, threshold, ms)
  old_frozen <- freeze_target_map(old_builder, commit)
  check(query_target_size(old_frozen, 3, old_builder$config, commit)$M == local$mapping$M,
        "existing builder and NULL cap remain compatible")
  noted_config <- local$config
  noted_config[["M_cap"]] <- NULL
  noted_config[["M_cap_note"]] <- "Optional descriptive metadata, not an expansion cap."
  check(query_target_size(frozen, 3, noted_config, commit)$M == local$mapping$M,
        "optional M_cap uses exact lookup and ignores similarly named metadata")
  cat("D1/D2 stage1 and target-rule tests passed:", checks, "checks.\n")
  invisible(checks)
}

if (sys.nframe() == 0L) {
  source("R/design/planning_helpers.R")
  source("R/design/target_size_planning.R")
  source("R/design/design_stage1.R")
  source("R/design/design_target_size.R")
  run_design_stage1_target_tests()
}
