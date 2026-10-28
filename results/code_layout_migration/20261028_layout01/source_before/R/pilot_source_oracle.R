# Pilot-only population density-ratio diagnostics and EC planning adapters.
# Source: manuscript 3862145, Sections 5/7 and Supplement S3. No final-analysis
# oracle, selection-adjusted ratio, candidate selection or production override.

.pilot_log_add_exp <- function(a, b) {
  if (length(a) != length(b) || anyNA(a) || anyNA(b)) stop("Invalid log-density terms.")
  high <- pmax(a, b); low <- pmin(a, b)
  out <- high
  finite <- is.finite(high)
  out[finite] <- high[finite] + log1p(exp(low[finite] - high[finite]))
  out
}

.pilot_density_baselines <- function(data) {
  covariates <- paste0("X", 1:6)
  if (!is.data.frame(data) || !all(covariates %in% names(data)) ||
      !all(vapply(data[covariates], is.numeric, logical(1))) ||
      any(!is.finite(as.matrix(data[covariates]))) ||
      any(!as.matrix(data[paste0("X", 1:3)]) %in% c(0, 1))) {
    stop("Oracle density requires the six finite manuscript covariates (X1-X3 binary).")
  }
  data[covariates]
}

# Purpose: evaluate the complete joint historical mixture, never component labels.
# Inputs: six baseline covariates, lambda and optional positive source counts.
# Output: row-aligned joint log densities, population log-ratio/ratio and optional
# source score. Extended-real tails are flagged rather than silently clipped.
oracle_population_density_ratio <- function(data, lambda, n_trial = NULL, n_history = NULL) {
  x <- .pilot_density_baselines(data)
  if (!is.numeric(lambda) || is.complex(lambda) || length(lambda) != 1L ||
      !is.finite(lambda) || lambda < 0 || lambda > 1) stop("lambda must be in [0,1].")
  if (xor(is.null(n_trial), is.null(n_history))) stop("Supply both source counts or neither.")
  if (!is.null(n_trial)) {
    prototype_count(n_trial, "n_trial", 1L); prototype_count(n_history, "n_history", 1L)
  }
  log_trial <- stats::dbinom(x$X1, 1L, .15, log=TRUE) +
    stats::dbinom(x$X2, 1L, .5, log=TRUE) + stats::dbinom(x$X3, 1L, .5, log=TRUE) +
    stats::dnorm(x$X4, -5, .1, log=TRUE) +
    stats::dnorm(x$X5, 0, .25, log=TRUE) + stats::dnorm(x$X6, 0, .25, log=TRUE)
  log_shift <- stats::dbinom(x$X1, 1L, .15, log=TRUE) +
    stats::dbinom(x$X2, 1L, .2, log=TRUE) + stats::dbinom(x$X3, 1L, .8, log=TRUE) +
    stats::dnorm(x$X4, -5, .1, log=TRUE) +
    stats::dnorm(x$X5, 1, .5, log=TRUE) + stats::dnorm(x$X6, 2, .5, log=TRUE)
  # Algebraic joint-component log ratio avoids -Inf - -Inf when a shared
  # normal density underflows. X1 and X4 cancel because their laws are equal.
  delta <- stats::dbinom(x$X2,1L,.2,log=TRUE)-stats::dbinom(x$X2,1L,.5,log=TRUE) +
    stats::dbinom(x$X3,1L,.8,log=TRUE)-stats::dbinom(x$X3,1L,.5,log=TRUE) +
    2*log(.5) + (6*x$X5^2+4*x$X5-2) + (6*x$X6^2+8*x$X6-8)
  if (lambda == 1) {
    log_history <- log_trial; log_ratio <- rep(0, nrow(x))
  } else if (lambda == 0) {
    log_history <- log_shift; log_ratio <- -delta
  } else {
    log_history <- .pilot_log_add_exp(log(lambda)+log_trial, log1p(-lambda)+log_shift)
    log_ratio <- -.pilot_log_add_exp(rep(log(lambda),nrow(x)), log1p(-lambda)+delta)
  }
  ratio <- exp(log_ratio)
  out <- data.frame(log_f_trial=log_trial, log_f_shift=log_shift,
    log_f_history=log_history, log_ratio=log_ratio, ratio=ratio,
    ratio_representable=is.finite(ratio)&ratio>0, log_ratio_finite=is.finite(log_ratio))
  if (!is.null(n_trial)) {
    out$source_logit <- log_ratio + log(n_trial/n_history)
    out$source_prob <- stats::plogis(out$source_logit)
    out$source_probability_open <- is.finite(out$source_prob)&out$source_prob>0&out$source_prob<1
  }
  out
}

.pilot_oracle_source_fit <- function(trial,historical,config,stage,audit=NULL,faults=list()) {
  validate_prototype_baselines(trial,config,allow_duplicates=TRUE)
  validate_prototype_baselines(historical,config,allow_duplicates=TRUE)
  if (!nrow(trial)||!nrow(historical)) stop("Oracle source scores require two nonempty sources.")
  audit_event(audit,stage,"oracle_population_score_provider",list(
    method="oracle_population_density_ratio",n_trial=nrow(trial),n_history=nrow(historical),
    lambda=config$lambda,outcome_information_used=FALSE,scope="unscreened_and_planning_only"))
  structure(list(method="oracle_population_density_ratio",lambda=config$lambda,
    n_trial=nrow(trial),n_historical=nrow(historical),stage=stage,
    covariates=config$covariates),class="pilot_oracle_source_fit")
}

.pilot_oracle_source_scores <- function(fit,newdata) {
  if (!inherits(fit,"pilot_oracle_source_fit")) stop("A pilot oracle provider is required.")
  value <- oracle_population_density_ratio(newdata,fit$lambda,fit$n_trial,fit$n_historical)
  if (any(!is.finite(value$source_logit)) || any(!value$source_probability_open)) {
    stop_prototype_numerical(fit$stage,"oracle_source_score_not_finite_open_probability")
  }
  list(logit=value$source_logit,prob=value$source_prob)
}

# Purpose: expose a row-aligned pilot provider without changing source fitting.
# Input: one known working/oracle fit and baselines; output: logit/prob vectors.
pilot_source_scores <- function(fit,newdata) {
  if (inherits(fit,"pilot_oracle_source_fit")) .pilot_oracle_source_scores(fit,newdata) else {
    prototype_source_scores(fit,newdata)
  }
}

.pilot_planning_config_identity <- function(config) {
  fields <- c("n_S","x","M","n_H","lambda","kappa","rho_min","xi","n_cc_cap",
    "alpha_star","r_L","r_U","covariates","quantile_type","glm_control","firth_control",
    "manuscript_commit")
  config[fields]
}

.pilot_oracle_planning_environment <- function() {
  # Clone only the public planning function and its weight dependency. Their
  # bodies are unchanged; no binding in the production/global engine is edited.
  env <- new.env(parent=environment(plan_ec_information))
  env$fit_prototype_source <- .pilot_oracle_source_fit
  env$prototype_source_scores <- .pilot_oracle_source_scores
  weights <- source_odds_weights; environment(weights) <- env
  env$source_odds_weights <- weights
  plan <- plan_ec_information; environment(plan) <- env
  list(plan=plan,weights=weights,scores=.pilot_oracle_source_scores)
}

.pilot_reconstruct_predictive_scores <- function(plan,stage1,config,stream,scores) {
  B <- nrow(plan$draws)
  out <- list(reference=rep(list(numeric()),B),innovation=rep(list(NULL),B),
              rng=rep(list(NULL),B),scope="deterministic_same_stream_reconstruction_not_new_draw_bank")
  if (!B || all(plan$draws$state=="not_generated")) return(out)
  z <- scores(plan$fit,stage1)$logit
  s2 <- stats::var(z)
  if (length(z)<2L || !is.finite(s2) || s2<=0) stop("Generated bank has invalid score variance.")
  with_prototype_rng(stream,{
    for (b in seq_len(B)) {
      before <- get(".Random.seed",envir=.GlobalEnv,inherits=FALSE)
      v <- stats::rchisq(1L,df=length(z)-1L)
      sigma2 <- (length(z)-1)*s2/v
      mu <- stats::rnorm(1L,mean(z),sqrt(sigma2/length(z)))
      reference <- stats::rnorm(config$M,mu,sqrt(sigma2))
      after <- get(".Random.seed",envir=.GlobalEnv,inherits=FALSE)
      lower <- if (length(reference)&&all(is.finite(reference))) min(reference) else NA_real_
      upper <- if (length(reference)&&all(is.finite(reference))) max(reference) else NA_real_
      if (!identical(sigma2,plan$draws$sigma2[b]) || !identical(mu,plan$draws$mu[b]) ||
          !identical(lower,plan$draws$lower[b]) || !identical(upper,plan$draws$upper[b])) {
        stop("Saved predictive bank cannot be reconstructed from its original stream.")
      }
      out$reference[[b]] <- reference
      out$innovation[[b]] <- list(chi_square=v,
        standardized_mu=(mu-mean(z))/sqrt(sigma2/length(z)),
        standardized_reference=(reference-mu)/sqrt(sigma2))
      out$rng[[b]] <- list(before=before,after=after)
    }
  })
  out
}

# Purpose: generate one maximum-size predictive draw bank with the SAME Normal
# prediction, screening, truncation and ESS logic. No true-X prediction is used.
# Inputs: baseline-only samples, config (B<=250), named prediction stream/method.
# Output: original planning result plus exact per-pool weight diagnostics.
pilot_source_plan_bank <- function(stage1,historical,config,stream,
    method=c("working","oracle_population_density_ratio")) {
  method <- match.arg(method)
  validate_prototype_config(config)
  if (config$B>250L) stop("This pilot draw bank is capped at B=250.")
  original <- list(plan=plan_ec_information,weights=source_odds_weights,scores=prototype_source_scores)
  provider <- if (method=="working") original else .pilot_oracle_planning_environment()
  audit <- new_prototype_audit(config)
  started <- proc.time()[["elapsed"]]
  out <- provider$plan(stage1,historical,config,stream,audit=audit)
  out$pilot_method <- method; out$B_max <- as.integer(config$B)
  out$planning_config_identity <- .pilot_planning_config_identity(config)
  out$pilot_scope <- "unscreened_population_and_planning_diagnostic_not_final_oracle"
  out$prediction_model <- "unchanged_Normal_logit_score_joint_predictive"
  out$baseline_counts <- c(stage1=nrow(stage1),history=nrow(historical))
  rebuilt <- .pilot_reconstruct_predictive_scores(out,prototype_baseline_view(stage1,config),
                                                 config,stream,provider$scores)
  out$predictive_scores <- rebuilt$reference
  out$predictive_innovations <- rebuilt$innovation
  out$predictive_rng_states <- rebuilt$rng
  out$predictive_score_capture <- rebuilt$scope
  out$draw_weights <- vector("list",nrow(out$draws))
  summaries <- vector("list",nrow(out$draws))
  baseline <- prototype_baseline_view(historical,config)
  for (b in seq_len(nrow(out$draws))) {
    ids <- out$draw_ids[[b]]
    available <- isTRUE(out$draws$available[b])
    weighted <- NULL; reason <- out$draws$reason[b]
    if (available) {
      index <- match(ids,baseline$id)
      if (anyNA(index)) stop("A predictive draw contains a foreign historical ID.")
      weighted <- provider$weights(out$fit,baseline[index,,drop=FALSE],config,"pilot_weight_audit")
      if (!isTRUE(all.equal(weighted$ess,out$draws$ess[b],tolerance=1e-12))) {
        stop("Deterministic weight audit differs from the original draw ESS.")
      }
    }
    out$draw_weights[[b]] <- if (available) c(list(draw_id=b,available=TRUE,reason=NA_character_),weighted) else {
      list(draw_id=b,available=FALSE,reason=reason,ids=ids,ess=NA_real_)
    }
    truncated <- if (available) sum(weighted$raw<weighted$bounds[1L] |
                                     weighted$raw>weighted$bounds[2L]) else NA_integer_
    summaries[[b]] <- data.frame(draw_id=b,n_ec_unique=out$draws$n_ec_unique[b],
      available=available,ess=if (available) weighted$ess else NA_real_,
      lower=if (available) weighted$bounds[1L] else NA_real_,
      upper=if (available) weighted$bounds[2L] else NA_real_,
      truncated_count=truncated,
      truncated_fraction=if (available && length(ids)) truncated/length(ids) else NA_real_,
      reason=if (available) NA_character_ else reason,row.names=NULL)
  }
  out$truncation_draws <- if (length(summaries)) do.call(rbind,summaries) else data.frame()
  out$audit <- list(config=audit$config,events=audit$events)
  out$elapsed_sec <- proc.time()[["elapsed"]]-started
  out
}

# Purpose: evaluate a requested nested prefix without more predictive draws.
# Inputs: saved maximum bank, identical planning config except B, requested B.
# Output: the original plan shape with prefix ESS/credit/CC or explicit fallback.
pilot_source_plan_prefix <- function(bank,config,B) {
  prototype_count(B,"prefix B",1L)
  validate_prototype_config(config)
  if (!is.list(bank) || is.null(bank$B_max) || B>bank$B_max ||
      !all(c("draws","draw_ids","status","reference_size") %in% names(bank)) ||
      bank$reference_size!=config$M) stop("Invalid predictive bank or prefix budget.")
  if (!identical(bank$planning_config_identity,.pilot_planning_config_identity(config))) {
    stop("Prefix planning rules differ from the saved draw bank.")
  }
  config$B <- as.integer(B)
  out <- bank
  if (identical(bank$status,"empty_history")) {
    out$B <- as.integer(B)
    return(out)
  }
  if (nrow(bank$draws)!=bank$B_max || length(bank$draw_ids)!=bank$B_max) {
    stop("The bank must retain every requested predictive slot.")
  }
  out$draws <- bank$draws[seq_len(B),,drop=FALSE]
  out$draw_ids <- bank$draw_ids[seq_len(B)]
  out$draw_weights <- bank$draw_weights[seq_len(B)]
  out$truncation_draws <- bank$truncation_draws[seq_len(B),,drop=FALSE]
  out$predictive_scores <- bank$predictive_scores[seq_len(B)]
  out$predictive_innovations <- bank$predictive_innovations[seq_len(B)]
  out$predictive_rng_states <- bank$predictive_rng_states[seq_len(B)]
  out$B <- as.integer(B)
  result <- tryCatch(prototype_summarize_ess(out$draws,config),tsah_numerical_failure=identity)
  if (inherits(result,"tsah_numerical_failure")) {
    out$planning_ess <- NA_real_; out$ec_credit <- 0
    out$n_cc_plan <- config$M; out$status <- "numerical_fallback"
    # A score variance failure precedes all draws; preserve its concrete cause.
    out$reason <- if (all(out$draws$state=="not_generated") && !is.null(bank$reason)) bank$reason else conditionMessage(result)
  } else {
    out$planning_ess <- result; out$ec_credit <- result
    out$n_cc_plan <- prototype_cc_requirement(config$M,config$rho_min,result)
    out$status <- "available"; out["reason"] <- list(NULL)
  }
  out
}

# Purpose: compare a fitted working score with known population ratio on held-out
# covariates. Inputs: working fit/evaluation sample/lambda and matching counts.
# Output: row-level errors on the SAME density-ratio scale, no outcome analysis.
pilot_source_score_diagnostics <- function(fit,evaluation,lambda,n_trial,n_history) {
  oracle <- oracle_population_density_ratio(evaluation,lambda,n_trial,n_history)
  if (!is.null(fit) && !inherits(fit,"prototype_source_fit")) stop("Expected working source fit or explicit unavailable NULL.")
  scores <- if (is.null(fit)) NULL else tryCatch(prototype_source_scores(fit,evaluation),
                                               tsah_numerical_failure=identity)
  available <- !is.null(scores) && !inherits(scores,"tsah_numerical_failure")
  reason <- if (is.null(scores)) "working_source_fit_unavailable" else if (!available) conditionMessage(scores) else NA_character_
  if (!available) scores <- list(logit=rep(NA_real_,nrow(evaluation)),prob=rep(NA_real_,nrow(evaluation)))
  working_log_ratio <- scores$logit-log(n_trial/n_history)
  out <- data.frame(row_id=if ("id" %in% names(evaluation)) evaluation$id else as.character(seq_len(nrow(evaluation))),
    oracle,working_source_logit=scores$logit,working_source_prob=scores$prob,
    working_log_ratio=working_log_ratio,log_ratio_error=working_log_ratio-oracle$log_ratio,
    source_logit_error=scores$logit-oracle$source_logit,
    source_probability_error=scores$prob-oracle$source_prob,
    stringsAsFactors=FALSE)
  out$working_source_status <- if (available) "available" else "unavailable"
  out$working_source_reason <- reason
  out$id <- out$row_id
  if ("evaluation_source" %in% names(evaluation)) out$evaluation_source <- evaluation$evaluation_source
  out
}
