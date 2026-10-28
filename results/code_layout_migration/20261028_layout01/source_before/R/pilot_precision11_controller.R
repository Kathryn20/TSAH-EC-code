# Purpose: freeze/execute/resume the authorized Batch11 conditional precision
# pilot. Inputs: immutable Batch8 packets/data, explicit registered streams and
# exact budgets/criteria. Outputs: all requested tasks, raw banks and audit.
# Manuscript 3862145 §5/§6/S3; this does not select/calibrate/validate a design.

.precision11_tasks <- function() {
  rows <- list()
  add <- function(id,phase,packet,scenario=NA_character_,M=200L,j=NA_integer_,dataset=NA_character_) {
    rows[[length(rows)+1L]] <<- data.frame(task_id=id,phase=phase,packet_id=packet,
      dataset_id=dataset,scenario_id=scenario,M=as.integer(M),numeric_stream=as.integer(j),
      B_max=if(phase=="planning")2000L else NA_integer_,
      B_boot_max=if(phase=="bootstrap")2000L else NA_integer_,
      relative_path=file.path(phase,paste0(id,".rds")),stringsAsFactors=FALSE)
  }
  for(p in c("packet03","packet04")) add(paste0(p,"__baseline"),"packets",p)
  for(p in sprintf("packet%02d",1:4)) for(M in c(140L,200L)) for(j in 1:5) {
    add(paste(p,paste0("M",M),paste0("numeric",j),sep="__"),"planning",p,M=M,j=j)
  }
  for(p in c("packet03","packet04")) for(s in c("H0","H1")) {
    id <- paste(p,s,"M200",sep="__");add(id,"stage2",p,s,dataset=id)
  }
  for(p in sprintf("packet%02d",1:4)) for(s in c("H0","H1")) for(j in 1:5) {
    M <- if(p %in% c("packet01","packet02"))140L else 200L
    dataset <- paste(p,s,paste0("M",M),sep="__")
    add(paste(dataset,paste0("bootstrap",j),sep="__"),"bootstrap",p,s,M,j,dataset)
  }
  do.call(rbind,rows)
}

.precision11_prior_paths <- function() sort(unique(c(.prediction9_prior_paths(),
  unlist(lapply(c("results/batch9_pilot","results/batch10_pilot"),list.files,
    pattern="^rng_schedule\\.csv$",recursive=TRUE,full.names=TRUE),use.names=FALSE))))

.precision11_rng <- function(seed) {
  state <- make_complete_trial_streams(seed)[[1L]]
  for(i in 1:11) state <- parallel::nextRNGSubStream(state)
  streams <- list();rows <- list()
  add <- function(key,role,task_id) {
    streams[[key]] <<- state
    rows[[length(rows)+1L]] <<- data.frame(key=key,role=role,task_id=task_id,
      phase="precision11",root_substream_offset=11L,rng_state=paste(state,collapse=":"),stringsAsFactors=FALSE)
    state <<- parallel::nextRNGStream(state)
  }
  tasks <- .precision11_tasks()
  for(i in seq_len(nrow(tasks))) {
    t <- tasks[i,,drop=FALSE]
    roles <- switch(t$phase,packets=c("stage1_baselines","historical_baselines","trial_baselines"),
      planning="planning_prediction",stage2=c("allocation_initial","allocation_remaining","trial_outcomes","historical_outcomes"),
      bootstrap=c("bootstrap_hybrid","bootstrap_cc"))
    for(role in roles) add(paste(t$task_id,role,sep="__"),role,t$task_id)
  }
  list(streams=streams,schedule=do.call(rbind,rows))
}

.precision11_config <- function(base,M,seed) {
  cfg <- base;cfg$M <- as.integer(M);cfg$n_cc_cap <- as.integer(M)
  cfg$B <- 2000L;cfg$B_boot <- 2000L;cfg$seed <- as.integer(seed)
  cfg$run_type <- "precision11_fixed_input_pilot";cfg$test_only <- TRUE
  cfg$budget_interpretation <- "User-approved nested 250/500/1000/2000 numerical pilot; no production budget change."
  validate_prototype_config(cfg);cfg
}

.precision11_old_read <- function(root,relative) {
  old <- readRDS(file.path(root,"plan.rds")); ledger <- readRDS(file.path(root,"checkpoint.rds"))
  path <- file.path(root,relative);raw <- readRDS(path);i <- match(raw$task_id,ledger$records$task_id)
  if(is.na(i) || raw$status!="completed" || ledger$records$status[i]!="completed" ||
     !identical(raw$schema,"tsah_precision_task_v1") ||
     !identical(raw$plan_signature,old$plan_signature) ||
     !identical(unname(tools::md5sum(path)),ledger$records$checkpoint_md5[i])) stop("Modified/incomplete Batch8 input: ",relative)
  raw$value
}

prepare_precision11_pilot <- function(input_root="results/batch8_pilot/20261027_batch8",master_seed=20261105L,
    source_files=sort(unique(c(list.files("R",pattern="\\.R$",full.names=TRUE),"scripts/run_batch11_pilot.R"))),
    manuscript_evidence="results/batch11_verification/manuscript_check.json") {
  master_seed <- .simulation_count(master_seed,"master_seed",1L)
  root <- normalizePath(input_root,mustWork=TRUE);old <- readRDS(file.path(root,"plan.rds"))
  for(i in seq_len(nrow(old$source_fingerprints))) {
    if(!identical(unname(tools::md5sum(old$source_fingerprints$path[i])),old$source_fingerprints$md5[i])) stop("Batch8 source drift.")
  }
  ev <- jsonlite::read_json(manuscript_evidence,simplifyVector=TRUE)
  if(!identical(ev$remote_commit,old$manuscript_commit) || !identical(ev$local_commit,old$manuscript_commit) ||
     old$manuscript_commit!="386214537f8dac33967dbc7576053ab533f0e262") stop("Manuscript mismatch.")
  packets <- datasets <- list();paths <- file.path(root,c("plan.rds","checkpoint.rds","rng_schedule.csv"))
  for(p in c("packet01","packet02")) {
    relative <- file.path("packets",paste0(p,"_baseline.rds"));raw <- .precision11_old_read(root,relative)
    fitpath <- file.path("source_banks",paste0(p,"__working__prediction01.rds"));fit <- .precision11_old_read(root,fitpath)$fit
    packets[[p]] <- list(data=raw$data,fit=fit,origin="batch8_unchanged_baseline_packet",source_path=file.path(root,relative))
    paths <- c(paths,file.path(root,c(relative,fitpath)))
    for(s in c("H0","H1")) {
      path <- file.path("stage2",paste(p,s,"B100.rds",sep="__"));d <- .precision11_old_read(root,path)
      id <- paste(p,s,"M140",sep="__")
      datasets[[id]] <- list(config=d$config,outcomes=d$outcomes,locked_outcomes=d$locked_outcomes,
        final_review=d$final_review,implementation=d$implementation,
        origin="batch8_M140_B100_frozen_analysis_data_not_relabelled",source_path=file.path(root,path),
        original_B=d$config$B,original_B_boot=d$config$B_boot)
      paths <- c(paths,file.path(root,path))
    }
  }
  prior_paths <- .precision11_prior_paths();prior <- .prediction9_prior_states(prior_paths)
  rng <- .precision11_rng(master_seed)
  if(anyDuplicated(rng$schedule$rng_state)||any(rng$schedule$rng_state %in% prior)) stop("Precision11 RNG reuse.")
  cfgs <- setNames(lapply(c(140L,200L),function(M).precision11_config(old$config,M,master_seed)),c("140","200"))
  plan <- list(schema="tsah_precision11_plan_v1",mode="conditional_numeric_precision_pilot",test_only=TRUE,
    manuscript_commit=old$manuscript_commit,manuscript_evidence=ev,input_root=root,
    inherited_plan_signature=old$plan_signature,inherited_packets=packets,inherited_datasets=datasets,
    config_by_M=cfgs,B_grid=c(250L,500L,1000L,2000L),B_boot_grid=c(250L,500L,1000L,2000L),
    packet_ids=sprintf("packet%02d",1:4),numeric_streams=1:5,M_grid=c(140L,200L),
    criteria=list(planning_confidence=.95,planning_CC_interval_width_max=1L,
      planning_cross_stream_CC_range_max=1L,planning_1000_2000_CC_difference_max=1L,
      bootstrap_relative_MCSE_max=.03,bootstrap_1000_2000_relative_SE_difference_max=.05,
      reference_budget=2000L,formal_budget=1000L),
    tasks=.precision11_tasks(),streams=rng$streams,rng_schedule=rng$schedule,master_seed=master_seed,
    input_fingerprints=trial_batch_source_fingerprints(c(paths,manuscript_evidence)),
    source_fingerprints=trial_batch_source_fingerprints(source_files),runtime_environment=.batch4_environment(),
    prior_rng_sources=trial_batch_source_fingerprints(prior_paths),prior_rng_state_count=length(prior),
    main_method="working_Source_PS_Normal_joint_prediction",prediction_method_winner=NULL,
    new_baseline_packets=2L,new_stage2_datasets=4L,inherited_analysis_datasets=4L,
    planning_banks=40L,predictive_cohorts_max=80000L,planning_prefixes=160L,
    bootstrap_jobs=40L,primary_bootstrap_draws_max=80000L,all_branch_attempted_draws_max=160000L,
    bootstrap_prefixes=160L,complete_two_stage_trials=0L,formal_calibration_executions=0L,
    formal_validation_executions=0L,winner=NULL,production_B_changed=FALSE,production_B_boot_changed=FALSE,
    scope="Supplied x41; unconditional Stage1 X, no Stage1 Y/gate/map; no q/pi/error/power inference.",
    pairing="Nested prefixes within each bank; fresh streams across M/jobs. Shared baselines within packet; no unverified cross-cohort outcome/index identity.")
  plan$plan_signature <- .simulation_signature(plan);.validate_precision11_plan(plan);plan
}

.validate_precision11_plan <- function(plan) {
  if(!is.list(plan)||!identical(plan$schema,"tsah_precision11_plan_v1")||!isTRUE(plan$test_only)||
     !identical(plan$plan_signature,.simulation_signature(plan[setdiff(names(plan),"plan_signature")]))) stop("Invalid/modified precision11 plan.")
  if(!identical(plan$tasks,.precision11_tasks()) || !identical(plan$B_grid,c(250L,500L,1000L,2000L)) ||
     !identical(plan$B_boot_grid,plan$B_grid) || !identical(plan$M_grid,c(140L,200L)) ||
     !identical(plan$numeric_streams,1:5)) stop("Precision11 task/budget drift.")
  expected_criteria <- list(planning_confidence=.95,planning_CC_interval_width_max=1L,
    planning_cross_stream_CC_range_max=1L,planning_1000_2000_CC_difference_max=1L,
    bootstrap_relative_MCSE_max=.03,bootstrap_1000_2000_relative_SE_difference_max=.05,
    reference_budget=2000L,formal_budget=1000L)
  if(!identical(plan$criteria,expected_criteria)||plan$main_method!="working_Source_PS_Normal_joint_prediction"||
     !is.null(plan$winner)||!is.null(plan$prediction_method_winner)||isTRUE(plan$production_B_changed)||isTRUE(plan$production_B_boot_changed)) stop("Precision11 method/criteria/scope drift.")
  counts <- c(new_baseline_packets=2L,new_stage2_datasets=4L,inherited_analysis_datasets=4L,
    planning_banks=40L,predictive_cohorts_max=80000L,planning_prefixes=160L,
    bootstrap_jobs=40L,primary_bootstrap_draws_max=80000L,all_branch_attempted_draws_max=160000L,
    bootstrap_prefixes=160L,complete_two_stage_trials=0L,formal_calibration_executions=0L,formal_validation_executions=0L)
  if(any(vapply(names(counts),function(k)!identical(plan[[k]],counts[[k]]),logical(1)))) stop("Precision11 counts changed.")
  rng <- .precision11_rng(plan$master_seed)
  if(!identical(plan$streams,rng$streams)||!identical(plan$rng_schedule,rng$schedule)) stop("Precision11 streams changed.")
  for(field in c("input_fingerprints","source_fingerprints","prior_rng_sources")) {
    if(!identical(plan[[field]],trial_batch_source_fingerprints(plan[[field]]$path))) stop("Precision11 source/input/registry drift: ",field)
  }
  if(!identical(plan$runtime_environment,.batch4_environment())||
     any(plan$rng_schedule$rng_state %in% .prediction9_prior_states(plan$prior_rng_sources$path))) stop("Precision11 environment/RNG drift.")
  old <- readRDS(file.path(plan$input_root,"plan.rds"))
  if(!identical(old$plan_signature,plan$inherited_plan_signature)) stop("Inherited source seal mismatch.")
  for(p in c("packet01","packet02")) {
    saved <- .precision11_old_read(plan$input_root,file.path("packets",paste0(p,"_baseline.rds")))
    saved_fit <- .precision11_old_read(plan$input_root,file.path("source_banks",paste0(p,"__working__prediction01.rds")))$fit
    if(!identical(plan$inherited_packets[[p]]$data,saved$data)||
       !identical(.simulation_signature(plan$inherited_packets[[p]]$fit),.simulation_signature(saved_fit))) stop("Inherited baseline/provider payload changed.")
    for(s in c("H0","H1")) {
      d <- .precision11_old_read(plan$input_root,file.path("stage2",paste(p,s,"B100.rds",sep="__")))
      frozen <- plan$inherited_datasets[[paste(p,s,"M140",sep="__")]]
      for(k in c("config","outcomes","locked_outcomes","final_review")) {
        if(!identical(frozen[[k]],d[[k]]))stop("Inherited analysis input changed: ",k)
      }
      if(!identical(.simulation_signature(frozen$implementation),.simulation_signature(d$implementation)))stop("Inherited operational state changed.")
    }
  }
  expected_cfg <- setNames(lapply(c(140L,200L),function(M).precision11_config(old$config,M,plan$master_seed)),c("140","200"))
  if(!identical(plan$config_by_M,expected_cfg)) stop("Precision11 scientific config changed.")
  invisible(TRUE)
}

read_precision11_pilot <- function(output_dir) {
  root <- normalizePath(output_dir,mustWork=TRUE)
  plan <- readRDS(file.path(root,"plan.rds"));manifest <- readRDS(file.path(root,"checkpoint.rds"))
  list(plan=plan,manifest=manifest,records=manifest$records,output_dir=root)
}

.precision11_read_task <- function(plan,root,records,id) {
  i <- match(id,plan$tasks$task_id);if(is.na(i)) stop("Unknown precision11 task.")
  task <- plan$tasks[i,,drop=FALSE];path <- file.path(root,task$relative_path)
  if(!file.exists(path)) stop("Missing completed precision11 task: ",id)
  x <- readRDS(path);hash <- unname(tools::md5sum(path))
  if(!identical(x$schema,"tsah_precision11_task_v1")||x$status!="completed"||
     !identical(x$plan_signature,plan$plan_signature)||!identical(x$task_id,id)||!identical(x$task,task)||
     (!is.na(records$checkpoint_md5[i])&&!identical(hash,records$checkpoint_md5[i]))) stop("Changed precision11 checkpoint: ",id)
  x
}

.precision11_task_streams <- function(plan,task) {
  rows <- plan$rng_schedule[plan$rng_schedule$task_id==task$task_id,,drop=FALSE]
  setNames(plan$streams[rows$key],rows$role)
}

# No bootstrap/final analysis here: create exactly four outcome-complete inputs.
.precision11_stage2_data <- function(data,planning,config,streams) {
  audit <- new_prototype_audit(config);context <- new.env(parent=emptyenv())
  tryCatch({
    context$data <- data;context$data$truth <- calibrate_prototype_truth(config)
    context$implementation <- implement_stage2(context$data,planning,config,streams,audit)
    review <- list(eligible=TRUE,reason="synthetic_sources_harmonized_by_DGP",
      provenance="precision11_review_fixed_before_outcomes_not_clinical_review",
      reviewed_ids=context$implementation$locked_ec$id,review_stage="final",outcome_blind=TRUE)
    audit_event(audit,"final_review_record","fixed_before_outcome_generation",review)
    context$outcomes <- draw_prototype_outcomes(context$implementation,context$data$historical,
      context$data$truth,config,streams,audit)
    idx <- match(context$implementation$locked_ec$id,context$outcomes$historical$id)
    if(anyNA(idx))stop("Locked EC disappeared.")
    locked <- context$outcomes$historical[idx,,drop=FALSE]
    if(!identical(locked$id,context$implementation$locked_ec$id))stop("EC lock changed.")
    list(config=config,data=context$data,plan=planning,implementation=context$implementation,
      outcomes=context$outcomes,locked_outcomes=locked,final_review=review,streams=streams,
      audit=list(config=config,events=audit$events),origin="precision11_new_M200_B1000_numeric1_fixed_before_analysis",
      final_bootstrap_executed=FALSE,Stage1_outcomes_generated=FALSE,run_status="completed")
  },error=function(e){e$precision11_partial_context<-as.list(context);e$precision11_audit<-audit$events;stop(e)})
}

.precision11_execute_task <- function(task,plan,root,records) {
  cfg <- plan$config_by_M[[as.character(task$M)]];streams <- .precision11_task_streams(plan,task)
  if(task$phase=="packets") {
    data <- generate_prototype_data(cfg,streams)
    provider <- prediction_freeze_provider(data$stage1,data$historical,cfg,"working")
    return(list(data=data,fit=provider$fit,source_status=provider$status,source_reason=provider$reason,
      config=cfg,streams=streams,packet_id=task$packet_id,
      Stage1_outcomes_generated=FALSE,origin="precision11_new_unconditional_baseline_packet"))
  }
  if(task$phase=="planning") {
    packet <- if(task$packet_id %in% names(plan$inherited_packets)) plan$inherited_packets[[task$packet_id]] else {
      .precision11_read_task(plan,root,records,paste0(task$packet_id,"__baseline"))$value
    }
    return(precision11_plan_bank(packet$data$stage1,packet$data$historical,cfg,streams$planning_prediction,fit=packet$fit))
  }
  if(task$phase=="stage2") {
    packet <- .precision11_read_task(plan,root,records,paste0(task$packet_id,"__baseline"))$value
    pid <- paste(task$packet_id,"M200","numeric1",sep="__")
    bank <- .precision11_read_task(plan,root,records,pid)$value
    cfg$B <- 1000L;cfg$scenario <- task$scenario_id
    prefix <- prediction_plan_prefix(bank,cfg,1000L)
    return(.precision11_stage2_data(packet$data,prefix,cfg,streams))
  }
  if(task$phase=="bootstrap") {
    fixed <- if(task$dataset_id %in% names(plan$inherited_datasets)) plan$inherited_datasets[[task$dataset_id]] else {
      .precision11_read_task(plan,root,records,task$dataset_id)$value
    }
    return(precision11_bootstrap_prefixes(fixed$outcomes$trial,fixed$locked_outcomes,fixed$config,
      streams,budgets=plan$B_boot_grid,ec_eligible=fixed$implementation$ec_eligible,final_review=fixed$final_review))
  }
  stop("Unknown precision11 phase.")
}

run_precision11_pilot <- function(plan,output_dir,resume=FALSE,progress=NULL) {
  .validate_precision11_plan(plan)
  if(!is.logical(resume)||length(resume)!=1L||is.na(resume)||(!is.null(progress)&&!is.function(progress))) stop("Invalid precision11 resume/progress.")
  root <- normalizePath(output_dir,mustWork=FALSE)
  if(resume) {
    saved <- read_precision11_pilot(root);.validate_precision11_plan(saved$plan)
    if(!identical(saved$plan$plan_signature,plan$plan_signature))stop("Resume requires original precision11 plan.")
    manifest <- saved$manifest
  } else {
    if(file.exists(root))stop("Precision11 output must be a NEW directory.")
    for(d in c(unique(plan$tasks$phase),"failures"))dir.create(file.path(root,d),recursive=TRUE)
    .batch4_rds(plan,file.path(root,"plan.rds"));.batch4_csv(plan$rng_schedule,file.path(root,"rng_schedule.csv"))
    .batch4_csv(plan$tasks,file.path(root,"requested_tasks.csv"))
    .prediction9_json(plan[setdiff(names(plan),c("inherited_packets","inherited_datasets","streams"))],file.path(root,"plan.json"))
    records <- plan$tasks;records$status <- "not_started";records$attempts <- 0L
    records$checkpoint_md5 <- NA_character_;records$error_message <- NA_character_;records$elapsed_sec <- NA_real_
    manifest <- list(schema="tsah_precision11_manifest_v1",plan_signature=plan$plan_signature,status="not_started",records=records)
  }
  if(!identical(manifest$schema,"tsah_precision11_manifest_v1")||!identical(manifest$plan_signature,plan$plan_signature)||
     !identical(manifest$records[names(plan$tasks)],plan$tasks))stop("Foreign precision11 ledger.")
  persist <- function(){.batch4_rds(manifest,file.path(root,"checkpoint.rds"));.batch4_csv(manifest$records,file.path(root,"task_records.csv"))}
  manifest$status <- "running";persist()
  for(i in seq_len(nrow(plan$tasks))) {
    task <- plan$tasks[i,,drop=FALSE];id <- task$task_id;path <- file.path(root,task$relative_path)
    if(file.exists(path)) {
      x <- .precision11_read_task(plan,root,manifest$records,id)
      manifest$records$status[i] <- "completed";manifest$records$checkpoint_md5[i] <- unname(tools::md5sum(path))
      manifest$records$elapsed_sec[i] <- x$elapsed_sec;manifest$records$error_message[i] <- NA_character_;next
    }
    if(manifest$records$status[i]=="completed")stop("Completed precision11 task missing: ",id)
    manifest$records$status[i] <- "running";manifest$records$attempts[i] <- manifest$records$attempts[i]+1L;persist()
    started <- proc.time()[["elapsed"]]
    tryCatch({
      value <- .precision11_execute_task(task,plan,root,manifest$records)
      if(task$phase=="planning"&&
         (value$B_max!=2000L||length(value$predictive_scores)>2000L))stop("Planning output exceeded fixed bank budget.")
      if(task$phase=="bootstrap") {
        attempted <- sum(vapply(value$branch_banks,function(x)nrow(x$draws),integer(1)))
        if(length(value$branch_banks)>2L||attempted>4000L||
           any(vapply(value$branch_banks,function(x)x$max_budget!=2000L||nrow(x$draws)>2000L,logical(1))))stop("Bootstrap output exceeded fixed branch budget.")
      }
      artifact <- list(schema="tsah_precision11_task_v1",plan_signature=plan$plan_signature,
        task_id=id,task=task,status="completed",value=value,elapsed_sec=proc.time()[["elapsed"]]-started)
      .batch4_rds(artifact,path);manifest$records$status[i] <- "completed"
      manifest$records$checkpoint_md5[i] <- unname(tools::md5sum(path));manifest$records$elapsed_sec[i] <- artifact$elapsed_sec
      manifest$records$error_message[i] <- NA_character_;persist()
    },error=function(e){
      manifest$status <<- "incomplete_execution";manifest$records$status[i] <<- "failed";manifest$records$error_message[i] <<- conditionMessage(e)
      .batch4_rds(list(task=task,plan_signature=plan$plan_signature,error=conditionMessage(e),calls=lapply(sys.calls(),deparse),
        partial_stage2=e$precision11_partial_context,partial_audit=e$precision11_audit,
        partial_bootstrap=e$partial_output,statistical_decision_assigned=FALSE),
        file.path(root,"failures",paste0(id,"__attempt",manifest$records$attempts[i],".rds")))
      persist();stop(e)
    })
    if(!is.null(progress))tryCatch(progress(manifest$records,task),error=function(e){
      manifest$status <<- "incomplete_execution"
      .batch4_rds(list(task=task,error=conditionMessage(e),stage="progress_callback",completed_checkpoint_preserved=TRUE,
        statistical_decision_assigned=FALSE),file.path(root,"failures",paste0(id,"__progress.rds")));persist();stop(e)
    })
  }
  manifest$status <- "completed";persist();read_precision11_pilot(root)
}
