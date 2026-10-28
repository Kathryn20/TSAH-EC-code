# Purpose: diagnose unobserved score tails and EC planning under a fixed provider.
# Input: completed Batch 10 raw X/score banks and immutable Batch 9 banks.
# Output: conditional descriptive tables and replayable screening audits, no RNG.
# Basis: manuscript 3862145, Section 5/Supplement S3; true-X is a DGP-informed
# diagnostic benchmark and is not a replacement design or prediction-method winner.

# Purpose: exact trial-score law of the frozen six-main-effect working model.
# Input: fitted model with original centering/scaling. Output: eight conditional
# Normal components; zero variance remains a point mass, without jitter.
working_trial_score_components <- function(fit) {
  wanted <- paste0("X",1:6)
  if(!inherits(fit,"prototype_source_fit") ||
     !setequal(fit$covariates,wanted) || length(fit$covariates)!=6L ||
     length(fit$model$coefficients)!=7L || any(!is.finite(fit$model$coefficients)) ||
     !all(wanted %in% names(fit$center)) || !all(wanted %in% names(fit$scale)) ||
     any(!is.finite(fit$center[wanted])) || any(!is.finite(fit$scale[wanted])) ||
     any(fit$scale[wanted]<=0)) stop("Exact working CDF needs the frozen six-main-effect fit.")
  beta <- stats::setNames(as.numeric(fit$model$coefficients[-1L]),fit$covariates)
  slope <- beta[wanted]/fit$scale[wanted]
  intercept <- unname(fit$model$coefficients[1L]-sum(slope*fit$center[wanted]))
  out <- expand.grid(X1=0:1,X2=0:1,X3=0:1,KEEP.OUT.ATTRS=FALSE)
  probabilities <- c(.15,.50,.50)
  out$probability <- apply(out,1L,function(x)prod(stats::dbinom(x,1,probabilities)))
  out$mean <- intercept+drop(as.matrix(out[wanted[1:3]])%*%slope[1:3])+slope["X4"]*(-5)
  out$sd <- sqrt(sum((slope[4:6]*c(.10,.25,.25))^2))
  out$point_mass <- out$sd==0
  attr(out,"conditional_on") <- "fixed fitted Source PS including original center and scale"
  out
}

# strict=TRUE is P(Z<z), otherwise P(Z<=z). The distinction matters at atoms.
working_trial_score_cdf <- function(z,fit,strict=FALSE) {
  if(!is.numeric(z)||anyNA(z)||!is.logical(strict)||length(strict)!=1L||is.na(strict)) {
    stop("CDF evaluation requires numeric nonmissing cutoffs and explicit strict flag.")
  }
  components <- working_trial_score_components(fit)
  value <- numeric(length(z))
  for(i in seq_len(nrow(components))) {
    one <- components[i,,drop=FALSE]
    probability <- if(one$sd==0) {
      if(strict) as.numeric(one$mean<z) else as.numeric(one$mean<=z)
    } else stats::pnorm(z,one$mean,one$sd)
    value <- value+one$probability*probability
  }
  pmin(1,pmax(0,value))
}

.true_x_quantiles <- function(x) {
  stats::setNames(if(length(x))as.numeric(stats::quantile(x,c(.01,.05,.5,.95,.99),names=FALSE,type=7)) else rep(NA_real_,5),
    c("q01","q05","q50","q95","q99"))
}
.true_x_ecdf <- function(q,sorted,strict=FALSE) {
  if(!length(sorted)||any(!is.finite(sorted))||is.unsorted(sorted)) stop("CDF evaluator must be sorted finite scores.")
  findInterval(q,sorted,left.open=strict)/length(sorted)
}
.true_x_safe_mean <- function(x) if(length(x)&&all(is.finite(x)))mean(x) else NA_real_
.true_x_max <- function(x) if(length(x))max(x) else 0
.true_x_min <- function(x) if(length(x))min(x) else NA_real_
.true_x_scalar_reason <- function(x) if(is.null(x))NA_character_ else as.character(x)[1L]

.true_x_load_summary_banks <- function(run) {
  plan <- run$plan; root <- run$output_dir
  if(!all(run$records$status=="completed")) stop("Cannot summarize an unfinished true-X pilot.")
  prior <- readRDS(file.path(plan$input_root,"checkpoint.rds"))
  inherited <- plan$inherited_tasks
  all <- list()
  for(i in seq_len(nrow(inherited))) {
    task <- inherited[i,,drop=FALSE]; path <- file.path(plan$input_root,"banks",paste0(task$task_id,".rds"))
    j <- match(task$task_id,prior$records$task_id)
    artifact <- readRDS(path)
    if(is.na(j)||prior$records$status[j]!="completed" ||
       !identical(unname(tools::md5sum(path)),prior$records$checkpoint_md5[j]) ||
       !identical(artifact$status,"completed") || !identical(artifact$task_id,task$task_id)) stop("Modified inherited bank: ",task$task_id)
    meta <- data.frame(task_id=task$task_id,packet_id=task$packet_id,provider=task$provider,
      prediction=task$prediction,numeric_stream=as.integer(task$numeric_stream),B_max=as.integer(task$B_max),
      origin="batch9_inherited_read_only",stringsAsFactors=FALSE)
    all[[task$task_id]] <- list(meta=meta,bank=artifact$value,path=path,
      bank_md5=unname(tools::md5sum(path)),elapsed_sec=prior$records$elapsed_sec[j])
  }
  tasks <- plan$tasks[plan$tasks$kind=="score_bank",,drop=FALSE]
  for(i in seq_len(nrow(tasks))) {
    task <- tasks[i,,drop=FALSE]; path <- file.path(root,"banks",paste0(task$task_id,".rds"))
    j <- match(task$task_id,run$records$task_id)
    artifact <- readRDS(path)
    if(is.na(j)||!identical(unname(tools::md5sum(path)),run$records$checkpoint_md5[j]) ||
       !identical(artifact$status,"completed") || !identical(artifact$task_id,task$task_id)) stop("Modified true-X score bank: ",task$task_id)
    meta <- data.frame(task_id=task$task_id,packet_id=task$packet_id,provider=task$provider,
      prediction="true_x",numeric_stream=as.integer(task$numeric_stream),B_max=as.integer(task$B_max),
      origin="batch10_true_x_new",stringsAsFactors=FALSE)
    all[[task$task_id]] <- list(meta=meta,bank=artifact$value,path=path,
      bank_md5=unname(tools::md5sum(path)),elapsed_sec=run$records$elapsed_sec[j])
  }
  if(length(all)!=48L) stop("Expected 36 inherited and 12 true-X score banks.")
  all
}

# No data generation: the evaluator for stream j is exactly the other two saved
# true-X streams (70000 rows). Evaluators overlap across j; no independence claim.
summarize_true_x_pilot <- function(run) {
  plan <- run$plan; root <- run$output_dir; cfg <- plan$config
  banks <- .true_x_load_summary_banks(run)
  tables <- list(); cohort_rows <- prefix_rows <- score_rows <- heldout <- reference <- frequencies <- list()
  dir.create(file.path(root,"derived_inherited"),showWarnings=FALSE)
  evals <- list()
  for(packet in c("packet01","packet02")) for(provider in c("working","oracle_population_density_ratio")) {
    fp <- plan$frozen_providers[[paste(packet,provider,sep="__")]]
    observed <- range(fp$z_trial)
    for(j in 1:3) {
      other <- setdiff(1:3,j)
      ids <- vapply(other,function(k)paste(packet,provider,"true_x",k,sep="__"),character(1))
      ez <- unlist(lapply(ids,function(id)banks[[id]]$bank$predictive_scores),use.names=FALSE)
      if(length(ez)!=70000L) stop("Cross-stream evaluation set must contain exactly 70000 scores.")
      sorted <- sort(ez); key <- paste(packet,provider,j,sep="__")
      evals[[key]] <- list(sorted=sorted,stream_ids=paste(other,collapse=":"),task_ids=paste(ids,collapse="|"))
      p_lower <- .true_x_ecdf(observed[1L],sorted,TRUE)
      p_upper <- 1-.true_x_ecdf(observed[2L],sorted,FALSE)
      exact_lower <- if(provider=="working")working_trial_score_cdf(observed[1L],fp$fit,TRUE) else NA_real_
      exact_upper <- if(provider=="working")1-working_trial_score_cdf(observed[2L],fp$fit) else NA_real_
      total <- p_lower+p_upper
      reference[[length(reference)+1L]] <- data.frame(packet_id=packet,provider=provider,numeric_stream=j,
        observed_lower=observed[1L],observed_upper=observed[2L],evaluator_streams=paste(other,collapse=":"),
        evaluator_task_ids=paste(ids,collapse="|"),evaluator_n=length(ez),
        cross_eval_lower_tail_mass=p_lower,cross_eval_upper_tail_mass=p_upper,cross_eval_outside_mass=total,
        analytic_lower_tail_mass=exact_lower,analytic_upper_tail_mass=exact_upper,
        analytic_outside_mass=exact_lower+exact_upper,
        iid_true_x_any_outside_probability_mc=if(total>=1)1 else -expm1(cfg$M*log1p(-total)),
        iid_true_x_any_outside_probability_exact=if(provider=="working") {
          tt<-exact_lower+exact_upper;if(tt>=1)1 else -expm1(cfg$M*log1p(-tt))
        }else NA_real_,reference_status=if(provider=="working")"exact_CDF_and_independent_MC" else "independent_MC_approximation",
        scope="conditional_fixed_provider; iid formula applies to true-X only",stringsAsFactors=FALSE)
    }
    ev <- plan$evaluation[plan$evaluation$evaluation_source=="trial",,drop=FALSE]
    eh <- plan$evaluation[plan$evaluation$evaluation_source=="history",,drop=FALSE]
    zt <- pilot_source_scores(fp$fit,ev)$logit; zh <- pilot_source_scores(fp$fit,eh)$logit
    heldout[[length(heldout)+1L]] <- data.frame(packet_id=packet,provider=provider,
      observed_lower=observed[1L],observed_upper=observed[2L],n_trial=length(zt),n_history=length(zh),
      trial_below_observed=mean(zt<observed[1L]),trial_above_observed=mean(zt>observed[2L]),
      trial_outside_observed=mean(zt<observed[1L]|zt>observed[2L]),
      trial_min=min(zt),trial_max=max(zt),trial_q01=unname(.true_x_quantiles(zt)["q01"]),
      trial_q50=median(zt),trial_q99=unname(.true_x_quantiles(zt)["q99"]),
      history_min=min(zh),history_max=max(zh),heldout_role="diagnostic_only; never used for fitting bounds or thresholds")
  }
  all_audits <- list()
  for(id in names(banks)) {
    item <- banks[[id]]; meta <- item$meta; bank <- item$bank
    fp <- plan$frozen_providers[[paste(meta$packet_id,meta$provider,sep="__")]]
    observed <- range(fp$z_trial); zsd <- stats::sd(fp$z_trial); radius <- fp$radius
    history <- fp$historical; zh <- fp$z_history
    evaluator <- evals[[paste(meta$packet_id,meta$provider,meta$numeric_stream,sep="__")]]
    oracle <- meta$provider=="oracle_population_density_ratio"
    upper_bound <- if(oracle&&cfg$lambda>0)log(1/cfg$lambda)+log(cfg$n_S/cfg$n_H) else NA_real_
    inherited <- meta$origin=="batch9_inherited_read_only"
    masks <- outside_ids <- vector("list",nrow(bank$draws)); outside_share <- rep(NA_real_,nrow(bank$draws))
    one_bank_rows <- vector("list",nrow(bank$draws))
    for(b in seq_len(nrow(bank$draws))) {
      zz <- bank$predictive_scores[[b]]
      if(length(zz)!=cfg$M || any(!is.finite(zz))) stop("Unavailable or malformed predictive cohort in ",id)
      detail <- true_x_screening_details(zz,zh,radius,history$id)
      if(!identical(detail$selected_ids,bank$draw_ids[[b]])) stop("Saved membership differs from replayed masks: ",id)
      if(!inherited && !identical(detail,bank$screening_details[[b]])) stop("New masks differ from deterministic replay.")
      masks[[b]] <- detail
      selected <- match(bank$draw_ids[[b]],history$id)
      if(anyNA(selected)) stop("Unknown EC ID in bank.")
      outside <- selected[zh[selected]<observed[1L]|zh[selected]>observed[2L]]
      outside_ids[[b]] <- history$id[outside]
      w <- bank$draw_weights[[b]]
      if(isTRUE(bank$draws$available[b])) {
        if(!identical(w$ids,bank$draw_ids[[b]])) stop("Saved weight/ID alignment changed.")
        outside_share[b] <- if(length(selected))sum(w$weights[match(outside,selected)])/sum(w$weights) else 0
      }
      if(meta$prediction %in% c("empirical","bayesian_bootstrap")&&length(outside)) {
        stop("Observed-support predictor selected an impossible outside-observed-range EC.")
      }
      L <- min(zz); U <- max(zz)
      lower_mass <- .true_x_ecdf(L,evaluator$sorted,TRUE)
      upper_mass <- 1-.true_x_ecdf(U,evaluator$sorted,FALSE)
      exact_lower <- if(!oracle)working_trial_score_cdf(L,fp$fit,TRUE) else NA_real_
      exact_upper <- if(!oracle)1-working_trial_score_cdf(U,fp$fit,FALSE) else NA_real_
      below <- zz<observed[1L];above <- zz>observed[2L]
      low_excess <- observed[1L]-zz[below]; high_excess <- zz[above]-observed[2L]
      bound_excess <- if(oracle)zz[zz>upper_bound]-upper_bound else numeric()
      one_bank_rows[[b]] <- cbind(meta,data.frame(draw_id=b,lower=L,upper=U,range_width=U-L,
        evaluator_streams=evaluator$stream_ids,evaluator_task_ids=evaluator$task_ids,evaluator_n=length(evaluator$sorted),
        cross_eval_lower_tail_mass=lower_mass,cross_eval_upper_tail_mass=upper_mass,
        cross_eval_range_mass=1-lower_mass-upper_mass,
        analytic_lower_tail_mass=exact_lower,analytic_upper_tail_mass=exact_upper,
        analytic_range_mass=1-exact_lower-exact_upper,
        observed_lower_fraction=mean(below),observed_upper_fraction=mean(above),
        observed_outside_fraction=mean(below|above),cohort_any_outside=any(below|above),
        lower_overshoot_max=.true_x_max(low_excess),upper_overshoot_max=.true_x_max(high_excess),
        duplicate_fraction=1-length(unique(zz))/length(zz),
        observed_boundary_fraction=mean(zz==observed[1L]|zz==observed[2L]),
        oracle_bound_applicable=oracle,oracle_upper_bound=upper_bound,
        oracle_exceed_fraction=if(oracle)mean(zz>upper_bound)else NA_real_,
        oracle_any_exceed=if(oracle)any(zz>upper_bound)else NA,
        oracle_overshoot_max=if(oracle).true_x_max(bound_excess)else NA_real_,
        selected_outside_observed_count=length(outside),selected_outside_observed_weight_share=outside_share[b],
        n_ec_unique=bank$draws$n_ec_unique[b],ess=bank$draws$ess[b],
        available=bank$draws$available[b],state=bank$draws$state[b],
        truncated_count=bank$truncation_draws$truncated_count[b],
        truncated_fraction=bank$truncation_draws$truncated_fraction[b],stringsAsFactors=FALSE))
    }
    one_bank <- do.call(rbind,one_bank_rows);cohort_rows[[id]] <- one_bank
    if(inherited) {
      audit <- list(schema="tsah_true_x_inherited_screening_audit_v1",task=meta,
        source_bank_path=item$path,source_bank_md5=item$bank_md5,
        frozen_provider_signature=fp$signature,screening_details=masks,
        outside_observed_ids=outside_ids,outside_observed_weight_share=outside_share,
        draw_weights=bank$draw_weights,no_random_draws=TRUE,original_bank_unchanged=TRUE)
      path <- file.path(root,"derived_inherited",paste0(id,".rds"))
      if(file.exists(path)) {
        old <- readRDS(path)
        if(!identical(old,audit)) stop("Inherited derived audit differs on resume: ",id)
      } else .batch4_rds(audit,path)
    }
    all_audits[[id]] <- list(screening=masks,outside_ids=outside_ids,weight_share=outside_share)
    freq <- table(factor(unlist(bank$draw_ids,use.names=FALSE),levels=history$id))
    frequencies[[id]] <- cbind(meta,data.frame(historical_id=history$id,historical_score=zh,
      outside_observed_range=zh<observed[1L]|zh>observed[2L],selected_draws=as.integer(freq),
      total_draws=nrow(bank$draws),selection_frequency=as.integer(freq)/nrow(bank$draws)))
    for(B in plan$B_grid) {
      prefix <- if(inherited)prediction_plan_prefix(bank,cfg,B) else true_x_plan_prefix(bank,cfg,B)
      dd <- one_bank[seq_len(B),,drop=FALSE]
      zz <- unlist(prefix$predictive_scores,use.names=FALSE); q <- .true_x_quantiles(zz)
      lo <- pmax(observed[1L]-zz,0); hi <- pmax(zz-observed[2L],0)
      excess <- c(lo[lo>0],hi[hi>0]); max_excess <- .true_x_max(excess)
      prefix_rows[[length(prefix_rows)+1L]] <- cbind(meta,data.frame(B=B,
        planning_ess=prefix$planning_ess,ec_credit=prefix$ec_credit,n_cc_plan=prefix$n_cc_plan,
        status=prefix$status,reason=.true_x_scalar_reason(prefix$reason),
        empty_fraction=mean(prefix$draws$state=="empty_pool"),unavailable_fraction=mean(!prefix$draws$available),
        mean_pool=.true_x_safe_mean(prefix$draws$n_ec_unique),mean_ess=.true_x_safe_mean(prefix$draws$ess),
        any_selected_outside_fraction=mean(dd$selected_outside_observed_count>0),
        mean_selected_outside_count=mean(dd$selected_outside_observed_count),
        mean_selected_outside_weight_share=.true_x_safe_mean(dd$selected_outside_observed_weight_share),
        mean_cross_eval_range_mass=mean(dd$cross_eval_range_mass),
        mean_analytic_range_mass=if(oracle)NA_real_ else mean(dd$analytic_range_mass),
        bank_elapsed_sec=item$elapsed_sec,runtime_scope="full_Bmax_bank; prefixes share computation",stringsAsFactors=FALSE))
      score_rows[[length(score_rows)+1L]] <- cbind(meta,data.frame(B=B,n_scores=length(zz),
        observed_lower=observed[1L],observed_upper=observed[2L],observed_sd=zsd,radius=radius,
        predicted_mean=mean(zz),predicted_sd=stats::sd(zz),predicted_min=min(zz),predicted_max=max(zz),
        q01=unname(q["q01"]),q05=unname(q["q05"]),q50=unname(q["q50"]),
        q95=unname(q["q95"]),q99=unname(q["q99"]),
        lower_fraction=mean(zz<observed[1L]),upper_fraction=mean(zz>observed[2L]),
        outside_fraction=mean(zz<observed[1L]|zz>observed[2L]),
        cohort_any_outside_fraction=mean(dd$cohort_any_outside),
        outside_overshoot_q50=if(length(excess))median(excess)else 0,
        outside_overshoot_q95=if(length(excess))unname(stats::quantile(excess,.95,type=7))else 0,
        outside_overshoot_max=max_excess,
        outside_overshoot_max_over_sd=if(zsd>0)max_excess/zsd else NA_real_,
        outside_overshoot_max_over_radius=if(radius>0)max_excess/radius else NA_real_,
        probability_scale_change_max=max(abs(stats::plogis(zz)-stats::plogis(pmin(observed[2L],pmax(observed[1L],zz))))),
        mean_duplicate_fraction=mean(dd$duplicate_fraction),mean_boundary_fraction=mean(dd$observed_boundary_fraction),
        cohort_lower_q05=unname(stats::quantile(dd$lower,.05,type=7)),
        cohort_lower_q50=median(dd$lower),cohort_upper_q50=median(dd$upper),
        cohort_upper_q95=unname(stats::quantile(dd$upper,.95,type=7)),
        cohort_range_q05=unname(stats::quantile(dd$range_width,.05,type=7)),
        cohort_range_q50=median(dd$range_width),cohort_range_q95=unname(stats::quantile(dd$range_width,.95,type=7)),
        oracle_bound_applicable=oracle,oracle_upper_bound=upper_bound,
        oracle_score_exceed_fraction=if(oracle)mean(zz>upper_bound)else NA_real_,
        oracle_cohort_any_exceed_fraction=if(oracle)mean(dd$oracle_any_exceed)else NA_real_,
        oracle_overshoot_max=if(oracle)max(dd$oracle_overshoot_max)else NA_real_,
        mean_cross_eval_range_mass=mean(dd$cross_eval_range_mass),
        mean_analytic_range_mass=if(oracle)NA_real_ else mean(dd$analytic_range_mass),stringsAsFactors=FALSE))
    }
  }
  prefix <- do.call(rbind,prefix_rows);score <- do.call(rbind,score_rows);cohort <- do.call(rbind,cohort_rows)
  if(nrow(prefix)!=144L||nrow(score)!=144L||nrow(cohort)!=12000L) stop("Unexpected combined diagnostic budget.")
  comparisons <- list()
  for(i in which(prefix$prediction!="true_x")) {
    a <- prefix[i,,drop=FALSE]
    k <- which(prefix$packet_id==a$packet_id & prefix$provider==a$provider & prefix$prediction=="true_x" &
      prefix$numeric_stream==a$numeric_stream & prefix$B==a$B)
    if(length(k)!=1L)stop("True-X comparator not unique.")
    reference_row <- prefix[k,,drop=FALSE]
    sa <- score[score$task_id==a$task_id & score$B==a$B,,drop=FALSE]
    sx <- score[score$task_id==reference_row$task_id & score$B==a$B,,drop=FALSE]
    comparisons[[length(comparisons)+1L]] <- cbind(a,data.frame(true_x_task_id=reference_row$task_id,
      true_x_planning_ess=reference_row$planning_ess,true_x_n_cc_plan=reference_row$n_cc_plan,
      delta_planning_ess=a$planning_ess-reference_row$planning_ess,
      delta_ec_credit=a$ec_credit-reference_row$ec_credit,delta_cc=a$n_cc_plan-reference_row$n_cc_plan,
      delta_mean_pool=a$mean_pool-reference_row$mean_pool,
      delta_outside_fraction=sa$outside_fraction-sx$outside_fraction,
      delta_cross_eval_range_mass=a$mean_cross_eval_range_mass-reference_row$mean_cross_eval_range_mass,
      pairing_scope="same saved baseline and frozen provider; old/new RNG independent; no patient-level CRN",stringsAsFactors=FALSE))
  }
  groups <- split(seq_len(nrow(prefix)),interaction(prefix$packet_id,prefix$provider,prefix$prediction,prefix$B,drop=TRUE))
  variability <- do.call(rbind,lapply(groups,function(ii) {
    x <- prefix[ii,,drop=FALSE]
    cbind(x[1,c("packet_id","provider","prediction","B")],data.frame(n_numeric_streams=nrow(x),
      ess_min=min(x$planning_ess),ess_max=max(x$planning_ess),cc_min=min(x$n_cc_plan),cc_max=max(x$n_cc_plan),
      cross_eval_range_mass_min=min(x$mean_cross_eval_range_mass),cross_eval_range_mass_max=max(x$mean_cross_eval_range_mass),
      bank_runtime_min=min(x$bank_elapsed_sec),bank_runtime_max=max(x$bank_elapsed_sec)))
  }))
  provider_comparisons <- list()
  for(i in which(prefix$prediction=="true_x"&prefix$provider=="working")) {
    a <- prefix[i,,drop=FALSE]; b <- prefix[prefix$prediction=="true_x"&
      prefix$provider=="oracle_population_density_ratio" & prefix$packet_id==a$packet_id &
      prefix$numeric_stream==a$numeric_stream &prefix$B==a$B,,drop=FALSE]
    provider_comparisons[[length(provider_comparisons)+1L]] <- data.frame(packet_id=a$packet_id,
      numeric_stream=a$numeric_stream,B=a$B,working_task_id=a$task_id,oracle_task_id=b$task_id,
      working_ess=a$planning_ess,oracle_ess=b$planning_ess,delta_oracle_minus_working_ess=b$planning_ess-a$planning_ess,
      working_cc=a$n_cc_plan,oracle_cc=b$n_cc_plan,delta_oracle_minus_working_cc=b$n_cc_plan-a$n_cc_plan,
      pairing_scope="identical raw X rows and order; distinct frozen providers and radii")
  }
  tables <- list(planning_prefixes=prefix,score_tail_diagnostics=score,cohort_range_diagnostics=cohort,
    heldout_diagnostics=do.call(rbind,heldout),reference_tail_probabilities=do.call(rbind,reference),
    selection_frequencies=do.call(rbind,frequencies),method_vs_true_x=do.call(rbind,comparisons),
    numeric_variability=variability,provider_comparisons=do.call(rbind,provider_comparisons))
  for(name in names(tables)) .batch4_csv(tables[[name]],file.path(root,paste0(name,".csv")))
  invisible(tables)
}
