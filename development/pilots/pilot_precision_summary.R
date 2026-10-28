# Descriptive paired summaries only: no operating-characteristic inference.
# Inputs: saved precision tasks. Outputs: CSV tables and explicit status/audit.
# Source: 3862145, planning ESS/CC and fixed-lock final bootstrap definitions.

.pilot8_bind <- function(rows) {
  if (!length(rows)) return(data.frame())
  x <- do.call(rbind,rows); rownames(x) <- NULL; x
}
.pilot8_finite_mean <- function(x) if(any(is.finite(x))) mean(x[is.finite(x)]) else NA_real_
.pilot8_range <- function(x) if(any(is.finite(x))) diff(range(x[is.finite(x)])) else NA_real_

write_precision_pilot_summary <- function(result) {
  root <- result$output_dir; plan <- result$plan; values <- result$values
  tasks <- plan$tasks; completed <- tasks$task_id %in% names(values)
  planning <- normal <- diagnostics <- stage2 <- bootstrap <- banks <- list()
  for (i in which(completed & tasks$phase=="source_banks")) {
    task <- tasks[i,,drop=FALSE]; bank <- values[[task$task_id]]
    for (B in plan$B_grid) {
      cfg <- plan$config; cfg$B <- B; prefix <- pilot_source_plan_prefix(bank,cfg,B)
      planning[[length(planning)+1L]] <- data.frame(packet_id=task$packet_id,
        method=task$method,numeric_stream=task$numeric_stream,B=B,
        planning_status=prefix$status,planning_ess=prefix$planning_ess,
        recruitment_credit=prefix$ec_credit,n_cc_plan=prefix$n_cc_plan,
        requested_draws=B,generated_draws=sum(prefix$draws$state!="not_generated"),
        empty_draws=sum(prefix$draws$state=="empty_pool"),unavailable_draws=sum(!prefix$draws$available),
        mean_unique_ec=.pilot8_finite_mean(prefix$draws$n_ec_unique),
        mean_truncated_fraction=if(nrow(prefix$truncation_draws)) .pilot8_finite_mean(prefix$truncation_draws$truncated_fraction) else NA_real_,
        max_bank_elapsed_sec=bank$elapsed_sec,stringsAsFactors=FALSE)
    }
    packet <- values[[paste0(task$packet_id,"_baseline")]]
    score <- if (is.null(bank$fit)) NULL else tryCatch(pilot_source_scores(bank$fit,packet$data$stage1),tsah_numerical_failure=function(e)NULL)
    z <- if(is.null(score)) numeric() else score$logit
    center <- if(length(z)) mean(z) else NA_real_; scale <- if(length(z)>1L) stats::sd(z) else NA_real_
    predicted <- unlist(bank$predictive_scores,use.names=FALSE)
    bound <- log(1/plan$config$lambda)+log(plan$config$n_S/plan$config$n_H)
    normal[[length(normal)+1L]] <- data.frame(packet_id=task$packet_id,method=task$method,
      numeric_stream=task$numeric_stream,score_mean=center,score_sd=scale,
      score_skewness=if(is.finite(scale)&&scale>0) mean(((z-center)/scale)^3) else NA_real_,
      score_excess_kurtosis=if(is.finite(scale)&&scale>0) mean(((z-center)/scale)^4)-3 else NA_real_,
      prediction_model="unchanged_Normal_logit_score_joint_predictive",
      oracle_logit_upper_bound=if(task$method=="oracle_population_density_ratio") bound else NA_real_,
      predicted_score_count=length(predicted),
      oracle_predicted_fraction_above_true_score_bound=if(task$method=="oracle_population_density_ratio"&&length(predicted)) mean(predicted>bound) else NA_real_,
      stringsAsFactors=FALSE)
    if (task$method=="working" && task$numeric_stream==1L && "evaluation_baselines" %in% names(values)) {
      detail <- pilot_source_score_diagnostics(bank$fit,values$evaluation_baselines,plan$config$lambda,
        plan$config$n_S,plan$config$n_H)
      detail$evaluation_source <- values$evaluation_baselines$evaluation_source[
        match(detail$id,values$evaluation_baselines$id)]
      if(anyNA(detail$evaluation_source)) stop("Held-out diagnostic rows lost their source identity.")
      detail$packet_id <- task$packet_id; diagnostics[[length(diagnostics)+1L]] <- detail
    }
  }
  for (i in which(completed & tasks$phase=="stage2")) {
    task <- tasks[i,,drop=FALSE]; x <- values[[task$task_id]]; a <- x$analysis
    stage2[[length(stage2)+1L]] <- data.frame(task_id=task$task_id,packet_id=task$packet_id,
      scenario_id=task$scenario_id,B=task$B,B_boot=100L,M=x$config$M,
      planning_ess=x$plan$planning_ess,n_cc_plan=x$plan$n_cc_plan,
      checkpoint=x$implementation$allocation$trigger_index,
      n_cc_final=x$implementation$operation$n_cc_final,
      n_e=sum(x$outcomes$trial$arm=="E"),n_cc=sum(x$outcomes$trial$arm=="CC"),
      n_new=x$config$n_S+nrow(x$outcomes$trial),n_locked_ec=nrow(x$implementation$locked_ec),
      ec_eligible=x$implementation$ec_eligible,ess_op=x$implementation$operation$ess,
      ess_final=a$ess_final,estimate=a$estimate,se=a$se,ci_lower=a$ci_lower,ci_upper=a$ci_upper,
      p_one_sided=a$p_one_sided,phi2=a$phi2,analysis_status=a$analysis_status,
      nominal_CI_level=1-2*x$config$alpha_star,
      analysis_branch=a$analysis_branch,fallback_reason=a$fallback_reason,
      cohort_signature=.simulation_signature(x$outcomes$trial),
      locked_signature=.simulation_signature(x$implementation$locked_ec),
      stringsAsFactors=FALSE)
  }
  for (i in which(completed & tasks$phase=="bootstrap")) {
    task <- tasks[i,,drop=FALSE]; x <- values[[task$task_id]]
    rows <- x$summary; rows$task_id <- task$task_id; rows$packet_id <- task$packet_id
    rows$nominal_CI_level <- 1-2*plan$config$alpha_star
    rows$scenario_id <- task$scenario_id; rows$numeric_stream <- task$numeric_stream
    bootstrap[[length(bootstrap)+1L]] <- rows
    for (branch in names(x$branch_banks)) {
      bank <- x$branch_banks[[branch]]
      banks[[length(banks)+1L]] <- data.frame(task_id=task$task_id,packet_id=task$packet_id,
        scenario_id=task$scenario_id,numeric_stream=task$numeric_stream,branch=branch,
        requested=bank$max_budget,attempted=nrow(bank$draws),valid=sum(bank$draws$valid),
        failed=sum(!bank$draws$valid),unattempted=bank$max_budget-nrow(bank$draws),stringsAsFactors=FALSE)
    }
  }
  planning <- .pilot8_bind(planning); normal <- .pilot8_bind(normal); diagnostics <- .pilot8_bind(diagnostics)
  stage2 <- .pilot8_bind(stage2); bootstrap <- .pilot8_bind(bootstrap); banks <- .pilot8_bind(banks)
  source_error <- list()
  if(nrow(diagnostics)) for(p in unique(diagnostics$packet_id)) for(s in unique(diagnostics$evaluation_source)) {
    d <- diagnostics[diagnostics$packet_id==p & diagnostics$evaluation_source==s,,drop=FALSE]
    source_error[[length(source_error)+1L]] <- data.frame(packet_id=p,evaluation_source=s,n=nrow(d),
      log_ratio_RMSE=sqrt(.pilot8_finite_mean(d$log_ratio_error^2)),
      log_ratio_MAE=.pilot8_finite_mean(abs(d$log_ratio_error)),
      source_probability_RMSE=sqrt(.pilot8_finite_mean(d$source_probability_error^2)))
  }
  source_error <- .pilot8_bind(source_error)
  paired <- list(); numerical <- list()
  if(nrow(planning)) {
    for(p in unique(planning$packet_id)) for(j in plan$numeric_streams) for(B in plan$B_grid) {
      d <- planning[planning$packet_id==p & planning$numeric_stream==j & planning$B==B,,drop=FALSE]
      if(nrow(d)==2L) {
        w <- d[d$method=="working",,drop=FALSE]; o <- d[d$method=="oracle_population_density_ratio",,drop=FALSE]
        paired[[length(paired)+1L]] <- data.frame(packet_id=p,numeric_stream=j,B=B,
          oracle_minus_working_ESS=o$planning_ess-w$planning_ess,oracle_minus_working_CC=o$n_cc_plan-w$n_cc_plan)
      }
    }
    for(p in unique(planning$packet_id)) for(m in unique(planning$method)) for(B in plan$B_grid) {
      d <- planning[planning$packet_id==p & planning$method==m & planning$B==B,,drop=FALSE]
      numerical[[length(numerical)+1L]] <- data.frame(packet_id=p,method=m,B=B,numeric_streams=nrow(d),
        ESS_range=.pilot8_range(d$planning_ess),CC_range=.pilot8_range(d$n_cc_plan))
    }
  }
  downstream <- list()
  if(nrow(stage2)) for(p in plan$packet_ids) for(s in plan$scenario_ids) {
    rows <- stage2[stage2$packet_id==p & stage2$scenario_id==s,,drop=FALSE]
    ref <- rows[rows$B==100L,,drop=FALSE]
    if(nrow(ref)!=1L) next
    for(B in plan$B_grid) {
      d <- rows[rows$B==B,,drop=FALSE]; if(nrow(d)!=1L) next
      a <- values[[d$task_id]]; r <- values[[ref$task_id]]
      ids <- intersect(a$outcomes$trial$id,r$outcomes$trial$id)
      ai <- match(ids,a$outcomes$trial$id); ri <- match(ids,r$outcomes$trial$id)
      same_arm <- a$outcomes$trial$arm[ai]==r$outcomes$trial$arm[ri]
      downstream[[length(downstream)+1L]] <- data.frame(packet_id=p,scenario_id=s,B=B,
        delta_CC_plan=d$n_cc_plan-ref$n_cc_plan,delta_CC_final=d$n_cc_final-ref$n_cc_final,
        delta_n_new=d$n_new-ref$n_new,delta_estimate=d$estimate-ref$estimate,delta_se=d$se-ref$se,
        lock_same=identical(a$implementation$locked_ec$id,r$implementation$locked_ec$id),
        cohort_same=identical(a$outcomes$trial,r$outcomes$trial),
        lock_overlap=length(intersect(a$implementation$locked_ec$id,r$implementation$locked_ec$id)),
        shared_patient_count=length(ids),shared_same_arm_count=sum(same_arm),
        shared_same_arm_outcome_disagreements=sum(a$outcomes$trial$Y[ai][same_arm]!=r$outcomes$trial$Y[ri][same_arm]),
        pairing_scope="Observed ID/arm comparison only; not a cross-cohort bootstrap-index assertion")
    }
  }
  variability <- list()
  if(nrow(bootstrap)) for(p in plan$packet_ids) for(s in plan$scenario_ids) for(B in plan$B_boot_grid) {
    d <- bootstrap[bootstrap$packet_id==p & bootstrap$scenario_id==s & bootstrap$B_boot==B,,drop=FALSE]
    if(!nrow(d)) next
    same_branch <- length(unique(d$analysis_branch))==1L
    se_mean <- if(same_branch) .pilot8_finite_mean(d$se) else NA_real_
    variability[[length(variability)+1L]] <- data.frame(packet_id=p,scenario_id=s,B_boot=B,n_numeric_streams=nrow(d),
      branch_consistent=same_branch,SE_mean=se_mean,SE_range=.pilot8_range(d$se),
      SE_CV=if(same_branch && sum(is.finite(d$se))>1L && is.finite(se_mean)&&se_mean>0) stats::sd(d$se,na.rm=TRUE)/se_mean else NA_real_,
      CI_width_range=.pilot8_range(d$ci_width),decision_values=length(unique(d$phi2)),
      branch_values=length(unique(d$analysis_branch)))
  }
  tables <- list(planning_summary=planning,source_normal_diagnostics=normal,
    source_score_diagnostics=diagnostics,source_error_summary=source_error,
    source_method_paired_differences=.pilot8_bind(paired),planning_numeric_variability=.pilot8_bind(numerical),
    stage2_summary=stage2,B_downstream_differences=.pilot8_bind(downstream),
    bootstrap_summary=bootstrap,bootstrap_banks=banks,bootstrap_numeric_variability=.pilot8_bind(variability))
  for(name in names(tables)) .batch4_csv(tables[[name]],file.path(root,paste0(name,".csv")))
  .pilot8_json(list(status=result$manifest$status,requested_tasks=nrow(tasks),
    completed_tasks=sum(result$records$status=="completed"),failed_tasks=sum(result$records$status=="failed"),
    baseline_packets=sum(completed & tasks$phase=="packets"),evaluation_rows=if("evaluation_baselines" %in% names(values)) nrow(values$evaluation_baselines) else 0L,
    source_maximum_banks=sum(completed & tasks$phase=="source_banks"),source_prefix_rows=nrow(planning),
    unique_prediction_draws=if(nrow(planning)) sum(tasks$B[completed & tasks$phase=="source_banks"]) else 0L,
    prediction_audit_reconstruction="same-stream deterministic reconstruction; not new independent draw banks",
    working_Stage2_executions=nrow(stage2),fixed_B100_datasets=length(unique(paste(bootstrap$packet_id,bootstrap$scenario_id))),
    bootstrap_numeric_jobs=sum(completed & tasks$phase=="bootstrap"),bootstrap_prefix_rows=nrow(bootstrap),
    bootstrap_branch_banks=nrow(banks),bootstrap_actual_attempted=if(nrow(banks)) sum(banks$attempted) else 0L,
    complete_two_stage_trials=0L,formal_calibration_trial_executions=0L,formal_validation_trial_executions=0L,
    oracle_in_final_analysis=FALSE,actual_selected_candidate_id=NULL,test_only=TRUE,
    precision_certified=FALSE,production_B_changed=FALSE,production_B_boot_changed=FALSE,
    interpretation="Fixed-input and conditional numerical diagnostics only; no bias/coverage/error-rate/power estimates or formal budget certification."),
    file.path(root,"pilot_status.json"))
  invisible(tables)
}
