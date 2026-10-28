# Purpose: freeze/run/resume exactly six physical true-X banks and their twelve
# frozen-provider planning views, reusing all 36 Batch 9 banks without re-drawing.
# Inputs: audited Batch 9 root, explicit seed and source provenance. Outputs:
# sealed task/RNG/input manifest and checkpointed planning-only artifacts.
# Manuscript 3862145 §5, §7.1 DGP table and Supplement S3; true-X is diagnostic.

.true_x_tasks <- function() {
  x <- expand.grid(packet_id=c("packet01","packet02"),numeric_stream=1:3,
                   stringsAsFactors=FALSE)
  x$task_id <- paste(x$packet_id,"x",x$numeric_stream,sep="__")
  x$kind <- "x_bank"; x$provider <- NA_character_; x$prediction <- "true_x"
  x$x_task_id <- x$task_id; x$B_max <- 250L
  x$relative_path <- file.path("x_banks",paste0(x$task_id,".rds"))
  z <- expand.grid(packet_id=c("packet01","packet02"),
    provider=c("working","oracle_population_density_ratio"),numeric_stream=1:3,
    stringsAsFactors=FALSE)
  z$task_id <- paste(z$packet_id,z$provider,"true_x",z$numeric_stream,sep="__")
  z$kind <- "score_bank"; z$prediction <- "true_x"; z$B_max <- 250L
  z$x_task_id <- paste(z$packet_id,"x",z$numeric_stream,sep="__")
  z$relative_path <- file.path("banks",paste0(z$task_id,".rds"))
  fields <- c("task_id","kind","packet_id","provider","prediction","numeric_stream",
              "B_max","x_task_id","relative_path")
  rbind(x[fields],z[fields])
}

.true_x_schedule <- function(seed) {
  tasks <- .true_x_tasks(); x <- tasks[tasks$kind=="x_bank",,drop=FALSE]
  state <- make_complete_trial_streams(seed)[[1L]]
  for(i in 1:10) state <- parallel::nextRNGSubStream(state)
  streams <- vector("list",nrow(x)); names(streams) <- x$task_id
  for(i in seq_len(nrow(x))) {
    streams[[i]] <- state; state <- parallel::nextRNGStream(state)
  }
  x$phase <- "true_x_planning_pilot"; x$root_substream_offset <- 10L
  x$rng_state <- vapply(streams,paste,character(1),collapse=":")
  list(streams=streams,schedule=x)
}

.true_x_prior_paths <- function() {
  sort(unique(c(.prediction9_prior_paths(),list.files("results/batch9_pilot",
    pattern="^rng_schedule\\.csv$",recursive=TRUE,full.names=TRUE))))
}

.true_x_input_paths <- function(root) {
  c(file.path(root,c("plan.rds","checkpoint.rds","rng_schedule.csv")),
    file.path(root,"banks",paste0(.prediction9_tasks()$task_id,".rds")))
}

# Raw saved records, not CSV summaries, establish the inherited input chain.
.true_x_validate_inherited <- function(root) {
  old <- read_prediction_pilot(root)
  .validate_prediction_pilot_plan(old$plan)
  if(old$manifest$status!="completed" || nrow(old$records)!=36L ||
     !identical(old$records$task_id,.prediction9_tasks()$task_id) ||
     any(old$records$status!="completed")) stop("Batch 9 input is incomplete.")
  for(i in seq_len(nrow(old$records))) {
    id <- old$records$task_id[i]; path <- file.path(root,"banks",paste0(id,".rds"))
    raw <- readRDS(path)
    if(!identical(unname(tools::md5sum(path)),old$records$checkpoint_md5[i]) ||
       !identical(raw$schema,"tsah_prediction_task_v1") || raw$status!="completed" ||
       !identical(raw$plan_signature,old$plan$plan_signature) || !identical(raw$task_id,id) ||
       !identical(raw$task,old$plan$tasks[i,,drop=FALSE]) ||
       raw$value$B_max!=250L || length(raw$value$predictive_scores)!=250L ||
       raw$value$prediction_method!=old$records$prediction[i] ||
       raw$value$pilot_method!=old$records$provider[i]) stop("Modified/malformed Batch 9 raw bank: ",id)
  }
  old
}

prepare_true_x_pilot <- function(input_root="results/batch9_pilot/20261027_batch9",
    master_seed=20261103L,
    source_files=sort(unique(c(list.files("R",pattern="\\.R$",full.names=TRUE),
      "scripts/run_batch10_pilot.R"))),
    manuscript_evidence="results/batch10_verification/manuscript_check.json") {
  master_seed <- .simulation_count(master_seed,"master_seed",1L)
  root <- normalizePath(input_root,mustWork=TRUE)
  old <- .true_x_validate_inherited(root); cfg <- old$plan$config
  evidence <- jsonlite::read_json(manuscript_evidence,simplifyVector=TRUE)
  if(!identical(evidence$remote_commit,old$plan$manuscript_commit) ||
     !identical(evidence$local_commit,old$plan$manuscript_commit)) stop("Manuscript source mismatch.")
  paths <- .true_x_prior_paths(); prior <- .prediction9_prior_states(paths)
  rng <- .true_x_schedule(master_seed)
  if(anyDuplicated(rng$schedule$rng_state) || any(rng$schedule$rng_state %in% prior)) stop("true-X RNG reuse.")
  plan <- list(schema="tsah_true_x_pilot_plan_v1",mode="true_x_planning_only_pilot",test_only=TRUE,
    manuscript_commit=old$plan$manuscript_commit,manuscript_evidence=evidence,
    config=cfg,input_root=root,inherited_plan_signature=old$plan$plan_signature,
    inherited_tasks=old$plan$tasks,
    input_fingerprints=trial_batch_source_fingerprints(c(.true_x_input_paths(root),manuscript_evidence)),
    source_fingerprints=trial_batch_source_fingerprints(source_files),runtime_environment=.batch4_environment(),
    prior_rng_sources=trial_batch_source_fingerprints(paths),prior_rng_state_count=length(prior),
    master_seed=master_seed,tasks=.true_x_tasks(),streams=rng$streams,rng_schedule=rng$schedule,
    B_grid=c(50L,100L,250L),packets=old$plan$packets,frozen_providers=old$plan$frozen_providers,
    evaluation=old$plan$evaluation,
    reference_evaluation="other_two_true_x_streams_same_packet_full_B250_70000_rows; overlapping_evaluators_correlated",
    pairing="Identical physical X and row order across providers; B prefixes nested. Batch 9 shares baseline inputs/fits only; no cross-method CRN claim.",
    new_physical_X_banks=6L,new_physical_reference_cohorts=1500L,new_baseline_rows=210000L,
    new_score_planning_banks=12L,new_score_cohort_views=3000L,new_prefix_rows=36L,
    inherited_banks=36L,inherited_prefix_rows=108L,
    new_baseline_packets=0L,new_outcomes=0L,actual_enrollment=0L,Stage2_executions=0L,
    final_bootstrap_executions=0L,complete_two_stage_trials=0L,
    formal_calibration_executions=0L,formal_validation_executions=0L,
    winner=NULL,target_status="unselected_manuscript_illustration")
  plan$plan_signature <- .simulation_signature(plan)
  .validate_true_x_plan(plan)
  plan
}

.validate_true_x_plan <- function(plan) {
  if(!is.list(plan) || !identical(plan$schema,"tsah_true_x_pilot_plan_v1") ||
     !identical(plan$mode,"true_x_planning_only_pilot") || !isTRUE(plan$test_only) ||
     !identical(plan$plan_signature,.simulation_signature(plan[setdiff(names(plan),"plan_signature")]))) stop("Invalid/modified true-X pilot plan.")
  expected <- .true_x_schedule(plan$master_seed)
  if(!identical(plan$tasks,.true_x_tasks()) || !identical(plan$B_grid,c(50L,100L,250L)) ||
     !identical(plan$inherited_tasks,.prediction9_tasks()) ||
     !identical(plan$streams,expected$streams) || !identical(plan$rng_schedule,expected$schedule)) stop("true-X tasks/budget/streams changed.")
  zeros <- c("new_baseline_packets","new_outcomes","actual_enrollment","Stage2_executions",
    "final_bootstrap_executions","complete_two_stage_trials","formal_calibration_executions","formal_validation_executions")
  counts <- c(new_physical_X_banks=6L,new_physical_reference_cohorts=1500L,new_baseline_rows=210000L,
    new_score_planning_banks=12L,new_score_cohort_views=3000L,new_prefix_rows=36L,
    inherited_banks=36L,inherited_prefix_rows=108L)
  if(any(vapply(plan[zeros],function(x)!identical(x,0L),logical(1))) || !is.null(plan$winner) ||
     any(vapply(names(counts),function(k)!identical(plan[[k]],counts[[k]]),logical(1)))) stop("true-X scope changed.")
  for(field in c("source_fingerprints","input_fingerprints","prior_rng_sources")) {
    if(!identical(plan[[field]],trial_batch_source_fingerprints(plan[[field]]$path))) stop("true-X source/input/registry drift: ",field)
  }
  if(!identical(plan$runtime_environment,.batch4_environment()) ||
     any(plan$rng_schedule$rng_state %in% .prediction9_prior_states(plan$prior_rng_sources$path))) stop("true-X runtime/RNG drift.")
  old <- .true_x_validate_inherited(plan$input_root)
  if(!identical(plan$inherited_plan_signature,old$plan$plan_signature) ||
     !identical(plan$config,old$plan$config) ||
     !identical(plan$packets,old$plan$packets) || !identical(plan$evaluation,old$plan$evaluation)) stop("Inherited true-X inputs differ.")
  # Serialized model environments need stable payload signatures, not pointer identity.
  if(!identical(vapply(plan$frozen_providers,`[[`,character(1),"signature"),
                vapply(old$plan$frozen_providers,`[[`,character(1),"signature"))) stop("Inherited provider seal mismatch.")
  cfg <- plan$config
  if(!all(c(cfg$n_S,cfg$x,cfg$M,cfg$n_H,cfg$B)==c(68L,41L,140L,230L,250L)) || cfg$lambda!=.5) stop("Fixed true-X input/grid changed.")
  for(k in names(plan$frozen_providers)) {
    frozen <- plan$frozen_providers[[k]]; p <- strsplit(k,"__",fixed=TRUE)[[1L]][1L]
    .prediction_validate_provider(frozen,plan$packets[[p]]$stage1,plan$packets[[p]]$historical,cfg,frozen$provider)
  }
  invisible(TRUE)
}

read_true_x_pilot <- function(output_dir) {
  root <- normalizePath(output_dir,mustWork=TRUE)
  plan <- readRDS(file.path(root,"plan.rds")); manifest <- readRDS(file.path(root,"checkpoint.rds"))
  list(plan=plan,manifest=manifest,records=manifest$records,output_dir=root)
}

.true_x_read_task <- function(plan,root,records,id) {
  i <- match(id,plan$tasks$task_id)
  if(is.na(i)) stop("Unknown true-X task.")
  task <- plan$tasks[i,,drop=FALSE]; path <- file.path(root,task$relative_path)
  if(!file.exists(path)) stop("Missing completed true-X artifact: ",id)
  artifact <- readRDS(path); hash <- unname(tools::md5sum(path))
  if(!identical(artifact$schema,"tsah_true_x_task_v1") || artifact$status!="completed" ||
     !identical(artifact$plan_signature,plan$plan_signature) || !identical(artifact$task_id,id) ||
     !identical(artifact$task,task) ||
     (!is.na(records$checkpoint_md5[i]) && !identical(hash,records$checkpoint_md5[i]))) stop("Modified true-X checkpoint: ",id)
  artifact
}

.true_x_execute_task <- function(task,plan,root,records) {
  if(task$kind=="x_bank") {
    true_x_generate_bank(plan$config,plan$streams[[task$task_id]],task$packet_id,task$numeric_stream)
  } else {
    x <- .true_x_read_task(plan,root,records,task$x_task_id)$value
    frozen <- plan$frozen_providers[[paste(task$packet_id,task$provider,sep="__")]]
    true_x_plan_bank(frozen,plan$config,x)
  }
}

run_true_x_pilot <- function(plan,output_dir,resume=FALSE,progress=NULL) {
  .validate_true_x_plan(plan)
  if(!is.logical(resume) || length(resume)!=1L || is.na(resume) ||
     (!is.null(progress)&&!is.function(progress))) stop("Invalid true-X resume/progress.")
  root <- normalizePath(output_dir,mustWork=FALSE)
  if(resume) {
    saved <- read_true_x_pilot(root); .validate_true_x_plan(saved$plan)
    if(!identical(saved$plan$plan_signature,plan$plan_signature)) stop("Resume requires original true-X plan.")
    manifest <- saved$manifest
  } else {
    if(file.exists(root)) stop("true-X output must be a NEW directory.")
    for(d in c("x_banks","banks","failures")) dir.create(file.path(root,d),recursive=TRUE)
    .batch4_rds(plan,file.path(root,"plan.rds"))
    .prediction9_json(plan[setdiff(names(plan),c("packets","frozen_providers","evaluation","streams"))],file.path(root,"plan.json"))
    .batch4_csv(plan$rng_schedule,file.path(root,"rng_schedule.csv")); .batch4_csv(plan$tasks,file.path(root,"requested_tasks.csv"))
    records <- plan$tasks; records$status <- "not_started"; records$attempts <- 0L
    records$checkpoint_md5 <- NA_character_; records$elapsed_sec <- NA_real_; records$error_message <- NA_character_
    manifest <- list(schema="tsah_true_x_manifest_v1",plan_signature=plan$plan_signature,status="not_started",records=records)
  }
  if(!identical(manifest$schema,"tsah_true_x_manifest_v1") ||
     !identical(manifest$plan_signature,plan$plan_signature) ||
     !identical(manifest$records[names(plan$tasks)],plan$tasks)) stop("Foreign true-X ledger.")
  persist <- function() {
    .batch4_rds(manifest,file.path(root,"checkpoint.rds")); .batch4_csv(manifest$records,file.path(root,"task_records.csv"))
  }
  manifest$status <- "running";persist()
  for(i in seq_len(nrow(plan$tasks))) {
    task <- plan$tasks[i,,drop=FALSE]; id <- task$task_id; path <- file.path(root,task$relative_path)
    if(file.exists(path)) {
      x <- .true_x_read_task(plan,root,manifest$records,id)
      manifest$records$status[i] <- "completed"; manifest$records$checkpoint_md5[i] <- unname(tools::md5sum(path))
      manifest$records$elapsed_sec[i] <- x$elapsed_sec; manifest$records$error_message[i] <- NA_character_
      next
    }
    if(manifest$records$status[i]=="completed") stop("Completed true-X checkpoint missing: ",id)
    manifest$records$status[i] <- "running"; manifest$records$attempts[i] <- manifest$records$attempts[i]+1L; persist()
    started <- proc.time()[["elapsed"]]
    tryCatch({
      value <- .true_x_execute_task(task,plan,root,manifest$records)
      elapsed <- proc.time()[["elapsed"]]-started
      artifact <- list(schema="tsah_true_x_task_v1",plan_signature=plan$plan_signature,
        task_id=id,status="completed",task=task,value=value,elapsed_sec=elapsed)
      .batch4_rds(artifact,path)
      manifest$records$status[i] <- "completed"; manifest$records$checkpoint_md5[i] <- unname(tools::md5sum(path))
      manifest$records$elapsed_sec[i] <- elapsed; manifest$records$error_message[i] <- NA_character_;persist()
    },error=function(e) {
      manifest$status <<- "incomplete_execution"; manifest$records$status[i] <<- "failed"
      manifest$records$error_message[i] <<- conditionMessage(e)
      .batch4_rds(list(task=task,plan_signature=plan$plan_signature,error=conditionMessage(e),
        calls=lapply(sys.calls(),deparse),statistical_decision_assigned=FALSE),
        file.path(root,"failures",paste0(id,"__attempt",manifest$records$attempts[i],".rds")))
      persist();stop(e)
    })
    if(!is.null(progress)) tryCatch(progress(manifest$records,task),error=function(e) {
      manifest$status <<- "incomplete_execution"
      .batch4_rds(list(task=task,error=conditionMessage(e),stage="progress_callback",
        completed_checkpoint_preserved=TRUE,statistical_decision_assigned=FALSE),
        file.path(root,"failures",paste0(id,"__progress.rds")));persist();stop(e)
    })
  }
  manifest$status <- "completed";persist()
  read_true_x_pilot(root)
}
