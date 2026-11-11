# Source membership is fitted from baselines only. No outcomes are selected or
# modeled here. Fixed controls and every MLE/Firth attempt are retained for audit.

.prototype_capture_fit <- function(expr) {
  warnings <- character()
  value <- tryCatch(withCallingHandlers(force(expr), warning = function(w) {
    warnings <<- c(warnings, conditionMessage(w))
    invokeRestart("muffleWarning")
  }), error = function(e) {
    if (inherits(e, "tsah_numerical_failure")) {
      return(structure(list(reason = conditionMessage(e)), class = "prototype_fit_failure"))
    }
    # Validated data and fixed library calls can still encounter numerical
    # failures. Other programming/infrastructure errors must remain errors.
    numeric_error <- grepl(paste(c("singular", "converg", "NA/NaN/Inf", "non-finite",
      "infinite", "cannot find valid", "step size", "computationally", "Lapack",
      "positive definite", "separation", "solver.*fail", "optimization.*fail"),
      collapse = "|"), conditionMessage(e), ignore.case = TRUE)
    if (!numeric_error) stop(e)
    structure(list(reason = conditionMessage(e)), class = "prototype_fit_failure")
  })
  list(value = value, warnings = warnings,
       failed = inherits(value, "prototype_fit_failure"))
}

.prototype_fit_check <- function(fit, design) {
  if (is.null(fit) || !isTRUE(fit$converged)) return("model_not_converged")
  if (is.null(fit$rank) || fit$rank != ncol(design)) return("model_not_full_rank")
  if (length(fit$coefficients) != ncol(design) ||
      any(!is.finite(fit$coefficients))) return("nonfinite_coefficients")
  eta <- drop(design %*% fit$coefficients)
  prob <- stats::plogis(eta)
  if (any(!is.finite(eta)) || any(!is.finite(prob)) || any(prob <= 0 | prob >= 1)) {
    return("invalid_fitted_probabilities")
  }
  if (is.null(fit$fitted.values) || any(!is.finite(fit$fitted.values)) ||
      any(fit$fitted.values <= 0 | fit$fitted.values >= 1)) {
    return("invalid_library_fitted_probabilities")
  }
  NULL
}

# Purpose: fit working source membership with one deterministic Firth retry.
# Inputs: trial and historical baseline frames, config, audit and test-only faults.
# Output: a full-rank finite source fit, or a structured statistical failure.
# Identical duplicated bootstrap rows are retained; no predictor is dropped.
fit_prototype_source <- function(trial, historical, config, stage,
                                  audit = NULL, faults = list()) {
  validate_prototype_baselines(trial, config, allow_duplicates = TRUE)
  validate_prototype_baselines(historical, config, allow_duplicates = TRUE)
  if (nrow(trial) == 0L || nrow(historical) == 0L) {
    stop("Source fitting requires nonempty trial and historical samples.", call. = FALSE)
  }
  for (package in c("detectseparation", "brglm2")) {
    if (!requireNamespace(package, quietly = TRUE)) {
      stop(paste("Missing prototype dependency:", package), call. = FALSE)
    }
  }
  covariates <- config[["source_covariates"]]
  if (is.null(covariates)) covariates <- config$covariates
  baseline <- rbind(trial[covariates], historical[covariates])
  values <- as.matrix(baseline)
  center <- colMeans(values)
  scale <- apply(values, 2L, stats::sd)
  # Constant covariates remain in the model: scale 1 permits an explicit rank
  # failure rather than dropping a predictor or dividing by zero.
  scale[scale == 0] <- 1
  design <- cbind(`(Intercept)` = 1, sweep(sweep(values, 2L, center, "-"), 2L, scale, "/"))
  y <- c(rep(1L, nrow(trial)), rep(0L, nrow(historical)))
  full_rank <- qr(design)$rank == ncol(design)
  attempts <- list()
  record <- function(method, accepted, reason, fit = NULL, warnings = character(), separation = NA) {
    details <- list(method = method, accepted = accepted, reason = reason,
      warnings = warnings, separation = separation,
      converged = if (is.null(fit)) FALSE else isTRUE(fit$converged),
      rank = if (is.null(fit)) NA_integer_ else fit$rank,
      iterations = if (is.null(fit)) NA_integer_ else fit$iter,
      coefficients = if (is.null(fit)) NULL else as.list(fit$coefficients),
      n_trial_rows = nrow(trial), n_history_rows = nrow(historical),
      center = as.list(center), scale = as.list(scale))
    attempts[[length(attempts) + 1L]] <<- details
    audit_event(audit, stage, "source_fit_attempt", details)
  }
  mle <- .prototype_capture_fit({
    if (prototype_fault(faults, "mle_fit")) stop_prototype_numerical(stage, "injected_mle_failure")
    stats::glm.fit(x = design, y = y, family = stats::binomial("logit"),
      control = do.call(stats::glm.control, config$glm_control), singular.ok = FALSE)
  })
  mle_reason <- if (mle$failed) mle$value$reason else .prototype_fit_check(mle$value, design)
  if (!full_rank) mle_reason <- "rank_deficient_all_covariates_retained"
  separated <- NA
  if (full_rank) {
    diagnostic <- .prototype_capture_fit(detectseparation::detect_separation(
      x = design, y = y, family = stats::binomial("logit"), intercept = TRUE,
      singular.ok = FALSE))
    if (diagnostic$failed || length(diagnostic$warnings)) {
      mle_reason <- "separation_diagnostic_unavailable"
    } else {
      d <- diagnostic$value
      if (!is.logical(d$outcome) || length(d$outcome) != 1L || is.na(d$outcome) ||
          length(d$coefficients) != ncol(design) || anyNA(d$coefficients)) {
        mle_reason <- "separation_diagnostic_invalid"
      } else {
        separated <- isTRUE(d$outcome) || any(is.infinite(d$coefficients))
        if (separated) mle_reason <- "complete_or_quasicomplete_separation"
      }
    }
  }
  if (length(mle$warnings) && is.null(mle_reason)) mle_reason <- "mle_numerical_warning"
  if (is.null(mle_reason)) {
    record("mle", TRUE, "accepted", mle$value, mle$warnings, separated)
    return(structure(list(model = mle$value, method = "mle", attempts = attempts,
      covariates = covariates, center = center, scale = scale, stage = stage,
      n_trial = nrow(trial), n_historical = nrow(historical)), class = "prototype_source_fit"))
  }
  record("mle", FALSE, mle_reason, if (mle$failed) NULL else mle$value,
         mle$warnings, separated)
  firth <- .prototype_capture_fit({
    if (prototype_fault(faults, "firth_fit")) stop_prototype_numerical(stage, "injected_firth_failure")
    brglm2::brglmFit(x = design, y = y, family = stats::binomial("logit"),
      control = do.call(brglm2::brglmControl, c(config$firth_control, list(type = "AS_mean"))),
      intercept = TRUE, singular.ok = FALSE)
  })
  firth_reason <- if (firth$failed) firth$value$reason else .prototype_fit_check(firth$value, design)
  if (!full_rank) firth_reason <- "rank_deficient_all_covariates_retained"
  if (length(firth$warnings) && is.null(firth_reason)) firth_reason <- "firth_numerical_warning"
  if (!is.null(firth_reason)) {
    record("firth", FALSE, firth_reason, if (firth$failed) NULL else firth$value,
           firth$warnings, separated)
    stop_prototype_numerical(stage, paste0("source_fit_unavailable_after_firth: ", firth_reason))
  }
  record("firth", TRUE, "accepted_after_mle_failure", firth$value, firth$warnings, separated)
  structure(list(model = firth$value, method = "firth", attempts = attempts,
    covariates = covariates, center = center, scale = scale, stage = stage,
    n_trial = nrow(trial), n_historical = nrow(historical)), class = "prototype_source_fit")
}

# Purpose: evaluate fitted baseline-only source scores without clipping.
# Inputs: source fit and new covariates (bootstrap duplicates permitted).
# Output: row-aligned logit/probability vectors; invalid predictions fail explicitly.
prototype_source_scores <- function(fit, newdata) {
  if (!inherits(fit, "prototype_source_fit") || !is.data.frame(newdata) ||
      !all(fit$covariates %in% names(newdata)) ||
      !all(vapply(newdata[fit$covariates], is.numeric, logical(1))) ||
      any(!is.finite(as.matrix(newdata[fit$covariates])))) {
    stop("Invalid source fit or prediction baselines.", call. = FALSE)
  }
  if (!nrow(newdata)) return(list(logit = numeric(), prob = numeric()))
  values <- as.matrix(newdata[fit$covariates])
  design <- cbind(1, sweep(sweep(values, 2L, fit$center, "-"), 2L, fit$scale, "/"))
  logit <- drop(design %*% fit$model$coefficients)
  prob <- stats::plogis(logit)
  if (any(!is.finite(logit)) || any(!is.finite(prob)) || any(prob <= 0 | prob >= 1)) {
    stop_prototype_numerical(fit$stage, "source_prediction_outside_finite_open_probability_range")
  }
  list(logit = logit, prob = prob)
}

# Purpose: compute source-odds weights, apply the specified truncation and compute Kish ESS.
# Inputs: stage-specific source fit, selected EC rows and quantile convention.
# Output: row-aligned scores/raw and truncated weights, bounds and ESS.
# Repeated bootstrap rows are intentionally NOT deduplicated here.
source_odds_weights <- function(fit, historical, config, stage,
                                 audit = NULL, faults = list()) {
  validate_prototype_baselines(historical, config, allow_duplicates = TRUE)
  if (prototype_fault(faults, "weights")) stop_prototype_numerical(stage, "injected_weights_failure")
  if (!nrow(historical)) {
    return(list(raw = numeric(), weights = numeric(), ess = 0, logit = numeric(),
      prob = numeric(), ids = character(), bounds = c(lower = NA_real_, upper = NA_real_)))
  }
  scores <- prototype_source_scores(fit, historical)
  raw <- scores$prob / (1 - scores$prob)
  if (any(!is.finite(raw)) || any(raw <= 0)) stop_prototype_numerical(stage, "invalid_source_odds")
  if (identical(config[["weight_truncation"]], FALSE)) {
    bounds <- c(NA_real_, NA_real_)
    weights <- raw
  } else {
    bounds <- stats::quantile(raw, c(.01, .99), names = FALSE, type = config$quantile_type)
    weights <- pmin(bounds[2L], pmax(bounds[1L], raw))
  }
  scaled <- weights / max(weights)
  if (any(!is.finite(weights)) || any(weights <= 0) || any(scaled <= 0)) {
    stop_prototype_numerical(stage, "invalid_truncated_weights")
  }
  ess <- sum(scaled)^2 / sum(scaled^2)
  if (!is.finite(ess) || ess < 1 - 1e-9 || ess > nrow(historical) + 1e-9) {
    stop_prototype_numerical(stage, "invalid_weight_ess")
  }
  audit_event(audit, stage, "source_weights", list(n_rows = nrow(historical),
    n_unique_ids = length(unique(historical$id)), ess = ess,
    truncation_lower = bounds[1L], truncation_upper = bounds[2L]))
  list(raw = raw, weights = weights, ess = ess, logit = scores$logit,
       prob = scores$prob, ids = historical$id,
       bounds = stats::setNames(bounds, c("lower", "upper")))
}

# Purpose: provide descriptive balance without altering selection or recruitment.
# Inputs: current trial rows, EC rows and positive row weights.
# Output: raw mean differences and absolute SMD under the manuscript convention.
prototype_balance <- function(trial, historical, weights, config) {
  validate_prototype_baselines(trial, config, allow_duplicates = TRUE)
  validate_prototype_baselines(historical, config, allow_duplicates = TRUE)
  if (!nrow(trial) || !is.numeric(weights) || length(weights) != nrow(historical) ||
      any(!is.finite(weights)) || any(weights <= 0)) {
    stop("Balance needs trial rows and one finite positive weight per EC row.", call. = FALSE)
  }
  do.call(rbind, lapply(config$covariates, function(name) {
    a <- trial[[name]]; b <- historical[[name]]
    if (!length(b)) return(data.frame(covariate = name, mean_trial = mean(a),
      mean_ec_weighted = NA_real_, raw_difference = NA_real_, absolute_smd = NA_real_))
    scaled <- weights / max(weights)
    weighted_mean <- sum(scaled * b) / sum(scaled)
    difference <- mean(a) - weighted_mean
    denominator <- sqrt((mean((a - mean(a))^2) + mean((b - mean(b))^2)) / 2)
    smd <- if (denominator == 0) {
      if (difference == 0) 0 else NA_real_
    } else abs(difference) / denominator
    data.frame(covariate = name, mean_trial = mean(a), mean_ec_weighted = weighted_mean,
               raw_difference = difference, absolute_smd = smd)
  }))
}
