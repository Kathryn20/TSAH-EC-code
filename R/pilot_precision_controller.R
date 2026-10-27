# Source/inner-numerical precision pilot only, not operating characteristics.
# Purpose: bind two baseline packets, fixed inputs, paired components and budgets.
# Inputs: prespecified seed/sources. Outputs: sealed plan, checkpoints and tables.
# Source: manuscript 3862145 Sections 5--7 and Supplement S3 numerical fallback.

.pilot8_prior_rng_paths <- function() {
  roots <- c("results/batch4_pilots","results/batch5_debug","results/batch6_debug",
             "results/batch7_debug","results/calibration","results/validation")
  sort(unique(unlist(lapply(roots[dir.exists(roots)], list.files,
    pattern="^rng_schedule\\.csv$",recursive=TRUE,full.names=TRUE),use.names=FALSE)))
}

.pilot8_prior_states <- function(paths) {
  if (!is.character(paths) || anyNA(paths) || anyDuplicated(paths) || any(!file.exists(paths))) stop("Invalid prior RNG registry.")
  if (!length(paths)) return(character())
  unique(unlist(lapply(paths,function(path) {
    x <- utils::read.csv(path,stringsAsFactors=FALSE)
    if (!"rng_state" %in% names(x) || !is.character(x$rng_state) || anyNA(x$rng_state)) stop("Malformed RNG schedule: ",path)
    x$rng_state
  }),use.names=FALSE))
}

.pilot8_json <- function(value,path) .batch4_atomic(path,function(tmp) jsonlite::write_json(
  value,tmp,pretty=TRUE,auto_unbox=TRUE,null="null",na="null",digits=16))

# No baseline/patient draw occurs here; the historical stream factory is unchanged.
.pilot8_component_schedule <- function(master_seed,prior_states) {
  base <- make_complete_trial_streams(master_seed)
  state <- base[[1L]]
  for (i in 1:5) state <- parallel::nextRNGSubStream(state)
  components <- list(); rows <- list(); index <- 0L
  add <- function(key,packet=NA_character_,scenario=NA_character_,numeric_stream=NA_integer_,role) {
    components[[key]] <<- state
    rows[[length(rows)+1L]] <<- data.frame(key=key,phase="precision_pilot",packet_id=packet,
      scenario_id=scenario,numeric_stream=numeric_stream,component=role,
      stream_index=index,root_substream_offset=5L,rng_state=paste(state,collapse=":"),stringsAsFactors=FALSE)
    state <<- parallel::nextRNGStream(state); index <<- index+1L
  }
  ordinary <- setdiff(names(make_prototype_streams(1L)),"planning_prediction")
  for (packet in c("packet01","packet02")) {
    for (role in ordinary) add(paste(packet,role,sep="__"),packet=packet,role=role)
    for (j in 1:3) add(paste(packet,sprintf("prediction%02d",j),sep="__"),packet=packet,numeric_stream=j,role="planning_prediction")
    for (scenario in c("H0","H1")) for (j in 1:3) for (branch in c("hybrid","cc")) {
      add(paste(packet,scenario,sprintf("bootstrap%02d",j),branch,sep="__"),packet,scenario,j,paste0("bootstrap_",branch))
    }
  }
  for (source in c("trial","history")) add(paste0("evaluation__",source),role=paste0("evaluation_",source))
  schedule <- do.call(rbind,rows); rownames(schedule) <- NULL
  if (nrow(schedule)!=50L || anyDuplicated(schedule$rng_state) || any(schedule$rng_state %in% prior_states)) stop("Precision pilot stream reuse detected.")
  list(components=components,schedule=schedule)
}

.pilot8_config <- function(scenario,seed,B=100L,B_boot=100L) {
  cfg <- prototype_config(scenario=scenario,n_S=68L,x=41L,M=140L,n_H=230L,
    lambda=.5,kappa=.5,rho_min=.1,xi=.5,B=B,B_boot=B_boot,seed=seed)
  cfg$r_L <- 28L; cfg$r_U <- 45L
  cfg$manuscript_commit <- "386214537f8dac33967dbc7576053ab533f0e262"
  cfg$run_type <- "fixed_input_precision_pilot"
  cfg$test_only <- TRUE
  cfg$budget_interpretation <- "Predeclared small numerical pilot; does not revise manuscript production budgets."
  validate_prototype_config(cfg)
  cfg
}

.pilot8_packet_streams <- function(plan,packet) {
  streams <- setNames(lapply(names(make_prototype_streams(1L)),function(role) {
    key <- if (role=="planning_prediction") paste(packet,"prediction01",sep="__") else paste(packet,role,sep="__")
    plan$components[[key]]
  }),names(make_prototype_streams(1L)))
  .simulation_streams(streams,names(make_prototype_streams(1L)))
  streams
}

.pilot8_tasks <- function() {
  tasks <- list()
  add <- function(id,phase,packet=NA_character_,scenario=NA_character_,method=NA_character_,j=NA_integer_,B=NA_integer_,B_boot=NA_integer_) {
    tasks[[length(tasks)+1L]] <<- data.frame(task_id=id,phase=phase,packet_id=packet,
      scenario_id=scenario,method=method,numeric_stream=j,B=B,B_boot=B_boot,stringsAsFactors=FALSE)
  }
  for (p in c("packet01","packet02")) add(paste0(p,"_baseline"),"packets",p)
  add("evaluation_baselines","evaluation")
  for (p in c("packet01","packet02")) for (method in c("working","oracle_population_density_ratio")) for (j in 1:3) {
    add(paste(p,method,sprintf("prediction%02d",j),sep="__"),"source_banks",p,method=method,j=j,B=250L)
  }
  for (p in c("packet01","packet02")) for (s in c("H0","H1")) for (B in c(50L,100L,250L)) {
    add(paste(p,s,sprintf("B%03d",B),sep="__"),"stage2",p,s,"working",1L,B,100L)
  }
  for (p in c("packet01","packet02")) for (s in c("H0","H1")) for (j in 1:3) {
    add(paste(p,s,sprintf("numeric%02d",j),sep="__"),"bootstrap",p,s,"working",j,100L,500L)
  }
  do.call(rbind,tasks)
}

prepare_precision_pilot <- function(master_seed=20261031L,
    source_files=sort(list.files("R",pattern="\\.R$",full.names=TRUE)),
    prior_rng_schedule_files=.pilot8_prior_rng_paths()) {
  master_seed <- .simulation_count(master_seed,"master_seed",1L)
  prior <- .pilot8_prior_states(prior_rng_schedule_files)
  registered <- .pilot8_prior_rng_paths()
  if (!all(normalizePath(registered,winslash="/") %in% normalizePath(prior_rng_schedule_files,winslash="/"))) stop("Precision pilot cannot omit registered prior streams.")
  rng <- .pilot8_component_schedule(master_seed,prior)
  tasks <- .pilot8_tasks()
  payload <- list(schema="tsah_precision_pilot_plan_v1",mode="working_oracle_precision_pilot",
    manuscript_commit="386214537f8dac33967dbc7576053ab533f0e262",master_seed=master_seed,
    config=.pilot8_config("H1",master_seed),B_grid=c(50L,100L,250L),B_boot_grid=c(100L,250L,500L),
    packet_ids=c("packet01","packet02"),scenario_ids=c("H0","H1"),numeric_streams=1:3,
    evaluation_per_source=1000L,tasks=tasks,components=rng$components,rng_schedule=rng$schedule,
    source_fingerprints=trial_batch_source_fingerprints(source_files),runtime_environment=.batch4_environment(),
    prior_rng_sources=if(length(prior_rng_schedule_files)) trial_batch_source_fingerprints(prior_rng_schedule_files) else data.frame(path=character(),md5=character()),
    prior_rng_state_count=length(prior),test_only=TRUE,target_status="not_calibrated",
    oracle_scope="unscreened_scores_and_planning_only_not_final_analysis",
    complete_two_stage_trials=0L,formal_calibration_trial_executions=0L,formal_validation_trial_executions=0L,
    pairing="Shared baselines/component streams; no unverified cross-cohort bootstrap-index or potential-outcome equality claim.")
  payload$plan_signature <- .simulation_signature(payload)
  .validate_precision_pilot_plan(payload)
  payload
}

.validate_precision_pilot_plan <- function(plan,verify_sources=TRUE) {
  if (!is.list(plan) || !identical(plan$schema,"tsah_precision_pilot_plan_v1") ||
      !identical(plan$mode,"working_oracle_precision_pilot") || !isTRUE(plan$test_only) ||
      !identical(plan$plan_signature,.simulation_signature(plan[setdiff(names(plan),"plan_signature")]))) stop("Changed or invalid precision pilot plan.")
  if (!identical(plan$B_grid,c(50L,100L,250L)) || !identical(plan$B_boot_grid,c(100L,250L,500L)) ||
      nrow(plan$tasks)!=39L || anyDuplicated(plan$tasks$task_id) || nrow(plan$rng_schedule)!=50L ||
      anyDuplicated(plan$rng_schedule$rng_state) ||
      !identical(plan$config,.pilot8_config("H1",plan$master_seed))) stop("Precision pilot scope/budget/identity changed.")
  if (!identical(plan$tasks,.pilot8_tasks()) || !identical(plan$packet_ids,c("packet01","packet02")) ||
      !identical(plan$scenario_ids,c("H0","H1")) || !identical(plan$numeric_streams,1:3) ||
      !identical(plan$evaluation_per_source,1000L) ||
      !identical(plan$oracle_scope,"unscreened_scores_and_planning_only_not_final_analysis") ||
      plan$complete_two_stage_trials!=0L || plan$formal_calibration_trial_executions!=0L ||
      plan$formal_validation_trial_executions!=0L) stop("Precision task manifest or scientific scope changed.")
  rng <- .pilot8_component_schedule(plan$master_seed,character())
  if (!identical(plan$components,rng$components) || !identical(plan$rng_schedule,rng$schedule)) stop("Precision states differ from prespecified seed/namespace.")
  expected <- vapply(plan$components,paste,character(1),collapse=":")
  if (!identical(names(expected),plan$rng_schedule$key) || !identical(unname(expected),plan$rng_schedule$rng_state)) stop("Component schedule does not match actual states.")
  if (verify_sources && (!identical(plan$source_fingerprints,trial_batch_source_fingerprints(plan$source_fingerprints$path)) ||
      !identical(plan$runtime_environment,.batch4_environment()))) stop("Precision pilot sources/runtime changed; refusing run/resume.")
  if (verify_sources && nrow(plan$prior_rng_sources) && !identical(plan$prior_rng_sources,
      trial_batch_source_fingerprints(plan$prior_rng_sources$path))) stop("Previously registered RNG schedules changed.")
  if (verify_sources && any(plan$rng_schedule$rng_state %in% .pilot8_prior_states(plan$prior_rng_sources$path))) stop("Precision states reuse registered earlier states.")
  invisible(TRUE)
}

# Purpose: execute one fixed-input Stage 2 on a supplied packet and stored plan
# prefix. No baseline regeneration, Stage 1 Y, gate or mapping lookup occurs.
.pilot8_stage2 <- function(data,planning,config,streams) {
  validate_prototype_config(config)
  audit <- new_prototype_audit(config); context <- new.env(parent=emptyenv()); timings <- numeric()
  stage <- function(name,expr) {
    audit_event(audit,name,"stage_started"); t <- proc.time()[["elapsed"]]
    value <- eval(substitute(expr),parent.frame())
    timings[[name]] <<- proc.time()[["elapsed"]]-t
    audit_event(audit,name,"stage_completed",list(elapsed_sec=timings[[name]])); value
  }
  tryCatch({
    context$data <- data; context$data$truth <- calibrate_prototype_truth(config)
    context$plan <- planning
    context$implementation <- stage("stage2_implementation",implement_stage2(context$data,planning,config,streams,audit))
    review <- list(eligible=TRUE,reason="synthetic_sources_harmonized_by_DGP",
      provenance="precision_pilot_explicit_final_DGP_assumption_not_clinical_review",
      reviewed_ids=context$implementation$locked_ec$id,review_stage="final",outcome_blind=TRUE)
    audit_event(audit,"final_review_record","fixed_before_outcome_generation",review)
    context$outcomes <- stage("outcome_generation",draw_prototype_outcomes(context$implementation,
      context$data$historical,context$data$truth,config,streams,audit))
    index <- match(context$implementation$locked_ec$id,context$outcomes$historical$id)
    if (anyNA(index)) stop("Locked EC disappeared before analysis.")
    locked <- context$outcomes$historical[index,,drop=FALSE]
    context$analysis <- stage("final_analysis",analyze_locked_stage2(context$outcomes$trial,locked,
      context$implementation$locked_ec$id,config$M,config,streams,
      n_cc_final=context$implementation$operation$n_cc_final,
      operational_eligible=context$implementation$ec_eligible,final_review=review,audit=audit))
    if (!identical(locked$id,context$implementation$locked_ec$id)) stop("Lock membership changed.")
    list(config=config,streams=streams,data=context$data,plan=planning,
      implementation=context$implementation,outcomes=context$outcomes,analysis=context$analysis,
      locked_outcomes=locked,final_review=review,
      audit=list(config=config,events=audit$events),timings=timings,
      run_status="completed",test_mode=FALSE,test_only=TRUE,
      provenance="fixed-input working path only; not a conditional Stage1 or complete-design sample")
  },error=function(error) {
    error$pilot_partial_context <- as.list(context); error$pilot_audit <- audit$events
    stop(error)
  })
}

.pilot8_checkpoint_path <- function(root,task) file.path(root,task$phase,paste0(task$task_id,".rds"))

.pilot8_read_task <- function(root,task,plan) {
  path <- .pilot8_checkpoint_path(root,task)
  x <- readRDS(path)
  if (!is.list(x) || !identical(x$schema,"tsah_precision_task_v1") ||
      !identical(x$plan_signature,plan$plan_signature) || !identical(x$task_id,task$task_id) ||
      !identical(x$status,"completed")) stop("Foreign or invalid precision checkpoint: ",task$task_id)
  x
}

# Purpose: run/resume the 39 fixed tasks; each bank/path is checkpointed once.
# Inputs: sealed plan, new directory/resume flag. Outputs: all requested states,
# full banks/patient snapshots and descriptive tables. Errors stop, never phi=0.
run_precision_pilot <- function(plan,output_dir,resume=FALSE,progress=NULL) {
  .validate_precision_pilot_plan(plan)
  if (!is.logical(resume) || length(resume)!=1L || is.na(resume) ||
      (!is.null(progress) && !is.function(progress))) stop("Invalid resume/progress control.")
  root <- .complete_audit_directory(output_dir,must_be_new=!resume)
  if (resume) {
    if (!file.exists(file.path(root,"plan.rds")) || !identical(readRDS(file.path(root,"plan.rds")),plan)) stop("Resume requires original precision plan.")
    manifest <- readRDS(file.path(root,"checkpoint.rds"))
  } else {
    if (!dir.create(root,recursive=TRUE)) stop("Cannot create precision output directory.")
    for (phase in unique(plan$tasks$phase)) dir.create(file.path(root,phase))
    dir.create(file.path(root,"failures"))
    .batch4_rds(plan,file.path(root,"plan.rds")); .batch4_csv(plan$rng_schedule,file.path(root,"rng_schedule.csv"))
    .pilot8_json(plan[c("schema","mode","manuscript_commit","master_seed","B_grid","B_boot_grid",
      "packet_ids","scenario_ids","numeric_streams","evaluation_per_source","tasks","source_fingerprints",
      "runtime_environment","prior_rng_sources","prior_rng_state_count","oracle_scope","plan_signature","pairing")],file.path(root,"plan.json"))
    records <- plan$tasks; records$status <- "not_started"; records$attempts <- 0L
    records$checkpoint_md5 <- NA_character_; records$error_message <- NA_character_; records$elapsed_sec <- NA_real_
    manifest <- list(schema="tsah_precision_manifest_v1",plan_signature=plan$plan_signature,status="not_started",records=records)
  }
  if (!identical(manifest$plan_signature,plan$plan_signature) ||
      !identical(manifest$records$task_id,plan$tasks$task_id)) stop("Precision checkpoint has foreign tasks.")
  persist <- function() {
    manifest$updated_utc <<- format(Sys.time(),"%Y-%m-%dT%H:%M:%SZ",tz="UTC")
    .batch4_rds(manifest,file.path(root,"checkpoint.rds"))
    .batch4_csv(manifest$records,file.path(root,"task_records.csv"))
  }
  get_value <- function(id) {
    task <- plan$tasks[match(id,plan$tasks$task_id),,drop=FALSE]
    .pilot8_read_task(root,task,plan)$value
  }
  manifest$status <- "running"; persist()
  for (i in seq_len(nrow(plan$tasks))) {
    task <- plan$tasks[i,,drop=FALSE]; id <- task$task_id; path <- .pilot8_checkpoint_path(root,task)
    if (file.exists(path)) {
      x <- .pilot8_read_task(root,task,plan); hash <- unname(tools::md5sum(path))
      if (!is.na(manifest$records$checkpoint_md5[i]) && !identical(hash,manifest$records$checkpoint_md5[i])) stop("Completed precision checkpoint changed: ",id)
      manifest$records$status[i] <- "completed"; manifest$records$checkpoint_md5[i] <- hash
      manifest$records$elapsed_sec[i] <- x$elapsed_sec
      manifest$records$error_message[i] <- NA_character_
      next
    }
    if (manifest$records$status[i]=="completed") stop("Completed precision checkpoint missing: ",id)
    manifest$records$attempts[i] <- manifest$records$attempts[i]+1L; persist()
    started <- proc.time()[["elapsed"]]
    result <- tryCatch({
      cfg <- plan$config
      if (task$phase=="packets") {
        streams <- .pilot8_packet_streams(plan,task$packet_id)
        value <- list(packet_id=task$packet_id,config=cfg,streams=streams,
          data=generate_prototype_data(cfg,streams),stage1_outcomes_generated=FALSE,
          interpretation="Unconditional baselines; x supplied separately, no conditional-q claim.")
      } else if (task$phase=="evaluation") {
        trial <- with_prototype_rng(plan$components$evaluation__trial,
          .prototype_draw_baselines(1000L,"EVAL_T"))
        history <- with_prototype_rng(plan$components$evaluation__history,{
          shifted <- stats::rbinom(1000L,1L,1-cfg$lambda)==1L
          .prototype_draw_baselines(1000L,"EVAL_H",shifted)
        })
        trial$evaluation_source <- "trial"; history$evaluation_source <- "history"
        value <- rbind(trial,history)
      } else if (task$phase=="source_banks") {
        packet <- get_value(paste0(task$packet_id,"_baseline")); cfg$B <- 250L
        stream <- plan$components[[paste(task$packet_id,sprintf("prediction%02d",task$numeric_stream),sep="__")]]
        value <- pilot_source_plan_bank(packet$data$stage1,packet$data$historical,cfg,stream,task$method)
      } else if (task$phase=="stage2") {
        packet <- get_value(paste0(task$packet_id,"_baseline"))
        bank <- get_value(paste(task$packet_id,"working","prediction01",sep="__"))
        cfg <- .pilot8_config(task$scenario_id,plan$master_seed,task$B,100L)
        planning <- pilot_source_plan_prefix(bank,cfg,task$B)
        value <- .pilot8_stage2(packet$data,planning,cfg,.pilot8_packet_streams(plan,task$packet_id))
      } else if (task$phase=="bootstrap") {
        fixed <- get_value(paste(task$packet_id,task$scenario_id,"B100",sep="__"))
        streams <- setNames(lapply(c("hybrid","cc"),function(branch) plan$components[[
          paste(task$packet_id,task$scenario_id,sprintf("bootstrap%02d",task$numeric_stream),branch,sep="__")]]),
          c("bootstrap_hybrid","bootstrap_cc"))
        value <- pilot_analyze_bootstrap_prefixes(fixed$outcomes$trial,fixed$locked_outcomes,
          fixed$config,streams,budgets=plan$B_boot_grid,
          ec_eligible=fixed$implementation$ec_eligible,final_review=fixed$final_review)
      } else stop("Unknown precision task phase.")
      list(schema="tsah_precision_task_v1",plan_signature=plan$plan_signature,
        task_id=id,status="completed",value=value,elapsed_sec=proc.time()[["elapsed"]]-started)
    },error=identity)
    if (inherits(result,"error")) {
      manifest$status <- "failed"; manifest$records$status[i] <- "failed"
      manifest$records$error_message[i] <- conditionMessage(result); persist()
      .batch4_rds(list(task=task,plan_signature=plan$plan_signature,
        error=list(class=class(result),message=conditionMessage(result)),
        partial_stage2=result$pilot_partial_context,partial_audit=result$pilot_audit,
        partial_bootstrap=result$partial_output,statistical_decision_assigned=FALSE),
        file.path(root,"failures",paste0(id,"__attempt",manifest$records$attempts[i],".rds")))
      stop(result)
    }
    .batch4_rds(result,path)
    manifest$records$status[i] <- "completed"; manifest$records$checkpoint_md5[i] <- unname(tools::md5sum(path))
    manifest$records$elapsed_sec[i] <- result$elapsed_sec; manifest$records$error_message[i] <- NA_character_
    persist()
    if (!is.null(progress)) {
      callback_error <- tryCatch({progress(manifest$records,task);NULL},error=identity)
      if (inherits(callback_error,"error")) {
        manifest$status <- "failed"; persist()
        .batch4_rds(list(task=task,stage="progress_callback",message=conditionMessage(callback_error),
          plan_signature=plan$plan_signature,completed_checkpoint_preserved=TRUE,statistical_decision_assigned=FALSE),
          file.path(root,"failures",paste0(id,"__progress__attempt",manifest$records$attempts[i],".rds")))
        stop(callback_error)
      }
    }
  }
  manifest$status <- "completed"; persist()
  result <- read_precision_pilot(root)
  write_precision_pilot_summary(result)
  result
}

read_precision_pilot <- function(output_dir) {
  root <- .complete_audit_directory(output_dir,must_be_new=FALSE)
  plan <- readRDS(file.path(root,"plan.rds")); .validate_precision_pilot_plan(plan,verify_sources=FALSE)
  manifest <- readRDS(file.path(root,"checkpoint.rds"))
  if (!identical(manifest$plan_signature,plan$plan_signature) || !identical(manifest$records$task_id,plan$tasks$task_id)) stop("Invalid precision manifest.")
  values <- list()
  for (i in seq_len(nrow(plan$tasks))) if (manifest$records$status[i]=="completed") {
    path <- .pilot8_checkpoint_path(root,plan$tasks[i,,drop=FALSE])
    if (!file.exists(path) || !identical(unname(tools::md5sum(path)),manifest$records$checkpoint_md5[i])) stop("Precision artifact changed or missing.")
    values[[plan$tasks$task_id[i]]] <- .pilot8_read_task(root,plan$tasks[i,,drop=FALSE],plan)$value
  }
  list(plan=plan,manifest=manifest,records=manifest$records,values=values,output_dir=root)
}
