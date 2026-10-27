# Pilot-only predictive-score alternatives. Manuscript 3862145, Section 5 and
# Supplement S3 remain the unchanged reference; empirical/BB are experimental.
# No recruitment, final-analysis, calibration or validation controller is loaded.

# Purpose: condition every prediction alternative on exactly one baseline fit.
# Input: Stage 1/history baselines and planning config/provider.
# Output: frozen scores/radius/fit or explicit empty/unavailable source state.
prediction_freeze_provider <- function(stage1, historical, config,
    provider=c("working","oracle_population_density_ratio"),fit=NULL) {
  provider <- match.arg(provider)
  validate_prototype_config(config)
  stage1 <- prototype_baseline_view(stage1,config)
  historical <- prototype_baseline_view(historical,config)
  if (nrow(stage1)!=config$n_S || any(stage1$id %in% historical$id)) {
    stop("Prediction provider requires n_S Stage 1 rows and distinct source IDs.")
  }
  out <- structure(list(provider=provider,stage1=stage1,historical=historical,
    planning_config_identity=.pilot_planning_config_identity(config),fit=NULL,
    z_trial=numeric(),z_history=numeric(),radius=NA_real_,status="empty_history",
    reason="no_historical_candidates",outcome_information_used=FALSE),
    class="prediction_frozen_provider")
  seal <- function(value) {
    value$signature <- .simulation_signature(unclass(value))
    value
  }
  if (!nrow(historical)) return(seal(out))
  if (!is.null(fit) && !inherits(fit,if(provider=="working")"prototype_source_fit" else "pilot_oracle_source_fit")) {
    stop("Supplied frozen fit does not match the requested score provider.")
  }
  out <- tryCatch({
    out$fit <- if (!is.null(fit)) fit else if (provider=="working") {
      fit_prototype_source(stage1,historical,config,"planning")
    } else .pilot_oracle_source_fit(stage1,historical,config,"planning")
    if (out$fit$n_trial!=nrow(stage1) || out$fit$n_historical!=nrow(historical) ||
        (provider=="oracle_population_density_ratio" && out$fit$lambda!=config$lambda)) {
      stop("Supplied fit has incompatible source counts or mixture specification.")
    }
    out$z_trial <- pilot_source_scores(out$fit,stage1)$logit
    out$z_history <- pilot_source_scores(out$fit,historical)$logit
    out$radius <- prototype_support_radius(out$z_trial,out$z_history,"planning")
    out$status <- "available"; out["reason"] <- list(NULL)
    out
  },tsah_numerical_failure=function(e) {
    out$status <- "unavailable"; out$reason <- conditionMessage(e); out
  })
  seal(out)
}

.prediction_validate_provider <- function(frozen,stage1,historical,config,provider) {
  if (!inherits(frozen,"prediction_frozen_provider") ||
      !identical(frozen$signature,.simulation_signature(unclass(frozen)[setdiff(names(frozen),"signature")])) ||
      !identical(frozen$provider,provider) ||
      !identical(frozen$stage1,prototype_baseline_view(stage1,config)) ||
      !identical(frozen$historical,prototype_baseline_view(historical,config)) ||
      !identical(frozen$planning_config_identity,.pilot_planning_config_identity(config))) {
    stop("Prediction inputs/rules differ from the frozen baseline provider.")
  }
  if (identical(frozen$status,"available") &&
      (!identical(frozen$z_trial,pilot_source_scores(frozen$fit,frozen$stage1)$logit) ||
       !identical(frozen$z_history,pilot_source_scores(frozen$fit,frozen$historical)$logit) ||
       !identical(frozen$radius,prototype_support_radius(frozen$z_trial,frozen$z_history,"planning")))) {
    stop("Frozen fit, scores or radius were modified inconsistently.")
  }
  invisible(TRUE)
}

.prediction_provider_environment <- function(frozen) {
  env <- new.env(parent=environment(plan_ec_information))
  env$fit_prototype_source <- function(trial,historical,config,stage,audit=NULL,faults=list()) {
    if (!identical(frozen$status,"available")) {
      stop_prototype_numerical(stage,frozen$reason)
    }
    audit_event(audit,stage,"frozen_source_provider_reused",
      list(provider=frozen$provider,outcome_information_used=FALSE))
    frozen$fit
  }
  env$prototype_source_scores <- pilot_source_scores
  weights <- source_odds_weights; environment(weights) <- env
  env$source_odds_weights <- weights
  plan <- plan_ec_information; environment(plan) <- env
  list(plan=plan,weights=weights,scores=pilot_source_scores)
}

.prediction_draw_table <- function(B) {
  data.frame(draw_id=seq_len(B),n_ec_unique=rep(NA_integer_,B),ess=rep(NA_real_,B),
    available=rep(FALSE,B),state=rep("not_generated",B),mu=rep(NA_real_,B),
    sigma2=rep(NA_real_,B),lower=rep(NA_real_,B),upper=rep(NA_real_,B),
    radius=rep(NA_real_,B),reason=rep(NA_character_,B),stringsAsFactors=FALSE)
}

# Purpose: generate one frozen maximum planning bank while changing prediction only.
# Input: baselines/config, named RNG state, provider and explicit prediction method.
# Output: every score/parameter/index/weight/RNG state and the original planning
# state shape; Normal uses the original planner body and identical random draws.
prediction_plan_bank <- function(stage1,historical,config,stream,
    provider=c("working","oracle_population_density_ratio"),
    prediction=c("normal","empirical","bayesian_bootstrap"),frozen_provider=NULL) {
  provider <- match.arg(provider); prediction <- match.arg(prediction)
  validate_prototype_config(config)
  if (config$B>250L) stop("Prediction-pilot banks are capped at B=250.")
  if (is.null(frozen_provider)) frozen_provider <- prediction_freeze_provider(stage1,historical,config,provider)
  .prediction_validate_provider(frozen_provider,stage1,historical,config,provider)
  stage1 <- frozen_provider$stage1; historical <- frozen_provider$historical
  engine <- .prediction_provider_environment(frozen_provider)
  audit <- new_prototype_audit(config)
  started <- proc.time()[["elapsed"]]
  B <- as.integer(config$B)
  # Normal delegates to the unchanged implementation, including its zero-variance
  # fallback. Reconstruction below repeats the SAME stream solely for capture.
  if (prediction=="normal") {
    out <- engine$plan(stage1,historical,config,stream,audit=audit)
    rebuilt <- .pilot_reconstruct_predictive_scores(out,stage1,config,stream,engine$scores)
    out$predictive_scores <- rebuilt$reference
    out$predictive_innovations <- rebuilt$innovation
    out$predictive_rng_states <- rebuilt$rng
    out$predictive_score_capture <- rebuilt$scope
    out$predictive_indices <- rep(list(integer()),nrow(out$draws))
    out$predictive_weights <- rep(list(numeric()),nrow(out$draws))
  } else {
    out <- list(planning_ess=NA_real_,ec_credit=0,n_cc_plan=config$M,
      status="numerical_fallback",reason=frozen_provider$reason,fit=frozen_provider$fit,
      draws=.prediction_draw_table(B),draw_ids=rep(list(character()),B),reference_size=config$M)
    out$predictive_scores <- rep(list(numeric()),B)
    out$predictive_innovations <- rep(list(NULL),B)
    out$predictive_rng_states <- rep(list(NULL),B)
    out$predictive_indices <- rep(list(integer()),B)
    out$predictive_weights <- rep(list(numeric()),B)
    out$predictive_score_capture <- "direct_generation_not_reconstruction"
    if (frozen_provider$status=="empty_history") {
      out$status <- "empty_history"; out$planning_ess <- 0
      out$draws <- out$draws[FALSE,,drop=FALSE]; out$draw_ids <- list()
      for (name in c("predictive_scores","predictive_innovations","predictive_rng_states",
                     "predictive_indices","predictive_weights")) out[[name]] <- list()
    } else if (frozen_provider$status=="available") {
      z <- frozen_provider$z_trial; radius <- frozen_provider$radius
      out$score_radius <- radius
      with_prototype_rng(stream, {
        for (b in seq_len(B)) {
          before <- get(".Random.seed",envir=.GlobalEnv,inherits=FALSE)
          # One distribution draw per entire future cohort. In particular BB
          # does NOT redraw a Dirichlet vector for each future observation.
          gamma <- if (prediction=="bayesian_bootstrap") stats::rgamma(length(z),shape=1) else numeric()
          probabilities <- if (prediction=="empirical") rep(1/length(z),length(z)) else gamma/sum(gamma)
          if (any(!is.finite(probabilities)) || any(probabilities<0) ||
              !is.finite(sum(probabilities)) || sum(probabilities)<=0) {
            stop_prototype_numerical("planning","unavailable_predictive_probabilities")
          }
          index <- sample.int(length(z),size=config$M,replace=TRUE,prob=probabilities)
          reference <- z[index]
          after <- get(".Random.seed",envir=.GlobalEnv,inherits=FALSE)
          out$predictive_scores[[b]] <- reference
          out$predictive_indices[[b]] <- index
          out$predictive_weights[[b]] <- probabilities
          out$predictive_innovations[[b]] <- list(dirichlet_gamma=gamma,
            distribution_draws_per_cohort=if(prediction=="bayesian_bootstrap")1L else 0L)
          out$predictive_rng_states[[b]] <- list(before=before,after=after)
          ids <- character(); selected <- FALSE
          one <- tryCatch({
            selected_index <- prototype_support_indices(reference,frozen_provider$z_history,radius,"planning")
            ids <- historical$id[selected_index]; selected <- TRUE
            info <- engine$weights(out$fit,historical[selected_index,,drop=FALSE],config,"planning",audit=audit)
            list(ess=info$ess,available=TRUE,state=if(length(ids))"weighted_pool" else "empty_pool",reason=NA_character_)
          },tsah_numerical_failure=function(e) list(ess=NA_real_,available=FALSE,
            state="unavailable",reason=conditionMessage(e)))
          out$draws[b,c("n_ec_unique","ess","available","state","lower","upper","radius","reason")] <-
            list(if(selected)length(ids) else NA_integer_,one$ess,one$available,one$state,
              min(reference),max(reference),radius,one$reason)
          out$draw_ids[[b]] <- ids
          audit_event(audit,"planning","predictive_draw",list(draw_id=b,state=one$state,
            ess=one$ess,n_ec_unique=out$draws$n_ec_unique[b],reason=one$reason))
        }
      })
      summarized <- tryCatch(prototype_summarize_ess(out$draws,config),tsah_numerical_failure=identity)
      if (inherits(summarized,"tsah_numerical_failure")) {
        out$reason <- conditionMessage(summarized)
      } else {
        out$planning_ess <- summarized; out$ec_credit <- summarized
        out$n_cc_plan <- prototype_cc_requirement(config$M,config$rho_min,summarized)
        out$status <- "available"; out["reason"] <- list(NULL)
      }
    }
  }
  out$pilot_method <- provider; out$prediction_method <- prediction
  out$B_max <- B; out$planning_config_identity <- .pilot_planning_config_identity(config)
  out$pilot_scope <- "prediction_planning_only_not_design_selection_or_final_oracle"
  out$prediction_model <- switch(prediction,normal="unchanged_Normal_logit_score_joint_predictive",
    empirical="fixed_equal_weight_empirical_predictive",bayesian_bootstrap="shared_Dirichlet_1_Bayesian_bootstrap_predictive")
  out$baseline_counts <- c(stage1=nrow(stage1),history=nrow(historical))
  out$frozen_provider_status <- frozen_provider$status
  out$frozen_provider_signature <- frozen_provider$signature
  out$prediction_distribution_state <- if (frozen_provider$status!="available") frozen_provider$status else {
    if (stats::var(frozen_provider$z_trial)==0) "point_mass_scores" else "nondegenerate_scores"
  }
  out$source_fit_uncertainty_included <- FALSE
  out$draw_weights <- vector("list",nrow(out$draws))
  rows <- vector("list",nrow(out$draws))
  for (b in seq_len(nrow(out$draws))) {
    ids <- out$draw_ids[[b]]; available <- isTRUE(out$draws$available[b])
    weighted <- NULL
    if (available) {
      matched <- match(ids,historical$id)
      if (anyNA(matched)) stop("Prediction draw contains unknown historical IDs.")
      weighted <- engine$weights(out$fit,historical[matched,,drop=FALSE],config,"prediction_weight_audit")
      if (!isTRUE(all.equal(weighted$ess,out$draws$ess[b],tolerance=1e-12))) {
        stop("Prediction audit weights differ from the original draw ESS.")
      }
    }
    out$draw_weights[[b]] <- if(available)c(list(draw_id=b,available=TRUE,reason=NA_character_),weighted) else {
      list(draw_id=b,available=FALSE,reason=out$draws$reason[b],ids=ids,ess=NA_real_)
    }
    truncated <- if (available) sum(weighted$raw<weighted$bounds[1L] | weighted$raw>weighted$bounds[2L]) else NA_integer_
    rows[[b]] <- data.frame(draw_id=b,n_ec_unique=out$draws$n_ec_unique[b],available=available,
      ess=if(available)weighted$ess else NA_real_,lower=if(available)weighted$bounds[1L] else NA_real_,
      upper=if(available)weighted$bounds[2L] else NA_real_,truncated_count=truncated,
      truncated_fraction=if(available&&length(ids))truncated/length(ids) else NA_real_,
      reason=if(available)NA_character_ else out$draws$reason[b],row.names=NULL)
  }
  out$truncation_draws <- if(length(rows))do.call(rbind,rows) else data.frame()
  out$audit <- list(config=audit$config,events=audit$events)
  out$elapsed_sec <- proc.time()[["elapsed"]]-started
  out
}

# Purpose: summarize a nested prefix with original ESS/credit/CC rules.
# Input: saved bank, identical planning config and B<=B_max; output: no new draws.
prediction_plan_prefix <- function(bank,config,B) {
  out <- pilot_source_plan_prefix(bank,config,B)
  for (name in c("predictive_indices","predictive_weights")) {
    out[[name]] <- if (identical(bank$status,"empty_history")) list() else bank[[name]][seq_len(B)]
  }
  out
}
