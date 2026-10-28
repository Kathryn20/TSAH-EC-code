# Purpose: seal/replay 36 planning banks using existing Batch 8 baselines only.
# Input: explicit saved input root, seed, source provenance; output: immutable
# task plan, checkpoint/resume ledger and diagnostics. Manuscript 3862145 §5/S3.
# Experimental predictors are not frozen production design/analysis rules.

.prediction9_json <- function(x,path) .batch4_atomic(path,function(tmp)
  jsonlite::write_json(x,tmp,pretty=TRUE,auto_unbox=TRUE,null="null",na="null",digits=16))

.prediction9_tasks <- function() {
  out <- expand.grid(packet_id=c("packet01","packet02"),
    provider=c("working","oracle_population_density_ratio"),
    prediction=c("normal","empirical","bayesian_bootstrap"),numeric_stream=1:3,
    stringsAsFactors=FALSE)
  out$task_id <- apply(out,1L,function(x) paste(x,collapse="__"))
  out$B_max <- 250L
  out[,c("task_id","packet_id","provider","prediction","numeric_stream","B_max")]
}

.prediction9_prior_paths <- function() {
  roots <- c("results/batch4_pilots","results/batch5_debug","results/batch6_debug",
    "results/batch7_debug","results/batch8_pilot","results/calibration","results/validation")
  sort(unique(unlist(lapply(roots[dir.exists(roots)],list.files,
    pattern="^rng_schedule\\.csv$",recursive=TRUE,full.names=TRUE),use.names=FALSE)))
}

.prediction9_prior_states <- function(paths) {
  if (!length(paths)) return(character())
  unique(unlist(lapply(paths,function(path) {
    x <- utils::read.csv(path,stringsAsFactors=FALSE)
    if (!"rng_state" %in% names(x)||anyNA(x$rng_state)) stop("Malformed prior RNG ledger.")
    x$rng_state
  }),use.names=FALSE))
}

.prediction9_schedule <- function(seed) {
  tasks <- .prediction9_tasks()
  state <- make_complete_trial_streams(seed)[[1L]]
  for(i in 1:9) state <- parallel::nextRNGSubStream(state)
  streams <- vector("list",nrow(tasks)); names(streams) <- tasks$task_id
  rows <- tasks
  for(i in seq_len(nrow(tasks))) {
    streams[[i]] <- state
    state <- parallel::nextRNGStream(state)
  }
  rows$phase <- "prediction_pilot"; rows$root_substream_offset <- 9L
  rows$rng_state <- vapply(streams,paste,character(1),collapse=":")
  list(streams=streams,schedule=rows)
}

.prediction9_input_paths <- function(root) {
  c(file.path(root,c("plan.rds","checkpoint.rds")),
    file.path(root,"packets",paste0(c("packet01","packet02"),"_baseline.rds")),
    file.path(root,"evaluation","evaluation_baselines.rds"),
    sort(list.files(file.path(root,"source_banks"),pattern="\\.rds$",full.names=TRUE)))
}

.prediction9_input_value <- function(root,relative) {
  x <- readRDS(file.path(root,relative)); p <- readRDS(file.path(root,"plan.rds"))
  m <- readRDS(file.path(root,"checkpoint.rds")); k <- match(x$task_id,m$records$task_id)
  if (!identical(x$schema,"tsah_precision_task_v1") || !identical(x$status,"completed") ||
      !identical(x$plan_signature,p$plan_signature) || is.na(k) ||
      !identical(unname(tools::md5sum(file.path(root,relative))),m$records$checkpoint_md5[k])) {
    stop("Batch 8 raw artifact is missing, modified or incomplete: ",relative)
  }
  x$value
}

# No RNG draws or model refits: reuse audited Batch 8 fitted providers and data.
prepare_prediction_pilot <- function(input_root="results/batch8_pilot/20261027_batch8",
    master_seed=20261102L,source_files=sort(unique(c(list.files("R",pattern="\\.R$",full.names=TRUE),
      "scripts/run_batch9_pilot.R"))),manuscript_evidence="results/batch9_verification/manuscript_check.json") {
  master_seed <- .simulation_count(master_seed,"master_seed",1L)
  root <- normalizePath(input_root,mustWork=TRUE)
  original <- readRDS(file.path(root,"plan.rds"))
  if (!identical(original$manuscript_commit,"386214537f8dac33967dbc7576053ab533f0e262") ||
      !all(c(original$config$n_S,original$config$x,original$config$M,original$config$n_H)==c(68L,41L,140L,230L)) ||
      original$config$lambda!=.5 || length(.prediction9_input_paths(root))!=17L) stop("Unexpected Batch 8 input specification.")
  for(path in original$source_fingerprints$path) {
    k <- match(path,original$source_fingerprints$path)
    if (!identical(unname(tools::md5sum(path)),original$source_fingerprints$md5[k])) stop("Batch 8 evaluated source changed: ",path)
  }
  evidence <- jsonlite::read_json(manuscript_evidence,simplifyVector=TRUE)
  if (!identical(evidence$remote_commit,original$manuscript_commit) ||
      !identical(evidence$local_commit,original$manuscript_commit)) stop("Remote/local manuscript evidence does not match.")
  cfg <- original$config; cfg$B <- 250L
  # Preserve the scientific config's original source identity; pilot identity is separate.
  packets <- frozen <- list()
  for(p in c("packet01","packet02")) {
    packet <- .prediction9_input_value(root,file.path("packets",paste0(p,"_baseline.rds")))
    if (!identical(packet$stage1_outcomes_generated,FALSE)) stop("Expected baseline-only packet.")
    packets[[p]] <- list(stage1=prototype_baseline_view(packet$data$stage1,cfg),
                        historical=prototype_baseline_view(packet$data$historical,cfg))
    for(provider in c("working","oracle_population_density_ratio")) {
      for(j in 1:3) {
        bank <- .prediction9_input_value(root,file.path("source_banks",
          paste0(p,"__",provider,sprintf("__prediction%02d.rds",j))))
        if (bank$B_max!=250L || length(bank$predictive_scores)!=250L ||
            !identical(bank$pilot_method,provider)) stop("Malformed Batch 8 raw bank.")
        if(j==1L) frozen[[paste(p,provider,sep="__")]] <- prediction_freeze_provider(
          packets[[p]]$stage1,packets[[p]]$historical,cfg,provider,fit=bank$fit)
      }
    }
  }
  evaluation <- .prediction9_input_value(root,file.path("evaluation","evaluation_baselines.rds"))
  if(nrow(evaluation)!=2000L || !setequal(unique(evaluation$evaluation_source),c("trial","history")) ||
      any(table(evaluation$evaluation_source)!=1000L)) stop("Evaluation set changed.")
  paths <- .prediction9_prior_paths(); prior <- .prediction9_prior_states(paths)
  rng <- .prediction9_schedule(master_seed)
  if(anyDuplicated(rng$schedule$rng_state)||any(rng$schedule$rng_state %in% prior)) stop("Prediction pilot RNG reuse.")
  plan <- list(schema="tsah_prediction_pilot_plan_v1",mode="prediction_planning_only_pilot",
    test_only=TRUE,manuscript_commit=original$manuscript_commit,manuscript_evidence=evidence,
    config=cfg,input_root=root,input_fingerprints=trial_batch_source_fingerprints(c(.prediction9_input_paths(root),manuscript_evidence)),
    source_fingerprints=trial_batch_source_fingerprints(source_files),runtime_environment=.batch4_environment(),
    master_seed=master_seed,tasks=.prediction9_tasks(),B_grid=c(50L,100L,250L),
    streams=rng$streams,rng_schedule=rng$schedule,packets=packets,frozen_providers=frozen,
    evaluation=evaluation,prior_rng_sources=trial_batch_source_fingerprints(paths),prior_rng_state_count=length(prior),
    pairing="Same saved baselines and frozen provider within packet; method-specific independent numeric streams. No common-random-number claim.",
    new_baseline_packets=0L,new_outcomes=0L,Stage2_executions=0L,final_bootstrap_executions=0L,
    complete_two_stage_trials=0L,formal_calibration_executions=0L,formal_validation_executions=0L,
    winner=NULL,target_status="unselected_manuscript_illustration")
  plan$plan_signature <- .simulation_signature(plan)
  .validate_prediction_pilot_plan(plan)
  plan
}

.validate_prediction_pilot_plan <- function(plan) {
  if(!is.list(plan)||!identical(plan$schema,"tsah_prediction_pilot_plan_v1") ||
    !identical(plan$mode,"prediction_planning_only_pilot")||!isTRUE(plan$test_only)||
    !identical(plan$plan_signature,.simulation_signature(plan[setdiff(names(plan),"plan_signature")]))) stop("Invalid/modified prediction pilot plan.")
  expected <- .prediction9_schedule(plan$master_seed)
  if(!identical(plan$tasks,.prediction9_tasks())||!identical(plan$B_grid,c(50L,100L,250L)) ||
    !identical(plan$streams,expected$streams)||!identical(plan$rng_schedule,expected$schedule)) stop("Prediction task/grid/stream changed.")
  zeros <- c("new_baseline_packets","new_outcomes","Stage2_executions","final_bootstrap_executions",
    "complete_two_stage_trials","formal_calibration_executions","formal_validation_executions")
  if(any(vapply(plan[zeros],function(x)!identical(x,0L),logical(1)))||!is.null(plan$winner)) stop("Prediction scope changed.")
  for(field in c("source_fingerprints","input_fingerprints","prior_rng_sources")) {
    if(!identical(plan[[field]],trial_batch_source_fingerprints(plan[[field]]$path))) stop("Prediction source/input/registry drift: ",field)
  }
  if(!identical(plan$runtime_environment,.batch4_environment())||
     any(plan$rng_schedule$rng_state %in% .prediction9_prior_states(plan$prior_rng_sources$path))) stop("Prediction environment/RNG changed.")
  cfg <- plan$config
  if(!all(c(cfg$n_S,cfg$x,cfg$M,cfg$n_H,cfg$B)==c(68L,41L,140L,230L,250L))||cfg$lambda!=.5) stop("Prediction input/budget changed.")
  invisible(TRUE)
}

.prediction9_task_path <- function(root,id) file.path(root,"banks",paste0(id,".rds"))

read_prediction_pilot <- function(output_dir) {
  root <- normalizePath(output_dir,mustWork=TRUE)
  plan <- readRDS(file.path(root,"plan.rds")); manifest <- readRDS(file.path(root,"checkpoint.rds"))
  list(plan=plan,manifest=manifest,records=manifest$records,output_dir=root)
}

# Purpose: run/resume only sealed prediction tasks, stopping on software errors.
# Input: frozen plan and new/existing task directory. Output: auditable banks.
run_prediction_pilot <- function(plan,output_dir,resume=FALSE,progress=NULL) {
  .validate_prediction_pilot_plan(plan)
  if(!is.logical(resume)||length(resume)!=1L||is.na(resume)||
      (!is.null(progress)&&!is.function(progress))) stop("Invalid resume/progress.")
  root <- normalizePath(output_dir,mustWork=FALSE)
  if(resume) {
    saved <- read_prediction_pilot(root)
    # Model terms retain environments after serialization; pointer identity is
    # not plan identity. Validate BOTH sealed payloads and compare their seals.
    .validate_prediction_pilot_plan(saved$plan)
    if(!identical(saved$plan$plan_signature,plan$plan_signature)) stop("Resume requires original prediction plan.")
    manifest <- saved$manifest
  } else {
    if(file.exists(root)) stop("Prediction output must be a NEW directory.")
    dir.create(file.path(root,"banks"),recursive=TRUE);dir.create(file.path(root,"failures"))
    .batch4_rds(plan,file.path(root,"plan.rds"))
    .prediction9_json(plan[setdiff(names(plan),c("packets","frozen_providers","evaluation","streams"))],file.path(root,"plan.json"))
    .batch4_csv(plan$rng_schedule,file.path(root,"rng_schedule.csv"))
    records <- plan$tasks;records$status <- "not_started";records$attempts <- 0L
    records$checkpoint_md5 <- NA_character_;records$elapsed_sec <- NA_real_;records$error_message <- NA_character_
    manifest <- list(schema="tsah_prediction_manifest_v1",plan_signature=plan$plan_signature,status="not_started",records=records)
  }
  if(!identical(manifest$plan_signature,plan$plan_signature)||
     !identical(manifest$records$task_id,plan$tasks$task_id)) stop("Foreign prediction ledger.")
  persist <- function() {
    .batch4_rds(manifest,file.path(root,"checkpoint.rds"));.batch4_csv(manifest$records,file.path(root,"task_records.csv"))
  }
  manifest$status <- "running";persist()
  for(i in seq_len(nrow(plan$tasks))) {
    task <- plan$tasks[i,,drop=FALSE];id <- task$task_id;path <- .prediction9_task_path(root,id)
    if(file.exists(path)) {
      x <- readRDS(path);hash <- unname(tools::md5sum(path))
      if(!identical(x$schema,"tsah_prediction_task_v1")||!identical(x$status,"completed")||
        !identical(x$plan_signature,plan$plan_signature)||!identical(x$task_id,id)||
        (!is.na(manifest$records$checkpoint_md5[i])&&!identical(hash,manifest$records$checkpoint_md5[i]))) stop("Modified prediction checkpoint: ",id)
      manifest$records$status[i] <- "completed";manifest$records$checkpoint_md5[i] <- hash
      manifest$records$elapsed_sec[i] <- x$elapsed_sec;manifest$records$error_message[i] <- NA_character_
      next
    }
    if(manifest$records$status[i]=="completed") stop("Completed prediction bank missing: ",id)
    manifest$records$status[i] <- "running";manifest$records$attempts[i] <- manifest$records$attempts[i]+1L;persist()
    started <- proc.time()[["elapsed"]]
    tryCatch({
      packet <- plan$packets[[task$packet_id]]
      bank <- prediction_plan_bank(packet$stage1,packet$historical,plan$config,
        plan$streams[[id]],task$provider,task$prediction,
        frozen_provider=plan$frozen_providers[[paste(task$packet_id,task$provider,sep="__")]])
      elapsed <- proc.time()[["elapsed"]]-started
      artifact <- list(schema="tsah_prediction_task_v1",plan_signature=plan$plan_signature,
        task_id=id,status="completed",task=task,value=bank,elapsed_sec=elapsed)
      .batch4_rds(artifact,path)
      manifest$records$status[i] <- "completed";manifest$records$elapsed_sec[i] <- elapsed
      manifest$records$checkpoint_md5[i] <- unname(tools::md5sum(path));manifest$records$error_message[i] <- NA_character_
      persist()
    },error=function(e) {
      manifest$status <<- "incomplete_execution";manifest$records$status[i] <<- "failed"
      manifest$records$error_message[i] <<- conditionMessage(e)
      .batch4_rds(list(task=task,plan_signature=plan$plan_signature,error=conditionMessage(e),
        calls=lapply(sys.calls(),deparse),statistical_decision_assigned=FALSE,
        partial=if(exists("bank",inherits=FALSE)) bank else NULL),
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
  result <- read_prediction_pilot(root)
  write_prediction_pilot_summary(result)
  result
}
