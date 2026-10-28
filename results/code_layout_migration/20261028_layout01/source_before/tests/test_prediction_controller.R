# Mocked sealed-plan/resume/error checks only. No predictive bank is generated;
# actual immutable Batch 8 baselines/providers are read solely to prepare a plan.
source("R/load_prediction_pilot.R")

run_prediction_controller_tests <- function() {
  checks <- 0L
  check <- function(ok,label) {
    checks <<- checks+1L
    if(!isTRUE(ok)) stop("Prediction controller: ",label)
  }
  fails <- function(expr) inherits(tryCatch({force(expr);NULL},error=identity),"error")
  resign <- function(x) {
    x$plan_signature <- .simulation_signature(x[setdiff(names(x),"plan_signature")])
    x
  }
  scratch <- tempfile("prediction-controller-unit-");dir.create(scratch)
  on.exit(unlink(scratch,recursive=TRUE),add=TRUE)
  source_file <- file.path(scratch,"immutable_unit_source.R")
  writeLines("# unit source, not a model",source_file)
  plan <- prepare_prediction_pilot(source_files=source_file)
  check(identical(plan$schema,"tsah_prediction_pilot_plan_v1"),"plan schema")
  check(nrow(plan$tasks)==36L&&nrow(plan$rng_schedule)==36L,"fixed bank and stream counts")
  check(identical(plan$B_grid,c(50L,100L,250L)),"fixed nested budget grid")
  check(plan$Stage2_executions==0L&&plan$new_outcomes==0L&&is.null(plan$winner),"planning-only NULL-winner scope")
  check(!any(plan$rng_schedule$rng_state %in% .prediction9_prior_states(plan$prior_rng_sources$path)),"no prior registered stream reuse")
  check(!any(c("force","test_runner","override") %in% names(formals(run_prediction_pilot))),"no public mock/override switch")
  changed <- plan;changed$config$M <- 141L
  check(fails(.validate_prediction_pilot_plan(changed)),"unsigned payload alteration refused")
  check(fails(.validate_prediction_pilot_plan(resign(changed))),"re-signed fixed M alteration refused")
  changed <- plan;changed$config$B <- 500L
  check(fails(.validate_prediction_pilot_plan(resign(changed))),"re-signed expanded budget refused")
  changed <- plan;changed$tasks$B_max[1L] <- 500L
  check(fails(.validate_prediction_pilot_plan(resign(changed))),"re-signed changed task refused")
  changed <- plan;changed$streams[[1L]] <- parallel::nextRNGStream(changed$streams[[1L]])
  check(fails(.validate_prediction_pilot_plan(resign(changed))),"re-signed changed component stream refused")
  changed <- plan;changed$winner <- "asserted_winner"
  check(fails(.validate_prediction_pilot_plan(resign(changed))),"re-signed asserted winner refused")

  calls <- new.env(parent=emptyenv());calls$banks <- 0L;calls$summary <- 0L;calls$fail_second <- TRUE
  env <- new.env(parent=environment(run_prediction_pilot))
  env$prediction_plan_bank <- function(...) {
    calls$banks <- calls$banks+1L
    if(calls$fail_second&&calls$banks==2L) stop("injected mock software interruption")
    list(unit_test_mock=TRUE,actual_prediction_draws=0L)
  }
  env$write_prediction_pilot_summary <- function(result) {
    calls$summary <- calls$summary+1L
    invisible(result$records)
  }
  runner <- run_prediction_pilot;environment(runner) <- env
  path <- file.path(scratch,"interrupted")
  check(fails(runner(plan,path)),"software error stops requested task chain")
  partial <- read_prediction_pilot(path)
  check(identical(partial$manifest$schema,"tsah_prediction_manifest_v1"),"manifest schema")
  check(partial$manifest$status=="incomplete_execution", "software failure remains incomplete execution")
  check(nrow(partial$records)==36L&&sum(partial$records$status=="completed")==1L&&
    sum(partial$records$status=="failed")==1L&&sum(partial$records$status=="not_started")==34L,
    "all requested slots retained without statistical reclassification")
  completed <- partial$records[partial$records$status=="completed",,drop=FALSE]
  failure_paths <- list.files(file.path(path,"failures"),full.names=TRUE)
  check(length(failure_paths)==1L,"software failure snapshot saved")
  snapshot <- readRDS(failure_paths[1L])
  check(identical(snapshot$statistical_decision_assigned,FALSE)&&
    grepl("software interruption",snapshot$error)&&length(snapshot$calls)>0L,
    "snapshot retains software reason and no statistical decision")
  check(calls$banks==2L&&calls$summary==0L,"execution stops immediately before summary")
  calls$fail_second <- FALSE
  done <- runner(plan,path,resume=TRUE)
  check(done$manifest$status=="completed"&&all(done$records$status=="completed"),"same original plan resumes to completion")
  check(calls$banks==37L,"completed mock bank not rerun, failed mock retried once")
  check(sum(done$records$attempts==2L)==1L&&all(done$records$attempts %in% 1:2),"attempt ledger records only one retry")
  index <- match(completed$task_id,done$records$task_id)
  check(identical(completed$checkpoint_md5,done$records$checkpoint_md5[index]),"completed checkpoint bytes unchanged")
  artifact <- readRDS(.prediction9_task_path(path,done$records$task_id[1L]))
  check(identical(artifact$schema,"tsah_prediction_task_v1")&&artifact$status=="completed"&&
    artifact$value$unit_test_mock&&artifact$value$actual_prediction_draws==0L,"mock task schema and truthful zero draw status")
  before <- calls$banks
  again <- runner(plan,path,resume=TRUE)
  check(calls$banks==before&&identical(done$records,again$records),"completed task resume performs no work")
  changed <- plan;changed$config$xi <- .25
  check(fails(runner(resign(changed),path,resume=TRUE)),"re-signed different statistical config cannot join prior resume")
  changed <- plan;changed$master_seed <- changed$master_seed+1L
  check(fails(runner(resign(changed),path,resume=TRUE)),"different master seed cannot join prior resume")
  check(calls$banks==before,"foreign resume rejected before provider call")

  writeLines("# modified unit source",source_file)
  check(fails(runner(plan,path,resume=TRUE)),"source fingerprint drift refused before execution")
  writeLines("# unit source, not a model",source_file)
  check(isTRUE(.validate_prediction_pilot_plan(plan)),"source restored to exact original bytes")
  unit_input <- file.path(scratch,"immutable_unit_input.txt");writeLines("input",unit_input)
  input_plan <- plan
  input_plan$input_fingerprints <- trial_batch_source_fingerprints(c(plan$input_fingerprints$path,unit_input))
  input_plan <- resign(input_plan)
  check(isTRUE(.validate_prediction_pilot_plan(input_plan)),"temporary input fingerprint added without patient generation")
  writeLines("modified",unit_input)
  check(fails(.validate_prediction_pilot_plan(input_plan)),"input fingerprint drift refused")
  check(calls$banks==before,"source/input drift never invokes model")

  path2 <- file.path(scratch,"progress_interrupted")
  check(fails(runner(plan,path2,progress=function(...) stop("injected progress interruption"))),"progress error stops after completed checkpoint")
  progress_partial <- read_prediction_pilot(path2)
  check(progress_partial$manifest$status=="incomplete_execution"&&
    sum(progress_partial$records$status=="completed")==1L&&!any(progress_partial$records$status=="failed"),
    "progress error preserves completed bank status")
  ps <- readRDS(list.files(file.path(path2,"failures"),full.names=TRUE)[1L])
  check(ps$completed_checkpoint_preserved&&ps$stage=="progress_callback"&&
    !ps$statistical_decision_assigned,"progress snapshot explains checkpoint preservation")
  first_hash <- progress_partial$records$checkpoint_md5[1L]
  recovered <- runner(plan,path2,resume=TRUE)
  check(all(recovered$records$status=="completed")&&recovered$records$attempts[1L]==1L&&
    identical(first_hash,recovered$records$checkpoint_md5[1L]),"progress recovery preserves original completed checkpoint")
  missing <- .prediction9_task_path(path2,recovered$records$task_id[1L]);unlink(missing)
  before <- calls$banks
  check(fails(runner(plan,path2,resume=TRUE)),"missing completed bank is not silently regenerated")
  check(calls$banks==before,"missing-bank refusal before new provider call")
  bad_path <- .prediction9_task_path(path,done$records$task_id[1L])
  bad <- readRDS(bad_path);bad$value$modified <- TRUE;saveRDS(bad,bad_path)
  check(fails(runner(plan,path,resume=TRUE)),"changed completed bank detected by byte hash")
  check(calls$banks==before,"changed-bank refusal before new provider call")
  cat("Prediction-controller checks passed:",checks,
    "; actual predictive banks/Stage2/bootstrap calls: 0.\n")
  invisible(checks)
}
if(sys.nframe()==0L) run_prediction_controller_tests()
