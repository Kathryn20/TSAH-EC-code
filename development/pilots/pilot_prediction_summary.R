# Purpose: summarize saved score draws and planning consequences, without RNG.
# Inputs: completed Batch 9 checkpoints + frozen providers + held-out baselines.
# Outputs: descriptive score/tail, pool/weight/ESS, prefix and method tables.
# Manuscript 3862145 §5/S3; no operating-characteristic or method-selection claim.

.prediction9_quantile <- function(x,p) if(length(x)) as.numeric(stats::quantile(x,p,names=FALSE,type=7)) else NA_real_
.prediction9_safe_mean <- function(x) if(length(x)&&all(is.finite(x))) mean(x) else NA_real_

.prediction9_tail <- function(scores,upper,sd,radius) {
  if(!is.finite(upper)) return(c(score_exceed_fraction=NA_real_,overshoot_q50=NA_real_,
    overshoot_q95=NA_real_,overshoot_max=NA_real_,overshoot_max_over_sd=NA_real_,
    overshoot_max_over_radius=NA_real_,probability_overshoot_max=NA_real_))
  excess <- scores[scores>upper]-upper
  maximum <- if(length(excess)) max(excess) else 0
  c(score_exceed_fraction=mean(scores>upper),overshoot_q50=.prediction9_quantile(excess,.5),
    overshoot_q95=.prediction9_quantile(excess,.95),overshoot_max=maximum,
    overshoot_max_over_sd=if(sd>0)maximum/sd else NA_real_,
    overshoot_max_over_radius=if(radius>0)maximum/radius else NA_real_,
    probability_overshoot_max=if(length(excess))max(stats::plogis(scores)-stats::plogis(upper)) else 0)
}

write_prediction_pilot_summary <- function(result) {
  plan <- result$plan; root <- result$output_dir; cfg <- plan$config
  if(!all(result$records$status=="completed")) stop("Cannot summarize unfinished prediction pilot.")
  prefixes <- scores <- draws <- heldout <- list()
  all_banks <- list()
  for(i in seq_len(nrow(plan$tasks))) {
    task <- plan$tasks[i,,drop=FALSE]; id <- task$task_id
    bank <- readRDS(.prediction9_task_path(root,id))$value;all_banks[[id]]<-bank
    fp <- plan$frozen_providers[[paste(task$packet_id,task$provider,sep="__")]]
    z <- fp$z_trial; zh <- fp$z_history; rad <- fp$radius
    oracle <- task$provider=="oracle_population_density_ratio"
    upper <- if(oracle&&cfg$lambda>0) log(1/cfg$lambda)+log(cfg$n_S/cfg$n_H) else NA_real_
    ev <- plan$evaluation[plan$evaluation$evaluation_source=="trial",,drop=FALSE]
    ez <- pilot_source_scores(fp$fit,ev)$logit
    if(task$numeric_stream==1L&&task$prediction=="normal") {
      heldout[[length(heldout)+1L]] <- data.frame(packet_id=task$packet_id,provider=task$provider,
        n_stage1=length(z),n_evaluation=length(ez),observed_min=min(z),observed_max=max(z),
        heldout_min=min(ez),heldout_max=max(ez),heldout_outside_observed_range=mean(ez<min(z)|ez>max(z)),
        heldout_q01=.prediction9_quantile(ez,.01),heldout_q50=median(ez),heldout_q99=.prediction9_quantile(ez,.99),
        oracle_upper=upper,bound_applicable=oracle,
        observed_above_bound=if(oracle)sum(z>upper)else NA_integer_,
        heldout_above_bound=if(oracle)sum(ez>upper)else NA_integer_,
        original_stage1_sd=stats::sd(z),screening_radius=rad)
    }
    observed_fn <- stats::ecdf(z); eval_fn <- stats::ecdf(ez)
    for(B in plan$B_grid) {
      prefix <- prediction_plan_prefix(bank,cfg,B)
      zz <- unlist(prefix$predictive_scores,use.names=FALSE)
      if(length(zz)!=B*cfg$M) stop("Prediction prefix has unavailable score slots.")
      per_draw_exceed <- vapply(prefix$predictive_scores,function(s)if(oracle)mean(s>upper)else NA_real_,numeric(1))
      tail <- .prediction9_tail(zz,upper,stats::sd(z),rad)
      t_scale <- stats::sd(z)*sqrt(1+1/length(z))
      theoretical <- if(oracle && task$prediction=="normal" && t_scale>0)
        stats::pt((upper-mean(z))/t_scale,df=length(z)-1,lower.tail=FALSE) else NA_real_
      # Cohort probability is integrated over shared (mu,sigma²), not p_marginal^M.
      conditional_any <- if(oracle&&task$prediction=="normal")
        -expm1(cfg$M*stats::pnorm(upper,prefix$draws$mu,sqrt(prefix$draws$sigma2),log.p=TRUE)) else NA_real_
      conditional_tail <- if(oracle&&task$prediction=="normal")
        stats::pnorm(upper,prefix$draws$mu,sqrt(prefix$draws$sigma2),lower.tail=FALSE) else NA_real_
      pool_available <- prefix$draws$available
      grid <- sort(unique(c(zz,ez)))
      row <- cbind(task,data.frame(B=B,planning_ess=prefix$planning_ess,ec_credit=prefix$ec_credit,
        n_cc_plan=prefix$n_cc_plan,status=prefix$status,
        empty_fraction=mean(prefix$draws$state=="empty_pool"),
        unavailable_fraction=mean(!pool_available),mean_pool=.prediction9_safe_mean(prefix$draws$n_ec_unique),
        mean_ess=.prediction9_safe_mean(prefix$draws$ess),bank_elapsed_sec=result$records$elapsed_sec[i]))
      prefixes[[length(prefixes)+1L]] <- row
      scores[[length(scores)+1L]] <- cbind(task,data.frame(B=B,bound_applicable=oracle,oracle_upper=upper,
        stage1_mean=mean(z),stage1_sd=stats::sd(z),screening_radius=rad,
        predicted_mean=mean(zz),predicted_sd=stats::sd(zz),predicted_min=min(zz),predicted_max=max(zz),
        q01=.prediction9_quantile(zz,.01),q50=median(zz),q99=.prediction9_quantile(zz,.99),
        q01_minus_heldout=.prediction9_quantile(zz,.01)-.prediction9_quantile(ez,.01),
        q50_minus_heldout=median(zz)-median(ez),
        q99_minus_heldout=.prediction9_quantile(zz,.99)-.prediction9_quantile(ez,.99),
        ecdf_sup_heldout=max(abs(stats::ecdf(zz)(grid)-eval_fn(grid))),
        predicted_outside_observed_range=mean(zz<min(z)|zz>max(z)),
        boundary_fraction=mean(zz==min(z)|zz==max(z)),
        mean_unique_per_cohort=mean(vapply(prefix$predictive_scores,function(x)length(unique(x)),integer(1))),
        mean_duplicate_fraction=mean(vapply(prefix$predictive_scores,function(x)1-length(unique(x))/length(x),numeric(1))),
        cohort_any_exceed_fraction=if(oracle)mean(per_draw_exceed>0)else NA_real_,
        cohort_mean_fraction_mcse=if(oracle)stats::sd(per_draw_exceed)/sqrt(B)else NA_real_,
        marginal_t_exceed_probability=theoretical,
        conditional_normal_tail_mean=if(all(is.finite(conditional_tail)))mean(conditional_tail)else NA_real_,
        conditional_cohort_any_mean=if(all(is.finite(conditional_any)))mean(conditional_any)else NA_real_),
        as.data.frame(as.list(tail)))
    }
    for(b in seq_len(nrow(bank$draws))) {
      ref <- bank$predictive_scores[[b]]
      tt <- .prediction9_tail(ref,upper,stats::sd(z),rad)
      draws[[length(draws)+1L]] <- cbind(task,bank$draws[b,,drop=FALSE],
        data.frame(cohort_any_exceed=if(oracle)any(ref>upper)else NA,
          duplicate_fraction=1-length(unique(ref))/length(ref),
          boundary_fraction=mean(ref==min(z)|ref==max(z))),as.data.frame(as.list(tt)),
        bank$truncation_draws[b,c("truncated_count","truncated_fraction"),drop=FALSE])
    }
  }
  prefix <- do.call(rbind,prefixes);score <- do.call(rbind,scores);draw <- do.call(rbind,draws)
  .batch4_csv(prefix,file.path(root,"planning_prefixes.csv"))
  .batch4_csv(score,file.path(root,"prediction_diagnostics.csv"))
  .batch4_csv(draw,file.path(root,"draw_diagnostics.csv"))
  .batch4_csv(do.call(rbind,heldout),file.path(root,"heldout_diagnostics.csv"))
  compared <- list()
  for(i in seq_len(nrow(prefix))) {
    a <- prefix[i,,drop=FALSE]
    if(a$prediction=="normal") next
    k <- which(prefix$packet_id==a$packet_id & prefix$provider==a$provider & prefix$prediction=="normal" &
      prefix$numeric_stream==a$numeric_stream & prefix$B==a$B)
    normal <- prefix[k,,drop=FALSE]
    b1 <- all_banks[[a$task_id]];b0 <- all_banks[[normal$task_id]]
    jaccard <- vapply(seq_len(a$B),function(j) {
      aa<-b1$draw_ids[[j]];bb<-b0$draw_ids[[j]];u<-union(aa,bb)
      if(length(u))length(intersect(aa,bb))/length(u)else 1
    },numeric(1))
    compared[[length(compared)+1L]] <- cbind(a,data.frame(
      normal_task_id=normal$task_id,delta_planning_ess=a$planning_ess-normal$planning_ess,
      delta_cc=a$n_cc_plan-normal$n_cc_plan,
      mean_pool_jaccard=mean(jaccard),
      pool_changed_fraction=mean(vapply(seq_len(a$B),function(j)!identical(b1$draw_ids[[j]],b0$draw_ids[[j]]),logical(1))),
      pairing_scope="same_data_provider; independent method streams; no CRN/counterfactual attribution"))
  }
  .batch4_csv(do.call(rbind,compared),file.path(root,"method_comparisons.csv"))
  groups <- split(seq_len(nrow(prefix)),interaction(prefix$packet_id,prefix$provider,prefix$prediction,prefix$B,drop=TRUE))
  variability <- do.call(rbind,lapply(groups,function(ii) {
    x<-prefix[ii,,drop=FALSE]
    cbind(x[1,c("packet_id","provider","prediction","B")],data.frame(
      ess_min=min(x$planning_ess),ess_max=max(x$planning_ess),
      cc_min=min(x$n_cc_plan),cc_max=max(x$n_cc_plan),
      bank_runtime_min=min(x$bank_elapsed_sec),bank_runtime_max=max(x$bank_elapsed_sec)))
  }))
  .batch4_csv(variability,file.path(root,"numeric_variability.csv"))
  .prediction9_json(list(status="completed",test_only=TRUE,requested_banks=36L,
    completed_banks=sum(result$records$status=="completed"),predictive_cohort_draws=9000L,prefix_rows=nrow(prefix),
    new_baseline_packets=0L,new_outcomes=0L,Stage2_executions=0L,final_bootstrap_executions=0L,
    complete_two_stage_trials=0L,formal_calibration_executions=0L,formal_validation_executions=0L,
    winner=NULL,stable_threshold_defined=FALSE,precision_certified=FALSE,
    total_bank_runtime_sec=sum(result$records$elapsed_sec),
    comparison_scope="conditional planning only; no q/pi/error/power claims",
    runtime_scope="one maximum bank shared by B prefixes; not independent prefix runtime"),file.path(root,"pilot_status.json"))
  invisible(prefix)
}
