# D4-D5 checks use common design rules directly. No outcome generator or outer
# simulation runner is loaded; deterministic baseline fixtures are test data.
source("R/common/runtime_support.R")
source("R/design/design_config.R")
source("R/design/source_ps.R")
source("R/design/design_recruitment.R")
source("R/design/ec_information.R")

local({
  checks <- 0L
  check <- function(value, label) {
    checks <<- checks + 1L
    if (!isTRUE(value)) stop("Design recruitment check failed: ", label, call. = FALSE)
  }
  ordinary_error <- function(expr) {
    out <- tryCatch({ force(expr); NULL }, error = identity)
    inherits(out, "error") && !inherits(out, "tsah_numerical_failure")
  }
  streams <- make_prototype_streams(20261026L)
  set.seed(1845)
  before_seed <- .Random.seed; before_kind <- RNGkind()
  initial <- design_initial_allocation(52L, 6L, streams$allocation_initial)
  manual <- with_prototype_rng(streams$allocation_initial,
    sample(c(rep("E", 52L), rep("CC", 6L)), replace = FALSE))
  check(identical(initial, manual), "initial RNG call/order agrees with legacy draw")
  check(sum(initial == "E") == 52L && sum(initial == "CC") == 6L,
        "exact initial allocation quotas")
  check(identical(before_seed, .Random.seed) && identical(before_kind, RNGkind()),
        "initial allocation restores the caller RNG")

  labels <- c("E", "E", "E", "CC", "E", "CC", "E", "CC", "E", "CC")
  hit <- design_checkpoint_index(labels, 6L, 4L, .5)
  check(identical(hit, 6L), "first simultaneous trigger, with E overshoot")
  check(is.na(design_checkpoint_index(head(labels, 5L), 6L, 4L, .5)),
        "one reached arm does not trigger reassessment")
  checkpoint <- design_recruitment_state(head(labels, hit), 6L, 4L, .5)
  check(checkpoint$n_e == 4L && checkpoint$n_cc == 2L &&
          checkpoint$threshold_e == 3L && checkpoint$threshold_cc == 2L,
        "current state retains actual counts rather than threshold counts")
  check(identical(checkpoint$assignments, head(labels, hit)),
        "state retains the immutable observed assignment prefix")
  old_state <- checkpoint
  resumed <- design_remaining_allocation(checkpoint, 6L, streams$allocation_remaining)
  manual_remaining <- with_prototype_rng(streams$allocation_remaining,
    sample(c(rep("E", 2L), rep("CC", 4L)), replace = FALSE))
  check(identical(resumed$labels, manual_remaining), "remaining RNG call/order unchanged")
  check(resumed$remaining_e == 2L && resumed$remaining_cc == 4L &&
          sum(resumed$assignments == "E") == 6L &&
          sum(resumed$assignments == "CC") == 6L,
        "one-way top-up allocates exact remaining quotas")
  check(identical(checkpoint, old_state) &&
          identical(head(resumed$assignments, hit), checkpoint$assignments) &&
          resumed$state$M == checkpoint$M &&
          resumed$state$n_cc_plan == checkpoint$n_cc_plan,
        "remaining allocation does not mutate M, initial commitment or assignments")
  check(identical(resumed$state_at_resume$assignments, checkpoint$assignments) &&
          resumed$state_at_resume$n_cc_target == 6L,
        "resume snapshot updates the CC target without inventing patients")
  check(identical(before_seed, .Random.seed) && identical(before_kind, RNGkind()),
        "remaining allocation restores the caller RNG")

  # The single-step interface consumes one label and must pause for D5.
  current <- design_recruitment_state(character(), 6L, 4L, .5)
  queue <- labels
  consumed <- character()
  for (i in seq_len(hit)) {
    step <- design_next_assignment(current, queue)
    consumed <- c(consumed, step$assignment)
    current <- step$state; queue <- step$pending_labels
  }
  check(identical(consumed, head(labels, hit)) &&
          step$status == "checkpoint_reached" && step$paused &&
          !step$enrollment_complete, "single-step recruitment pauses at first trigger")
  paused <- design_next_assignment(current, queue)
  check(is.na(paused$assignment) && paused$status == "awaiting_reassessment" &&
          identical(paused$state, current) && identical(paused$pending_labels, queue),
        "an unreviewed checkpoint cannot consume another label")
  current <- resumed$state_at_resume; queue <- resumed$labels
  while (length(queue)) {
    step <- design_next_assignment(current, queue, reassessment_complete = TRUE)
    current <- step$state; queue <- step$pending_labels
  }
  check(step$enrollment_complete && step$status == "completed" &&
          identical(current$assignments, resumed$assignments),
        "single-step resumed recruitment agrees with the bulk quota adapter")
  done <- design_next_assignment(current, queue, reassessment_complete = TRUE)
  check(done$status == "completed" && is.na(done$assignment),
        "completed recruitment produces no extra assignment")
  check(identical(before_seed, .Random.seed), "single-step advancement draws no RNG")
  check(ordinary_error(design_next_assignment(
    design_recruitment_state(character(), 6L, 4L, .5), labels,
    reassessment_complete = TRUE)), "cannot declare reassessment before checkpoint")
  check(ordinary_error(design_next_assignment(checkpoint, character())),
        "wrong pending queue is an interface error")
  check(ordinary_error(design_next_assignment(
    design_recruitment_state(labels, 6L, 4L, .5), character())),
    "unreviewed recruitment beyond checkpoint is rejected")

  # Degenerate remaining quota: E may already be full when the CC trigger arrives.
  late <- design_recruitment_state(c(rep("E", 4), rep("CC", 2)), 4L, 4L, .5)
  late_resumed <- design_remaining_allocation(late, 4L, streams$allocation_remaining)
  check(late_resumed$remaining_e == 0L &&
          identical(late_resumed$labels, rep("CC", 2L)),
        "an arm with no remaining places receives no assignments")
  unit_state <- design_recruitment_state(c("E", "CC"), 1L, 1L, .5)
  unit_remaining <- design_remaining_allocation(unit_state, 1L,
                                                streams$allocation_remaining)
  check(length(unit_remaining$labels) == 0L, "no remaining places creates no sample draw")
  check(ordinary_error(design_remaining_allocation(checkpoint, 3L,
    streams$allocation_remaining)), "final CC target cannot reduce initial commitment")
  check(ordinary_error(design_remaining_allocation(checkpoint, 7L,
    streams$allocation_remaining)), "final CC target cannot exceed the cap")
  tampered <- checkpoint; tampered$n_e <- 5L
  check(ordinary_error(design_remaining_allocation(tampered, 6L,
    streams$allocation_remaining)), "state counts must agree with assignment history")
  check(ordinary_error(design_recruitment_state(rep("E", 7), 6L, 4L, .5)),
        "state cannot exceed E quota")
  check(ordinary_error(design_recruitment_state(rep("CC", 5), 6L, 4L, .5)),
        "state cannot exceed its current CC target")
  check(ordinary_error(design_checkpoint_index(c("E", NA_character_), 6L, 4L, .5)),
        "missing assignment labels are rejected")
  check(ordinary_error(design_initial_allocation(6L, 7L, streams$allocation_initial)),
        "initial CC target cannot exceed M under the planning formula")
  check(ordinary_error(design_checkpoint_index(labels, 6L, 4L, 1)),
        "checkpoint fraction is strictly between zero and one")

  check(ordinary_error(design_checkpoint_index(labels, 6L, 4L, NULL)),
        "NULL checkpoint fraction cannot silently act as an unmet trigger")
  # Deterministic covariate fixtures intentionally have no Y or DGP truth.
  # M=52 here is a quota/source-fitting test case, not a calibrated target.
  cfg <- prototype_config(n_S = 49L, x = 30L, M = 52L,
                           n_H = 130L, B = 3L, B_boot = 3L)
  i <- seq_len(104L)
  candidates <- data.frame(id = sprintf("T_%03d", i),
    X1 = as.numeric(i %% 5 == 0), X2 = as.numeric(i %% 2 == 0),
    X3 = as.numeric(i %% 3 == 0), X4 = -5 + .1 * sin(i),
    X5 = .25 * cos(.7 * i), X6 = .25 * sin(.37 * i),
    stringsAsFactors = FALSE)
  historical <- candidates[c(seq_len(104L), seq_len(26L)), , drop = FALSE]
  historical$id <- sprintf("H_%03d", seq_len(nrow(historical)))
  trigger <- design_checkpoint_index(initial, cfg$M, 6L, cfg$kappa)
  accrued <- candidates[seq_len(trigger), , drop = FALSE]
  accrued$arm <- initial[seq_len(trigger)]
  provider_columns <- NULL
  provider <- function(pool) {
    provider_columns <<- names(pool)
    list(eligible = TRUE, reason = "fixture_harmonization_declared",
         provenance = "unit_test_record_not_clinical_evidence",
         reviewed_ids = pool$id, review_stage = "operational", outcome_blind = TRUE)
  }
  audit <- new_prototype_audit(cfg)
  locked <- reassess_lock_topup(accrued, historical, 6L, cfg, audit,
                                 review_record = provider)
  check(locked$operation$status == "available" && locked$ec_eligible &&
          nrow(locked$locked_ec) > 0L, "standalone D5 returns an eligible lock")
  check(identical(provider_columns, c("id", cfg$covariates)),
        "review provider sees screened baselines only")
  check(identical(locked$locked_ec$id, locked$operation$screened_ids) &&
          !anyDuplicated(locked$locked_ec$id), "locked IDs equal unique screened IDs")
  check(locked$operation$n_e == sum(accrued$arm == "E") &&
          locked$operation$n_cc == sum(accrued$arm == "CC") &&
          identical(locked$state_at_lock$assignments, accrued$arm),
        "D5 retains real accrued counts and prior assignments")
  expected_req <- max(ceiling(cfg$rho_min * cfg$M),
                       ceiling(cfg$M - locked$operation$ec_credit))
  check(locked$operation$n_cc_req == expected_req &&
          locked$operation$n_cc_final == min(cfg$n_cc_cap,
            max(sum(accrued$arm == "CC"), 6L, expected_req)),
        "D5 uses the exact capped one-way top-up formula")
  check(locked$remaining_e == cfg$M - sum(accrued$arm == "E") &&
          locked$remaining_cc == locked$operation$n_cc_final - sum(accrued$arm == "CC"),
        "D5 returns remaining quotas without creating new patients")
  check(!"Y" %in% names(locked$locked_ec) &&
          identical(before_seed, .Random.seed), "D5 neither exposes outcomes nor consumes RNG")
  event <- vapply(audit$events, `[[`, character(1), "event")
  check(which(event == "ec_screened") < which(event == "ec_usability_review") &&
          which(event == "ec_usability_review") < which(event == "ec_locked"),
        "screening precedes review and lock")
  explicit_record <- provider(locked$locked_ec)
  check(!locked$operation$review_record$clinical_review_verified &&
          locked$operation$review_record$record_supplied,
        "review metadata is recorded without claiming independently verified clinical evidence")

  blinded_accrued <- accrued; blinded_accrued$Y <- rep(1L, nrow(accrued))
  blinded_history <- historical; blinded_history$Y <- rep(0L, nrow(historical))
  blind <- reassess_lock_topup(blinded_accrued, blinded_history, 6L, cfg,
                                review_record = explicit_record)
  check(identical(locked$locked_ec, blind$locked_ec) &&
          identical(locked$operation$ess, blind$operation$ess) &&
          locked$operation$n_cc_final == blind$operation$n_cc_final,
        "outcome columns cannot change lock, ESS or CC recruitment")
  reject <- explicit_record; reject$eligible <- FALSE; reject$reason <- "endpoint_not_harmonized"
  rejected <- reassess_lock_topup(accrued, historical, 6L, cfg,
                                   review_record = reject)
  check(!rejected$ec_eligible && rejected$operation$status == "review_rejected" &&
          identical(rejected$locked_ec$id, locked$locked_ec$id) &&
          rejected$operation$ess == 0 && rejected$operation$ec_credit == 0 &&
          rejected$operation$n_cc_final == cfg$M,
        "explicit review rejection preserves IDs while giving zero recruitment credit")
  check(identical(locked$locked_ec$id, explicit_record$reviewed_ids),
        "a later call does not mutate the earlier lock snapshot")
  check(ordinary_error(reassess_lock_topup(accrued, historical, 6L, cfg)),
        "nonempty pool requires an explicit review")
  bad <- explicit_record; bad$reviewed_ids <- bad$reviewed_ids[-1L]
  check(ordinary_error(reassess_lock_topup(accrued, historical, 6L, cfg,
    review_record = bad)), "review must identify exactly the screened pool")
  bad <- explicit_record; bad$review_stage <- "final"
  check(ordinary_error(reassess_lock_topup(accrued, historical, 6L, cfg,
    review_record = bad)), "final review record cannot substitute for operational review")
  bad <- explicit_record; bad$outcome_blind <- FALSE
  check(ordinary_error(reassess_lock_topup(accrued, historical, 6L, cfg,
    review_record = bad)), "outcome-informed operational review is rejected")
  bad <- explicit_record; bad$review_stage <- NULL
  check(ordinary_error(reassess_lock_topup(accrued, historical, 6L, cfg,
    review_record = bad)), "review phase must be explicit")
  bad <- explicit_record; bad$outcome_blind <- NULL
  check(ordinary_error(reassess_lock_topup(accrued, historical, 6L, cfg,
    review_record = bad)), "review blinding declaration must be explicit")
  bad <- c(explicit_record, list(eligible = FALSE))
  check(ordinary_error(reassess_lock_topup(accrued, historical, 6L, cfg,
    review_record = bad)), "duplicate review field names are rejected")

  no_history <- reassess_lock_topup(accrued, historical[FALSE, , drop = FALSE],
                                    6L, cfg)
  check(no_history$operation$status == "empty_history" &&
          no_history$operation$ess == 0 && no_history$operation$ec_credit == 0 &&
          !no_history$ec_eligible && no_history$operation$n_cc_final == cfg$M,
        "genuine empty history has known ESS zero and deterministic full CC target")
  disjoint <- historical; disjoint$X5 <- disjoint$X5 + 20
  empty_pool <- reassess_lock_topup(accrued, disjoint, 6L, cfg)
  check(empty_pool$operation$status == "empty_pool" &&
          empty_pool$operation$screening_available &&
          empty_pool$operation$ess == 0 && empty_pool$operation$ec_credit == 0 &&
          nrow(empty_pool$locked_ec) == 0L && !empty_pool$ec_eligible &&
          empty_pool$operation$n_cc_final == cfg$M,
        "nonempty history can yield a true empty screened pool with ESS zero")
  failed <- reassess_lock_topup(accrued, historical, 6L, cfg,
    faults = list(operational = list(mle_fit = TRUE, firth_fit = TRUE)))
  check(failed$operation$status == "numerical_fallback" &&
          is.na(failed$operation$ess) && failed$operation$ec_credit == 0 &&
          !failed$ec_eligible && !failed$operation$screening_available &&
          failed$operation$n_cc_final == cfg$M,
        "fit failure is unavailable ESS, zero credit and EC lockout, not empty history")
  failed_weights <- reassess_lock_topup(accrued, historical, 6L, cfg,
    review_record = explicit_record, faults = list(operational_weights = TRUE))
  check(failed_weights$operation$status == "numerical_fallback" &&
          is.na(failed_weights$operation$ess) &&
          identical(failed_weights$locked_ec$id, locked$locked_ec$id) &&
          !failed_weights$ec_eligible && failed_weights$operation$n_cc_final == cfg$M,
        "weight failure after screening retains IDs but locks out EC use")

  # Fail-closed interface checks must not become numerical fallback decisions.
  late_cohort <- candidates[seq_len(trigger + 1L), , drop = FALSE]
  late_cohort$arm <- initial[seq_len(trigger + 1L)]
  check(ordinary_error(reassess_lock_topup(late_cohort, historical, 6L, cfg,
    review_record = provider)), "reassessment cannot silently use a later-than-trigger cohort")
  check(ordinary_error(reassess_lock_topup(accrued[-nrow(accrued), ], historical,
    6L, cfg, review_record = provider)), "reassessment cannot happen before both thresholds")
  bad_ids <- historical; bad_ids$id[1] <- accrued$id[1]
  check(ordinary_error(reassess_lock_topup(accrued, bad_ids, 6L, cfg,
    review_record = provider)), "randomized and historical IDs must not overlap")
  bad_cov <- historical; bad_cov$X5[1] <- NA_real_
  check(ordinary_error(reassess_lock_topup(accrued, bad_cov, 6L, cfg,
    review_record = provider)), "invalid data propagate as ordinary errors")
  provider_error <- function(pool) stop_prototype_numerical("review", "not_a_fit_failure")
  check(ordinary_error(reassess_lock_topup(accrued, historical, 6L, cfg,
    review_record = provider_error)), "review-provider errors cannot become fitting fallbacks")
  software_error <- (function() {
    saved <- get("fit_prototype_source", envir = .GlobalEnv)
    on.exit(assign("fit_prototype_source", saved, envir = .GlobalEnv))
    assign("fit_prototype_source", function(...) stop("unit_test_software_bug"),
           envir = .GlobalEnv)
    tryCatch(reassess_lock_topup(accrued, historical, 6L, cfg,
      review_record = provider), error = identity)
  })()
  check(inherits(software_error, "error") &&
          !inherits(software_error, "tsah_numerical_failure") &&
          grepl("unit_test_software_bug", conditionMessage(software_error)),
        "software errors remain errors rather than fallback/phi2 values")
  check(ordinary_error(prototype_cc_requirement(52L, .1, "0")),
        "EC credit must be numeric rather than coercible text")
  check(ordinary_error(prototype_cc_requirement(52L, 0, 0)),
        "CC floor must be positive")
  cat("Design recruitment checks passed:", checks, "\n")
})
