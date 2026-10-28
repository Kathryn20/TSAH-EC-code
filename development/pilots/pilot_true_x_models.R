# Batch 10 only: conditional true-X planning reference. Manuscript 3862145,
# Section 7 trial F and Section 5/Supplement S3 screening/weights/ESS rules.
# No fitting, outcome generation, recruitment or final analysis is performed.

# Purpose: save one physical bank of iid F_trial reference baselines.
# Input: explicit B/M, one registered CMRG state and packet/stream identity.
# Output: baseline-only cohorts, unique row IDs and per-cohort RNG provenance.
true_x_generate_bank <- function(config,stream,packet_id,numeric_stream) {
  validate_prototype_config(config)
  if (config$B>250L || !is.character(packet_id) || length(packet_id)!=1L ||
      !grepl("^[[:alnum:]_]+$",packet_id)) stop("Invalid true-X bank budget or packet identity.")
  prototype_count(numeric_stream,"numeric_stream",1L)
  B <- as.integer(config$B); M <- as.integer(config$M)
  cohorts <- rng <- vector("list",B)
  started <- proc.time()[["elapsed"]]
  with_prototype_rng(stream,{
    for (b in seq_len(B)) {
      before <- get(".Random.seed",envir=.GlobalEnv,inherits=FALSE)
      prefix <- sprintf("TX10_%s_stream%02d_draw%05d",packet_id,numeric_stream,b)
      cohorts[[b]] <- .prototype_draw_baselines(M,prefix,shifted=rep(FALSE,M))
      rng[[b]] <- list(before=before,after=get(".Random.seed",envir=.GlobalEnv,inherits=FALSE))
    }
  })
  out <- list(schema="tsah_true_x_bank_v1",packet_id=packet_id,
    numeric_stream=as.integer(numeric_stream),B_max=B,M=M,cohorts=cohorts,
    rng_states=rng,stream=stream,dgp="F_trial_primary_6_independent",
    distribution=list(binary_probability=c(X1=.15,X2=.5,X3=.5),
      normal_mean=c(X4=-5,X5=0,X6=0),normal_sd=c(X4=.1,X5=.25,X6=.25),
      mutually_independent=TRUE),
    n_baseline_rows=as.integer(B*M),outcome_information_used=FALSE,
    actual_trial_enrollment=0L,elapsed_sec=proc.time()[["elapsed"]]-started)
  out$signature <- .simulation_signature(out)
  .true_x_validate_bank(out,config)
  out
}

.true_x_validate_bank <- function(xbank,config) {
  expected_distribution <- list(binary_probability=c(X1=.15,X2=.5,X3=.5),
    normal_mean=c(X4=-5,X5=0,X6=0),normal_sd=c(X4=.1,X5=.25,X6=.25),
    mutually_independent=TRUE)
  if (!is.list(xbank) || !identical(xbank$schema,"tsah_true_x_bank_v1") ||
      !identical(xbank$signature,.simulation_signature(xbank[setdiff(names(xbank),"signature")])) ||
      !identical(xbank$dgp,"F_trial_primary_6_independent") ||
      !identical(xbank$distribution,expected_distribution) ||
      !identical(xbank$outcome_information_used,FALSE) ||
      !identical(xbank$actual_trial_enrollment,0L) ||
      xbank$B_max!=config$B || xbank$B_max<1L || xbank$B_max>250L ||
      xbank$M!=config$M || length(xbank$cohorts)!=xbank$B_max ||
      length(xbank$rng_states)!=xbank$B_max ||
      xbank$n_baseline_rows!=xbank$B_max*xbank$M) stop("Invalid or modified physical true-X bank.")
  ids <- vector("list",xbank$B_max)
  for (b in seq_len(xbank$B_max)) {
    x <- xbank$cohorts[[b]]
    validate_prototype_baselines(x,config)
    if (nrow(x)!=config$M || !identical(names(x),c("id",config$covariates))) {
      stop("True-X cohorts must contain exactly M baseline-only rows.")
    }
    ids[[b]] <- x$id
    state <- xbank$rng_states[[b]]
    if (!is.list(state) || !identical(names(state),c("before","after")) ||
        !is.integer(state$before) || !is.integer(state$after) ||
        length(state$before)!=7L || length(state$after)!=7L ||
        anyNA(c(state$before,state$after)) ||
        (b==1L && !identical(state$before,xbank$stream)) ||
        (b>1L && !identical(state$before,xbank$rng_states[[b-1L]]$after))) {
      stop("Missing or inconsistent true-X RNG provenance.")
    }
  }
  if (anyDuplicated(unlist(ids,use.names=FALSE))) stop("True-X reference row IDs are not unique.")
  invisible(TRUE)
}

# Purpose: expose the unchanged range-plus-radius rule and its two masks.
# Input: reference/history logit scores, frozen radius and original history IDs.
# Output: row-aligned masks/distances and selected IDs in original source order.
true_x_screening_details <- function(reference,z_history,radius,ids) {
  if (!is.character(ids) || length(ids)!=length(z_history) || anyNA(ids) ||
      any(!nzchar(ids)) || anyDuplicated(ids)) stop("Invalid historical row identity for screening audit.")
  selected <- prototype_support_indices(reference,z_history,radius,"true_x_planning")
  distance <- vapply(z_history,function(z)min(abs(z-reference)),numeric(1))
  lower <- min(reference); upper <- max(reference)
  range_mask <- z_history>=lower & z_history<=upper
  radius_mask <- distance<=radius
  intersection <- range_mask & radius_mask
  if (!identical(which(intersection),selected)) stop("Screening audit disagrees with design rule.")
  list(lower=lower,upper=upper,radius=radius,nearest_distance=distance,
    range_mask=range_mask,radius_mask=radius_mask,intersection_mask=intersection,
    selected_indices=selected,selected_ids=ids[selected])
}

# Purpose: change only predictive reference scores to g(X), X~known F_trial.
# Input: one frozen Batch 9 score provider, identical config and physical X bank.
# Output: score/planning view with all masks, weights, ESS and unseen-tail IDs.
# Point masses are mathematically valid here; no Normal-model jitter is added.
true_x_plan_bank <- function(frozen_provider,config,xbank) {
  validate_prototype_config(config)
  .true_x_validate_bank(xbank,config)
  frozen <- frozen_provider
  .prediction_validate_provider(frozen,frozen$stage1,frozen$historical,config,frozen$provider)
  if (any(unlist(lapply(xbank$cohorts,`[[`,"id"),use.names=FALSE) %in%
      c(frozen$stage1$id,frozen$historical$id))) stop("True-X reference IDs overlap observed source IDs.")
  engine <- .prediction_provider_environment(frozen)
  B <- as.integer(config$B); audit <- new_prototype_audit(config)
  started <- proc.time()[["elapsed"]]
  out <- list(planning_ess=NA_real_,ec_credit=0,n_cc_plan=config$M,
    status="numerical_fallback",reason=frozen$reason,fit=frozen$fit,
    draws=.prediction_draw_table(B),draw_ids=rep(list(character()),B),reference_size=config$M,
    score_radius=frozen$radius,predictive_scores=rep(list(numeric()),B),
    predictive_indices=rep(list(integer()),B),predictive_weights=rep(list(numeric()),B),
    predictive_innovations=rep(list(NULL),B),predictive_rng_states=xbank$rng_states,
    screening_details=rep(list(NULL),B),draw_weights=rep(list(NULL),B),
    outside_observed_ids=rep(list(character()),B),outside_observed_weight_share=rep(NA_real_,B),
    reference_row_ids=lapply(xbank$cohorts,`[[`,"id"))
  if (identical(frozen$status,"empty_history")) {
    out$status <- "empty_history"; out$planning_ess <- 0
    out$draws <- out$draws[FALSE,,drop=FALSE]
    for (name in c("draw_ids","predictive_scores","predictive_indices","predictive_weights",
      "predictive_innovations","predictive_rng_states","screening_details","draw_weights",
      "outside_observed_ids","reference_row_ids")) out[[name]] <- list()
    out$outside_observed_weight_share <- numeric()
  } else if (identical(frozen$status,"available")) {
    observed_lower <- min(frozen$z_trial); observed_upper <- max(frozen$z_trial)
    for (b in seq_len(B)) {
      selected <- FALSE; ids <- character(); reference <- numeric(); detail <- NULL
      weighted <- NULL
      one <- tryCatch({
        reference <- engine$scores(frozen$fit,xbank$cohorts[[b]])$logit
        if (length(reference)!=config$M) stop("True-X provider returned a misaligned score vector.")
        detail <- true_x_screening_details(reference,frozen$z_history,frozen$radius,frozen$historical$id)
        ids <- detail$selected_ids; selected <- TRUE
        weighted <- engine$weights(frozen$fit,frozen$historical[detail$selected_indices,,drop=FALSE],
          config,"true_x_planning",audit=audit)
        list(available=TRUE,ess=weighted$ess,state=if(length(ids))"weighted_pool" else "empty_pool",
          reason=NA_character_)
      },tsah_numerical_failure=function(e)list(available=FALSE,ess=NA_real_,state="unavailable",
        reason=conditionMessage(e)))
      out$predictive_scores[[b]] <- reference
      out$screening_details[b] <- list(detail)
      out$draw_ids[[b]] <- ids
      out$draws[b,c("n_ec_unique","ess","available","state","lower","upper","radius","reason")] <-
        list(if(selected)length(ids) else NA_integer_,one$ess,one$available,one$state,
          if(length(reference))min(reference) else NA_real_,
          if(length(reference))max(reference) else NA_real_,frozen$radius,one$reason)
      out$draw_weights[[b]] <- if(one$available) {
        c(list(draw_id=b,available=TRUE,reason=NA_character_),weighted)
      } else list(draw_id=b,available=FALSE,reason=one$reason,ids=ids,ess=NA_real_)
      if (one$available) {
        zh <- frozen$z_history[detail$selected_indices]
        outside <- zh<observed_lower | zh>observed_upper
        out$outside_observed_ids[[b]] <- ids[outside]
        out$outside_observed_weight_share[b] <- if(length(ids))sum(weighted$weights[outside])/sum(weighted$weights) else 0
      }
      audit_event(audit,"true_x_planning","predictive_draw",list(draw_id=b,state=one$state,
        ess=one$ess,n_ec_unique=out$draws$n_ec_unique[b],reason=one$reason))
    }
    summary <- tryCatch(prototype_summarize_ess(out$draws,config),tsah_numerical_failure=identity)
    if (inherits(summary,"tsah_numerical_failure")) out$reason <- conditionMessage(summary) else {
      out$planning_ess <- summary; out$ec_credit <- summary
      out$n_cc_plan <- prototype_cc_requirement(config$M,config$rho_min,summary)
      out$status <- "available"; out["reason"] <- list(NULL)
    }
  }
  out$truncation_draws <- if (nrow(out$draws)) do.call(rbind,lapply(seq_len(B),function(b) {
    w <- out$draw_weights[[b]]; ok <- isTRUE(out$draws$available[b])
    truncated <- if(ok)sum(w$raw<w$bounds[1L] | w$raw>w$bounds[2L]) else NA_integer_
    data.frame(draw_id=b,n_ec_unique=out$draws$n_ec_unique[b],available=ok,
      ess=out$draws$ess[b],lower=if(ok)w$bounds[1L] else NA_real_,upper=if(ok)w$bounds[2L] else NA_real_,
      truncated_count=truncated,truncated_fraction=if(ok&&length(w$ids))truncated/length(w$ids) else NA_real_,
      reason=if(ok)NA_character_ else out$draws$reason[b],row.names=NULL)
  })) else data.frame()
  out$pilot_method <- frozen$provider; out$prediction_method <- "true_x"
  out$B_max <- B; out$planning_config_identity <- .pilot_planning_config_identity(config)
  out$pilot_scope <- "DGP_informed_conditional_planning_benchmark_only_not_final_oracle"
  out$prediction_model <- "iid_true_trial_X_scored_by_frozen_provider"
  out$baseline_counts <- c(stage1=nrow(frozen$stage1),history=nrow(frozen$historical))
  out$frozen_provider_status <- frozen$status; out$frozen_provider_signature <- frozen$signature
  out$source_fit_uncertainty_included <- FALSE
  out$prediction_distribution_state <- if(frozen$status!="available")frozen$status else {
    if(var(frozen$z_trial)==0)"point_mass_scores" else "nondegenerate_scores"
  }
  out$predictive_score_capture <- "deterministic_score_view_of_shared_physical_X_bank"
  out$xbank_signature <- xbank$signature
  out$xbank_identity <- list(packet_id=xbank$packet_id,numeric_stream=xbank$numeric_stream,
    dgp=xbank$dgp,n_baseline_rows=xbank$n_baseline_rows)
  out$outcome_information_used <- FALSE
  out$audit <- list(config=audit$config,events=audit$events)
  out$elapsed_sec <- proc.time()[["elapsed"]]-started
  out
}

# Purpose: summarize a nested saved true-X prefix without any new X or RNG.
# Input: B<=B_max and unchanged rules; output: cropped scores/IDs/masks/weights.
true_x_plan_prefix <- function(bank,config,B) {
  if (!identical(bank$prediction_method,"true_x")) stop("Expected a true-X planning bank.")
  out <- prediction_plan_prefix(bank,config,B)
  for (name in c("screening_details","outside_observed_ids","reference_row_ids")) {
    out[[name]] <- if(identical(bank$status,"empty_history"))list() else bank[[name]][seq_len(B)]
  }
  out$outside_observed_weight_share <- if(identical(bank$status,"empty_history"))numeric() else bank$outside_observed_weight_share[seq_len(B)]
  out
}
