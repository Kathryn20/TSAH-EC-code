# Batch 11 only. Conditional numerical precision on fixed working-PS/Normal
# inputs, not calibration or validation. Manuscript 3862145 §5/§6/Supplement S3;
# MC targets and finite budget were explicitly authorized for this pilot.

# Purpose: quantify finite-B uncertainty of the planning ESS quantile and CC.
# Input: every requested ESS contribution (including empty-pool zero), M/rho.
# Output: exact-binomial rank interval; NA slots remain unavailable, never dropped.
precision11_planning_interval <- function(ess,M,rho_min,xi=.5,confidence=.95) {
  if(!is.numeric(ess)||is.complex(ess)||!length(ess)||any(is.infinite(ess))||
     any(ess[!is.na(ess)]<0)||!is.numeric(M)||length(M)!=1L||!is.finite(M)||
     M<1||M!=floor(M)||!is.numeric(rho_min)||length(rho_min)!=1L||
     !is.finite(rho_min)||rho_min<=0||rho_min>1||!is.numeric(xi)||length(xi)!=1L||
     !is.finite(xi)||xi<=0||xi>=1||!is.numeric(confidence)||length(confidence)!=1L||
     !is.finite(confidence)||confidence<=0||confidence>=1) stop("Invalid planning precision inputs.")
  n <- length(ess); alpha <- 1-confidence
  lower_rank <- as.integer(stats::qbinom(alpha/2,n,xi))
  upper_rank <- as.integer(stats::qbinom(1-alpha/2,n,xi)+1L)
  coverage <- stats::pbinom(upper_rank-1L,n,xi)-stats::pbinom(lower_rank-1L,n,xi)
  out <- list(n_requested=n,n_unavailable=sum(is.na(ess)),xi=xi,confidence=confidence,
    lower_rank=lower_rank,upper_rank=upper_rank,continuous_reference_coverage=coverage,
    raw_ess_lower=NA_real_,raw_ess_upper=NA_real_,ess_lower=NA_real_,ess_upper=NA_real_,
    planning_ess=NA_real_,cc_lower=NA_real_,cc_upper=NA_real_,cc_width=NA_real_,
    status="unavailable",reason="unavailable_ESS_slots_retained",cc_width_pass=NA)
  if(anyNA(ess))return(out)
  z <- sort(ess)
  lo <- if(lower_rank==0L)-Inf else z[lower_rank]
  hi <- if(upper_rank>n)Inf else z[upper_rank]
  # Known mathematical support ESS>=0 tightens only the unbounded lower rank.
  # An unbounded upper endpoint maps to the prespecified minimum CC fraction.
  lower <- max(0,lo);upper <- hi
  cc <- function(x)max(ceiling(rho_min*M),ceiling(M-x))
  out$raw_ess_lower<-lo;out$raw_ess_upper<-hi
  out$ess_lower<-lower;out$ess_upper<-upper
  out$planning_ess<-as.numeric(stats::quantile(ess,xi,names=FALSE,type=7))
  out$cc_lower<-cc(upper);out$cc_upper<-cc(lower)
  out$cc_width<-out$cc_upper-out$cc_lower
  out$status<-"available";out$reason<-NA_character_
  out$cc_width_pass<-out$cc_width<=1
  out
}

# Purpose: estimate conditional MC error of a bootstrap SD, using all valid
# consecutive estimates of ONE successful analysis branch. Input: K estimates.
# Output: fourth-moment delta approximation, not a precision certificate.
precision11_se_mcse <- function(draw_estimates) {
  if(!is.numeric(draw_estimates)||is.complex(draw_estimates)||any(is.infinite(draw_estimates))) {
    stop("Invalid bootstrap precision estimates.")
  }
  k<-length(draw_estimates)
  out<-list(K=k,n_unavailable=sum(is.na(draw_estimates)),se=NA_real_,m2=NA_real_,
    m4=NA_real_,kurtosis=NA_real_,variance_of_sample_variance=NA_real_,
    se_mcse=NA_real_,relative_mcse=NA_real_,
    normal_relative_reference=if(k>1L)1/sqrt(2*(k-1L))else NA_real_,
    relative_mcse_pass=NA,status="unavailable",reason="insufficient_or_unavailable_bootstrap_estimates")
  if(k<2L||anyNA(draw_estimates))return(out)
  centered<-draw_estimates-mean(draw_estimates)
  s2<-stats::var(draw_estimates);m2<-mean(centered^2);m4<-mean(centered^4)
  out$se<-sqrt(s2);out$m2<-m2;out$m4<-m4
  if(!is.finite(s2)||!is.finite(m4)||s2<=0) {
    out$reason<-"nonpositive_or_unavailable_bootstrap_variance";return(out)
  }
  variance_s2<-(m4-((k-3)/(k-1))*s2^2)/k
  if(!is.finite(variance_s2)||variance_s2<0)stop("Invalid fourth-moment MC variance calculation.")
  out$kurtosis<-m4/m2^2
  out$variance_of_sample_variance<-variance_s2
  out$se_mcse<-sqrt(variance_s2)/(2*sqrt(s2))
  out$relative_mcse<-sqrt(variance_s2)/(2*s2)
  out$relative_mcse_pass<-out$relative_mcse<=.03
  out$status<-"available";out$reason<-NA_character_
  out
}

.precision11_bind <- function(x) {
  if(!length(x))return(data.frame())
  out<-do.call(rbind,x);rownames(out)<-NULL;out
}
.precision11_classify <- function(checks) {
  if(any(!checks[!is.na(checks)]))return("precision_issue")
  if(!length(checks)||anyNA(checks))return("insufficient_evidence")
  "supports1000"
}
.precision11_summary_config <- function(plan,M) {
  cfg<-plan$config_by_M[[as.character(M)]]
  if(is.null(cfg)||cfg$M!=M)stop("Missing or mismatched precision config.")
  cfg
}
.precision11_summary_value <- function(run,task) {
  index<-match(task$task_id,run$records$task_id)
  path<-file.path(run$output_dir,task$relative_path)
  if(is.na(index)||run$records$status[index]!="completed"||!file.exists(path)||
     !identical(unname(tools::md5sum(path)),run$records$checkpoint_md5[index]))stop("Modified or missing precision task: ",task$task_id)
  x<-readRDS(path)
  if(!identical(x$task_id,task$task_id)||!identical(x$status,"completed")||
     !identical(x$plan_signature,run$plan$plan_signature))stop("Foreign precision artifact.")
  x$value
}

# Purpose: summarize the frozen 40 planning banks and 40 bootstrap jobs without
# generating any draws or changing patient data. Output: 160+160 prefix rows,
# per-input checks and conditional supports1000/issue/insufficient classifications.
precision11_summarize <- function(run) {
  plan<-run$plan;root<-run$output_dir
  if(!identical(plan$B_grid,c(250L,500L,1000L,2000L))||
     !identical(plan$B_boot_grid,plan$B_grid)||!all(run$records$status=="completed"))stop("Precision summary requires the complete fixed task grid.")
  planning<-bootstrap<-pairs_B<-pairs_boot<-branches<-list()
  for(i in which(plan$tasks$phase=="planning")) {
    task<-plan$tasks[i,,drop=FALSE];bank<-.precision11_summary_value(run,task)
    cfg<-.precision11_summary_config(plan,task$M)
    bank_rows<-list()
    for(B in plan$B_grid) {
      prefix<-pilot_source_plan_prefix(bank,cfg,B)
      interval<-if(identical(prefix$status,"empty_history")) {
        precision11_planning_interval(rep(0,B),cfg$M,cfg$rho_min,cfg$xi)
      }else precision11_planning_interval(prefix$draws$ess,cfg$M,cfg$rho_min,cfg$xi)
      row<-data.frame(task_id=task$task_id,packet_id=task$packet_id,M=task$M,
        numeric_stream=task$numeric_stream,B=B,planning_status=prefix$status,
        planning_ess=prefix$planning_ess,recruitment_credit=prefix$ec_credit,n_cc_plan=prefix$n_cc_plan,
        interval_status=interval$status,n_requested=interval$n_requested,n_unavailable=interval$n_unavailable,
        lower_rank=interval$lower_rank,upper_rank=interval$upper_rank,
        continuous_reference_coverage=interval$continuous_reference_coverage,
        raw_ess_lower=interval$raw_ess_lower,raw_ess_upper=interval$raw_ess_upper,
        ess_lower=interval$ess_lower,ess_upper=interval$ess_upper,cc_lower=interval$cc_lower,
        cc_upper=interval$cc_upper,cc_width=interval$cc_width,cc_width_pass=interval$cc_width_pass,
        empty_fraction=if(nrow(prefix$draws))mean(prefix$draws$state=="empty_pool")else 1,
        unavailable_fraction=if(nrow(prefix$draws))mean(!prefix$draws$available)else 0,
        elapsed_sec=run$records$elapsed_sec[match(task$task_id,run$records$task_id)],
        reason=if(is.null(prefix$reason))NA_character_ else prefix$reason,stringsAsFactors=FALSE)
      bank_rows[[as.character(B)]]<-row;planning[[length(planning)+1L]]<-row
    }
    a<-bank_rows[["1000"]];b<-bank_rows[["2000"]]
    known<-a$interval_status=="available"&&b$interval_status=="available"
    pairs_B[[length(pairs_B)+1L]]<-data.frame(task_id=task$task_id,packet_id=task$packet_id,M=task$M,
      numeric_stream=task$numeric_stream,n_cc_1000=a$n_cc_plan,n_cc_2000=b$n_cc_plan,
      delta_cc_1000_minus_2000=if(known)a$n_cc_plan-b$n_cc_plan else NA_real_,
      paired_cc_pass=if(known)abs(a$n_cc_plan-b$n_cc_plan)<=1 else NA,
      delta_ess_1000_minus_2000=if(known)a$planning_ess-b$planning_ess else NA_real_,
      comparison_scope="nested finite prefixes; 2000 is not truth",stringsAsFactors=FALSE)
  }
  for(i in which(plan$tasks$phase=="bootstrap")) {
    task<-plan$tasks[i,,drop=FALSE];job<-.precision11_summary_value(run,task)
    if(!identical(job$budgets,plan$B_boot_grid))stop("Bootstrap job has a different prefix grid.")
    job_rows<-list()
    for(B in plan$B_boot_grid) {
      one<-job$analyses[[as.character(B)]]
      if(is.null(one)||!one$analysis_branch%in%c("hybrid","cc_only"))stop("Unknown analysis branch in precision summary.")
      branch<-one$analysis_branch;bank<-job$branch_banks[[branch]]
      if(is.null(bank))stop("Selected analysis branch has no bootstrap bank.")
      d<-bank$draws[bank$draws$draw<=B,,drop=FALSE]
      complete<-nrow(d)==B && all(d$valid)
      metric<-precision11_se_mcse(if(complete)d$estimate else rep(NA_real_,B))
      if(complete && (!is.finite(one$se)||!isTRUE(all.equal(metric$se,one$se,tolerance=1e-12))))stop("Selected branch SE differs from saved analysis.")
      row<-data.frame(task_id=task$task_id,dataset_id=task$dataset_id,packet_id=task$packet_id,
        scenario_id=task$scenario_id,M=task$M,numeric_stream=task$numeric_stream,B_boot=B,
        estimate=one$estimate,se=one$se,ci_lower=one$ci_lower,ci_upper=one$ci_upper,
        ci_width=one$ci_upper-one$ci_lower,p_one_sided=one$p_one_sided,phi2=one$phi2,
        analysis_status=one$analysis_status,analysis_branch=branch,
        fallback_reason=if(is.null(one$fallback_reason))NA_character_ else one$fallback_reason,
        attempted_hybrid=sum(one$bootstrap$branch=="hybrid"),attempted_cc=sum(one$bootstrap$branch=="cc_only"),
        valid_hybrid=sum(one$bootstrap$branch=="hybrid"&one$bootstrap$valid),
        valid_cc=sum(one$bootstrap$branch=="cc_only"&one$bootstrap$valid),
        mcse_status=metric$status,relative_mcse=metric$relative_mcse,se_mcse=metric$se_mcse,
        relative_mcse_pass=metric$relative_mcse_pass,normal_relative_reference=metric$normal_relative_reference,
        m2=metric$m2,m4=metric$m4,kurtosis=metric$kurtosis,
        variance_of_sample_variance=metric$variance_of_sample_variance,
        selected_branch_requested=B,selected_branch_attempted=nrow(d),selected_branch_valid=sum(d$valid),
        elapsed_sec=run$records$elapsed_sec[match(task$task_id,run$records$task_id)],
        fixed_input_signature=job$frozen_identity$signature,stringsAsFactors=FALSE)
      bootstrap[[length(bootstrap)+1L]]<-row;job_rows[[as.character(B)]]<-row
    }
    a<-job_rows[["1000"]];b<-job_rows[["2000"]]
    same<-identical(a$analysis_branch,b$analysis_branch)
    point_same<-isTRUE(all.equal(a$estimate,b$estimate,tolerance=0))
    if(same&&!point_same)stop("Fixed data and identical analysis branch changed point estimate.")
    available<-same&&a$mcse_status=="available"&&b$mcse_status=="available"
    relative<-if(available)abs(a$se-b$se)/b$se else NA_real_
    pairs_boot[[length(pairs_boot)+1L]]<-data.frame(task_id=task$task_id,dataset_id=task$dataset_id,
      packet_id=task$packet_id,scenario_id=task$scenario_id,M=task$M,numeric_stream=task$numeric_stream,
      branch_1000=a$analysis_branch,branch_2000=b$analysis_branch,same_branch=same,
      point_estimate_same=point_same,se_1000=a$se,se_2000=b$se,relative_se_difference=relative,
      paired_se_pass=if(available)relative<=.05 else NA,
      ci_lower_difference=if(available)a$ci_lower-b$ci_lower else NA_real_,
      ci_upper_difference=if(available)a$ci_upper-b$ci_upper else NA_real_,
      p_1000=a$p_one_sided,p_2000=b$p_one_sided,
      decision_1000=a$phi2,decision_2000=b$phi2,
      decision_flip=if(!anyNA(c(a$phi2,b$phi2)))a$phi2!=b$phi2 else NA,
      comparison_scope="same-branch SE comparison only; 2000 is finite reference",stringsAsFactors=FALSE)
    for(branch in names(job$branch_banks)) {
      bank<-job$branch_banks[[branch]]
      branches[[length(branches)+1L]]<-data.frame(task_id=task$task_id,dataset_id=task$dataset_id,
        numeric_stream=task$numeric_stream,branch=branch,requested=bank$max_budget,
        attempted=nrow(bank$draws),valid=sum(bank$draws$valid),failed=sum(!bank$draws$valid),
        unattempted=bank$max_budget-nrow(bank$draws),stringsAsFactors=FALSE)
    }
  }
  planning<-.precision11_bind(planning);bootstrap<-.precision11_bind(bootstrap)
  paired_B<-.precision11_bind(pairs_B);paired_boot<-.precision11_bind(pairs_boot)
  if(nrow(planning)!=160L||nrow(bootstrap)!=160L||nrow(paired_B)!=40L||nrow(paired_boot)!=40L)stop("Unexpected precision summary task count.")
  planning_variability<-list()
  for(p in unique(planning$packet_id))for(M in unique(planning$M))for(B in plan$B_grid) {
    d<-planning[planning$packet_id==p&planning$M==M&planning$B==B,,drop=FALSE]
    if(nrow(d)!=5L)stop("Missing planning numeric stream.")
    available<-all(d$interval_status=="available")
    planning_variability[[length(planning_variability)+1L]]<-data.frame(packet_id=p,M=M,B=B,n_numeric_streams=nrow(d),
      cc_min=if(available)min(d$n_cc_plan)else NA_real_,cc_max=if(available)max(d$n_cc_plan)else NA_real_,
      cc_range=if(available)diff(range(d$n_cc_plan))else NA_real_,
      cross_stream_cc_pass=if(available)diff(range(d$n_cc_plan))<=1 else NA,
      ess_min=if(available)min(d$planning_ess)else NA_real_,ess_max=if(available)max(d$planning_ess)else NA_real_,
      ess_CV=if(available&&mean(d$planning_ess)>0)stats::sd(d$planning_ess)/mean(d$planning_ess)else NA_real_)
  }
  boot_variability<-list()
  for(id in unique(bootstrap$dataset_id))for(B in plan$B_boot_grid) {
    d<-bootstrap[bootstrap$dataset_id==id&bootstrap$B_boot==B,,drop=FALSE]
    if(nrow(d)!=5L)stop("Missing bootstrap numeric stream.")
    same<-length(unique(d$analysis_branch))==1L
    available<-same&&all(d$mcse_status=="available")
    boot_variability[[length(boot_variability)+1L]]<-data.frame(dataset_id=id,M=d$M[1L],B_boot=B,
      n_numeric_streams=nrow(d),same_branch=same,branch_values=length(unique(d$analysis_branch)),
      se_mean=if(available)mean(d$se)else NA_real_,se_min=if(available)min(d$se)else NA_real_,
      se_max=if(available)max(d$se)else NA_real_,SE_CV=if(available)stats::sd(d$se)/mean(d$se)else NA_real_,
      max_relative_mcse=if(available)max(d$relative_mcse)else NA_real_,
      decision_values=length(unique(d$phi2)),cv_interpretation="five streams descriptive; no high-confidence CV certification")
  }
  planning_variability<-.precision11_bind(planning_variability);boot_variability<-.precision11_bind(boot_variability)
  bchecks<-c(planning$cc_width_pass[planning$B==1000L],
    planning_variability$cross_stream_cc_pass[planning_variability$B==1000L],paired_B$paired_cc_pass)
  # Different realized branches across numeric streams are not comparable SE
  # replications. Preserve the metrics, but do not certify that comparison.
  branch_comparability<-ifelse(boot_variability$same_branch[boot_variability$B_boot==1000L],TRUE,NA)
  schecks<-c(bootstrap$relative_mcse_pass[bootstrap$B_boot==1000L],paired_boot$paired_se_pass,
    branch_comparability)
  classification<-list(schema="tsah_precision11_assessment_v1",test_only=TRUE,
    B_status=.precision11_classify(bchecks),B_boot_status=.precision11_classify(schecks),
    overall_status=.precision11_classify(c(bchecks,schecks)),
    B_failed_checks=sum(!bchecks,na.rm=TRUE),B_unavailable_checks=sum(is.na(bchecks)),
    B_boot_failed_checks=sum(!schecks,na.rm=TRUE),B_boot_unavailable_checks=sum(is.na(schecks)),
    B1000_CC_interval_failures=sum(!planning$cc_width_pass[planning$B==1000L],na.rm=TRUE),
    B1000_cross_stream_failures=sum(!planning_variability$cross_stream_cc_pass[planning_variability$B==1000L],na.rm=TRUE),
    B1000_to_2000_CC_failures=sum(!paired_B$paired_cc_pass,na.rm=TRUE),
    bootstrap1000_relative_mcse_failures=sum(!bootstrap$relative_mcse_pass[bootstrap$B_boot==1000L],na.rm=TRUE),
    bootstrap1000_to_2000_SE_failures=sum(!paired_boot$paired_se_pass,na.rm=TRUE),
    paired_branch_changes=sum(!paired_boot$same_branch),
    mixed_dataset_count=sum(!boot_variability$same_branch[boot_variability$B_boot==1000L]),
    cross_stream_branch_mixed_datasets_at1000=sum(!boot_variability$same_branch[boot_variability$B_boot==1000L]),
    paired_decision_flips=sum(paired_boot$decision_flip,na.rm=TRUE),
    total_bootstrap_attempted=sum(.precision11_bind(branches)$attempted),
    formal_calibration_executions=0L,formal_validation_executions=0L,winner=NULL,
    manuscript_budget_changed=FALSE,precision_certified_for_all_scenarios=FALSE,
    interpretation="Conditional fixed-input screening only. 2000 is a finite computational reference; no automatic budget changes or further draws.")
  tables<-list(planning_prefixes=planning,planning_numeric_variability=planning_variability,
    planning_1000_vs_2000=paired_B,bootstrap_prefixes=bootstrap,
    bootstrap_numeric_variability=boot_variability,bootstrap_1000_vs_2000=paired_boot,
    bootstrap_branch_banks=.precision11_bind(branches))
  for(name in names(tables)).batch4_csv(tables[[name]],file.path(root,paste0(name,".csv")))
  .prediction9_json(classification,file.path(root,"precision_assessment.json"))
  invisible(c(tables,list(assessment=classification)))
}
