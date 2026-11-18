# Matching EC-information planning rule.
# Source: manuscript Section 7 fixed-input comparisons and matching alternative.
# Uses the unchanged fitted score provider and predictive bank; generates no patients.

# Purpose: recalculate matching information from the same fitted Normal bank.
# Input: captured support planning bank, unchanged history and fixed config.
# Output: matching draw records, matches/weights, ESS/credit and initial CC target.
aim1_matching_plan <- function(bank, historical, config, audit = NULL) {
  historical <- prototype_baseline_view(historical, config)
  required <- c("fit", "score_radius", "predictive_scores", "z_historical",
    "historical_baselines", "draws", "status", "requested_B", "reference_size")
  if (!is.list(bank) || !all(required %in% names(bank)) ||
      !identical(bank$historical_baselines, historical) ||
      bank$requested_B != config$B || bank$reference_size != config$M ||
      !is.list(bank$predictive_scores) || length(bank$predictive_scores) != config$B ||
      !is.character(bank$status) || length(bank$status) != 1L ||
      !bank$status %in% c("available", "empty_history", "numerical_fallback")) {
    stop("Matching requires the unchanged captured planning bank and history.", call. = FALSE)
  }
  refs <- bank$predictive_scores
  draws <- data.frame(draw_id = seq_len(config$B), n_ec_unique = NA_integer_,
    ess = NA_real_, available = FALSE, state = "unavailable", reason = NA_character_)
  matches <- weights <- draw_ids <- vector("list", config$B)
  if (!nrow(historical)) {
    if (bank$status != "empty_history") stop("Empty history and bank state disagree.", call. = FALSE)
    draws <- draws[FALSE, , drop = FALSE]
    matches <- weights <- draw_ids <- list()
    ess <- 0
  } else {
    if (!is.data.frame(bank$draws) || nrow(bank$draws) != config$B ||
        !all(c("state", "reason", "available") %in% names(bank$draws))) {
      stop("Captured prediction records must include all requested draws.", call. = FALSE)
    }
    scores_available <- inherits(bank$fit, "prototype_source_fit") &&
      is.numeric(bank$z_historical) && length(bank$z_historical) == nrow(historical) &&
      all(is.finite(bank$z_historical)) && is.numeric(bank$score_radius) &&
      length(bank$score_radius) == 1L && is.finite(bank$score_radius) && bank$score_radius >= 0
    if (!scores_available && bank$status != "numerical_fallback") {
      stop("An available planning bank has invalid fitted score information.", call. = FALSE)
    }
    for (b in seq_len(config$B)) {
      ref <- refs[[b]]
      ref_available <- is.numeric(ref) && is.null(dim(ref)) && length(ref) == config$M &&
        all(is.finite(ref))
      if (!ref_available && isTRUE(bank$draws$available[b])) {
        stop("An available captured prediction draw was changed.", call. = FALSE)
      }
      if (!scores_available || !ref_available) {
        reason <- bank$draws$reason[b]
        if (is.na(reason) || !nzchar(reason)) reason <- bank$reason
        if (is.null(reason) || !length(reason)) reason <- "unavailable_shared_prediction_bank"
        draws$reason[b] <- paste(reason, collapse = "; ")
        next
      }
      one <- tryCatch({
        selected <- .matching_ec_indices(ref, bank$z_historical, historical$id,
          bank$score_radius, "matching_planning")
        matches[[b]] <- selected$matches
        draw_ids[[b]] <- historical$id[selected$index]
        draws$n_ec_unique[b] <- length(selected$index)
        weights[[b]] <- source_odds_weights(bank$fit,
          historical[selected$index, , drop = FALSE], config, "matching_planning", audit)
        weights[[b]]$ess
      }, tsah_numerical_failure = identity)
      if (inherits(one, "tsah_numerical_failure")) {
        draws$reason[b] <- conditionMessage(one)
      } else {
        draws$ess[b] <- one
        draws$available[b] <- TRUE
        draws$state[b] <- if (draws$n_ec_unique[b]) "weighted_pool" else "empty_pool"
      }
    }
    ess <- tryCatch(prototype_summarize_ess(draws, config),
      tsah_numerical_failure = function(e) NA_real_)
  }
  status <- if (!nrow(historical)) "empty_history" else if (is.na(ess)) "numerical_fallback" else "available"
  credit <- if (is.na(ess)) 0 else ess
  plan <- list(planning_ess = ess, ec_credit = credit,
    n_cc_plan = prototype_cc_requirement(config$M, config$rho_min, credit),
    status = status, reason = unique(stats::na.omit(draws$reason)),
    score_radius = bank$score_radius, fit = bank$fit, predictive_scores = refs,
    draws = draws, draw_ids = draw_ids, matches = matches, draw_weights = weights,
    reference_size = config$M)
  audit_event(audit, "matching_planning", "plan_completed",
    plan[c("planning_ess", "ec_credit", "n_cc_plan", "status", "reason")])
  plan
}

